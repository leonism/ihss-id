-- Phase 4A-04: safe, auditable Supabase Auth invitation + profile saga.
-- Auth invitation and Postgres profile creation are separate side effects.
-- The saga persists the invitation state and only completes the idempotency
-- response in the same transaction as profile/scope creation.

CREATE TABLE private.user_provisioning_sagas (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  idempotency_record_id uuid NOT NULL UNIQUE
    REFERENCES private.api_idempotency_records(id) ON DELETE RESTRICT,
  claim_token uuid NOT NULL,
  actor_user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  email text UNIQUE,
  username text UNIQUE,
  requested_payload jsonb,
  state text NOT NULL DEFAULT 'AUTH_INVITE_PENDING'
    CHECK (state IN ('AUTH_INVITE_PENDING', 'AUTH_INVITED', 'PROFILE_CREATED', 'RECONCILIATION_REQUIRED')),
  auth_user_id uuid UNIQUE,
  response_user_id uuid REFERENCES public.users(id) ON DELETE RESTRICT,
  failure_code text
    CHECK (failure_code IS NULL OR failure_code ~ '^[A-Z0-9_]{1,64}$'),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp(),
  resolved_at timestamptz,
  CONSTRAINT user_provisioning_saga_state_consistent CHECK (
    (state = 'AUTH_INVITE_PENDING' AND email IS NOT NULL AND username IS NOT NULL AND auth_user_id IS NULL AND response_user_id IS NULL AND requested_payload IS NOT NULL)
    OR (state = 'AUTH_INVITED' AND email IS NOT NULL AND username IS NOT NULL AND auth_user_id IS NOT NULL AND response_user_id IS NULL AND requested_payload IS NOT NULL)
    OR (state = 'PROFILE_CREATED' AND email IS NULL AND username IS NULL AND auth_user_id IS NOT NULL AND response_user_id IS NOT NULL AND requested_payload IS NULL)
    OR (state = 'RECONCILIATION_REQUIRED' AND email IS NOT NULL AND username IS NOT NULL AND response_user_id IS NULL AND requested_payload IS NOT NULL)
  )
);

COMMENT ON TABLE private.user_provisioning_sagas IS
  'Private saga state for user invitations. Auth invitations are external side effects; uncertain outcomes require reconciliation and must never be automatically retried.';
COMMENT ON COLUMN private.user_provisioning_sagas.requested_payload IS
  'Temporary profile/scope payload retained only while an operation is pending or requires reconciliation; cleared after profile commit. Contains personal information and is never exposed directly through the Data API.';

ALTER TABLE private.user_provisioning_sagas ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.user_provisioning_sagas FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE private.user_provisioning_sagas TO service_role;
GRANT USAGE ON SCHEMA private TO service_role;

CREATE INDEX user_provisioning_sagas_reconciliation_idx
  ON private.user_provisioning_sagas (created_at)
  WHERE state = 'RECONCILIATION_REQUIRED';

-- Service-role audit actor context. The setting is honoured only for requests
-- carrying a service_role JWT and is set only inside guarded provisioning RPCs.
CREATE OR REPLACE FUNCTION private.current_audit_actor_id()
RETURNS uuid
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_role text;
  v_actor text;
BEGIN
  v_role := auth.jwt() ->> 'role';
  IF v_role = 'service_role' THEN
    v_actor := nullif(pg_catalog.current_setting('ihss.audit_actor_user_id', true), '');
    IF v_actor IS NOT NULL THEN
      RETURN v_actor::uuid;
    END IF;
    RETURN NULL;
  END IF;
  RETURN private.current_app_user_id();
END;
$function$;
REVOKE ALL ON FUNCTION private.current_audit_actor_id() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.current_audit_actor_id() TO service_role;

CREATE OR REPLACE FUNCTION public.write_audit_log()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  v_user uuid := private.current_audit_actor_id();
  v_record_id uuid;
  v_action audit_action;
BEGIN
  v_record_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.id ELSE NEW.id END;

  v_action := CASE
    WHEN TG_OP = 'INSERT' THEN 'CREATE'::audit_action
    WHEN TG_OP = 'DELETE' THEN 'DELETE'::audit_action
    WHEN (to_jsonb(OLD) ? 'status')
      AND (to_jsonb(OLD) ->> 'status') IS DISTINCT FROM (to_jsonb(NEW) ->> 'status')
      THEN 'STATUS_CHANGE'::audit_action
    ELSE 'UPDATE'::audit_action
  END;

  INSERT INTO public.audit_log (
    user_id, actor_type, action, table_name, record_id, before_data, after_data
  ) VALUES (
    v_user,
    CASE WHEN v_user IS NULL THEN 'SYSTEM'::actor_type ELSE 'USER'::actor_type END,
    v_action,
    TG_TABLE_NAME,
    v_record_id,
    CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END,
    CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END
  );

  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END;
$function$;

CREATE OR REPLACE FUNCTION public.begin_user_provisioning(
  p_idempotency_record_id uuid,
  p_claim_token uuid,
  p_actor_user_id uuid,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_idempotency private.api_idempotency_records%ROWTYPE;
  v_actor_role text;
  v_actor_active boolean;
  v_actor_super_admin boolean;
  v_role_name text;
  v_email text;
  v_username text;
  v_facility_id uuid;
  v_region_id uuid;
  v_jurisdictions jsonb;
  v_assignments jsonb;
  v_item jsonb;
  v_level text;
  v_province_code text;
  v_region uuid;
  v_saga private.user_provisioning_sagas%ROWTYPE;
  v_expected_keys text[] := ARRAY[
    'username', 'full_name', 'email', 'phone', 'role_name',
    'facility_id', 'region_id', 'jurisdictions', 'assignment_facility_ids'
  ];
  v_extra_key text;
  v_scope_key text;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SERVICE_ROLE_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_idempotency_record_id IS NULL OR p_claim_token IS NULL OR p_actor_user_id IS NULL THEN
    RAISE EXCEPTION 'USER_PROVISIONING_CLAIM_REQUIRED' USING ERRCODE = '22023';
  END IF;
  IF p_payload IS NULL OR pg_catalog.jsonb_typeof(p_payload) <> 'object' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_PAYLOAD_INVALID' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_idempotency
    FROM private.api_idempotency_records
   WHERE id = p_idempotency_record_id
     AND actor_user_id = p_actor_user_id
     AND operation_key = 'users.create.v1'
     AND state = 'IN_PROGRESS'
     AND claim_token = p_claim_token
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'IDEMPOTENCY_CLAIM_NOT_OWNED' USING ERRCODE = '42501';
  END IF;

  SELECT r.role_name, u.is_active, u.is_super_admin
    INTO v_actor_role, v_actor_active, v_actor_super_admin
    FROM public.users u
    JOIN public.roles r ON r.id = u.role_id
   WHERE u.id = p_actor_user_id;
  IF NOT FOUND OR NOT v_actor_active OR v_actor_role <> 'PLATFORM_ADMIN' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_ACTOR_FORBIDDEN' USING ERRCODE = '42501';
  END IF;

  SELECT keys.key INTO v_extra_key
    FROM pg_catalog.jsonb_object_keys(p_payload) AS keys(key)
   WHERE key <> ALL (v_expected_keys)
   LIMIT 1;
  IF v_extra_key IS NOT NULL THEN
    RAISE EXCEPTION 'USER_PROVISIONING_FIELD_NOT_ALLOWED: %', v_extra_key USING ERRCODE = '22023';
  END IF;

  v_role_name := p_payload ->> 'role_name';
  v_email := pg_catalog.lower(pg_catalog.btrim(p_payload ->> 'email'));
  v_username := pg_catalog.upper(pg_catalog.btrim(p_payload ->> 'username'));

  IF v_role_name IS NULL OR v_role_name NOT IN (
    'FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES'
  ) THEN
    RAISE EXCEPTION 'USER_PROVISIONING_ROLE_INVALID' USING ERRCODE = '22023';
  END IF;
  IF v_role_name = 'PLATFORM_ADMIN' AND NOT v_actor_super_admin THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SUPER_ADMIN_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF v_username IS NULL OR v_username !~ '^[A-Z0-9][A-Z0-9._-]{2,99}$' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_USERNAME_INVALID' USING ERRCODE = '22023';
  END IF;
  IF pg_catalog.length(pg_catalog.btrim(COALESCE(p_payload ->> 'full_name', ''))) NOT BETWEEN 1 AND 200 THEN
    RAISE EXCEPTION 'USER_PROVISIONING_FULL_NAME_INVALID' USING ERRCODE = '22023';
  END IF;
  IF v_email IS NULL OR pg_catalog.length(v_email) > 200
    OR v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
  THEN
    RAISE EXCEPTION 'USER_PROVISIONING_EMAIL_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_payload ? 'phone' AND p_payload -> 'phone' <> 'null'::jsonb
    AND (pg_catalog.length(pg_catalog.btrim(p_payload ->> 'phone')) > 20
      OR pg_catalog.btrim(p_payload ->> 'phone') !~ '^[+0-9(). -]{6,20}$')
  THEN
    RAISE EXCEPTION 'USER_PROVISIONING_PHONE_INVALID' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (SELECT 1 FROM public.users u WHERE u.username = v_username) THEN
    RAISE EXCEPTION 'USER_DUPLICATE_USERNAME' USING ERRCODE = '23505';
  END IF;
  IF EXISTS (SELECT 1 FROM public.users u WHERE pg_catalog.lower(u.email) = v_email) THEN
    RAISE EXCEPTION 'USER_DUPLICATE_EMAIL' USING ERRCODE = '23505';
  END IF;

  v_facility_id := nullif(p_payload ->> 'facility_id', '')::uuid;
  v_region_id := nullif(p_payload ->> 'region_id', '')::uuid;
  v_jurisdictions := COALESCE(p_payload -> 'jurisdictions', '[]'::jsonb);
  v_assignments := COALESCE(p_payload -> 'assignment_facility_ids', '[]'::jsonb);

  IF pg_catalog.jsonb_typeof(v_jurisdictions) <> 'array'
    OR pg_catalog.jsonb_typeof(v_assignments) <> 'array'
  THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SCOPE_INVALID' USING ERRCODE = '22023';
  END IF;

  IF v_facility_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.facilities f WHERE f.id = v_facility_id AND f.is_active
  ) THEN
    RAISE EXCEPTION 'USER_PROVISIONING_FACILITY_INVALID' USING ERRCODE = '22023';
  END IF;
  IF v_region_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.regions r WHERE r.id = v_region_id
  ) THEN
    RAISE EXCEPTION 'USER_PROVISIONING_REGION_INVALID' USING ERRCODE = '22023';
  END IF;

  IF v_role_name = 'FACILITY_ADMIN' THEN
    IF v_facility_id IS NULL OR v_region_id IS NOT NULL
      OR pg_catalog.jsonb_array_length(v_jurisdictions) <> 0
      OR pg_catalog.jsonb_array_length(v_assignments) <> 0
    THEN RAISE EXCEPTION 'USER_PROVISIONING_FACILITY_ADMIN_SCOPE_INVALID' USING ERRCODE = '22023'; END IF;
  ELSIF v_role_name = 'FIELD_ENGINEER' THEN
    IF v_facility_id IS NOT NULL OR v_region_id IS NOT NULL OR pg_catalog.jsonb_array_length(v_jurisdictions) <> 0 THEN
      RAISE EXCEPTION 'USER_PROVISIONING_ENGINEER_SCOPE_INVALID' USING ERRCODE = '22023';
    END IF;
    IF pg_catalog.jsonb_array_length(v_assignments) > 0 AND EXISTS (
      SELECT 1
        FROM pg_catalog.jsonb_array_elements_text(v_assignments) AS assignments(value)
       WHERE NOT EXISTS (
         SELECT 1 FROM public.facilities f
          WHERE f.id = assignments.value::uuid AND f.is_active
       )
    ) THEN RAISE EXCEPTION 'USER_PROVISIONING_ASSIGNMENT_INVALID' USING ERRCODE = '22023'; END IF;
    IF (SELECT count(*) FROM pg_catalog.jsonb_array_elements_text(v_assignments) AS assignments(value))
       <> (SELECT count(DISTINCT assignments.value) FROM pg_catalog.jsonb_array_elements_text(v_assignments) AS assignments(value))
    THEN RAISE EXCEPTION 'USER_PROVISIONING_ASSIGNMENT_DUPLICATE' USING ERRCODE = '22023'; END IF;
  ELSIF v_role_name = 'DINAS_KESEHATAN' THEN
    IF v_facility_id IS NOT NULL OR v_region_id IS NOT NULL
      OR pg_catalog.jsonb_array_length(v_jurisdictions) = 0
      OR pg_catalog.jsonb_array_length(v_assignments) <> 0
    THEN RAISE EXCEPTION 'USER_PROVISIONING_DINAS_SCOPE_INVALID' USING ERRCODE = '22023'; END IF;
  ELSE
    IF v_facility_id IS NOT NULL OR v_region_id IS NOT NULL
      OR pg_catalog.jsonb_array_length(v_jurisdictions) <> 0
      OR pg_catalog.jsonb_array_length(v_assignments) <> 0
    THEN RAISE EXCEPTION 'USER_PROVISIONING_NATIONAL_SCOPE_INVALID' USING ERRCODE = '22023'; END IF;
  END IF;

  FOR v_item IN SELECT value FROM pg_catalog.jsonb_array_elements(v_jurisdictions)
  LOOP
    SELECT keys.key INTO v_scope_key
      FROM pg_catalog.jsonb_object_keys(v_item) AS keys(key)
     WHERE keys.key <> ALL (ARRAY['level', 'province_code', 'region_id'])
     LIMIT 1;
    IF v_scope_key IS NOT NULL THEN
      RAISE EXCEPTION 'USER_PROVISIONING_JURISDICTION_FIELD_NOT_ALLOWED: %', v_scope_key USING ERRCODE = '22023';
    END IF;
    v_scope_key := NULL;
    v_level := v_item ->> 'level';
    v_province_code := pg_catalog.btrim(v_item ->> 'province_code');
    v_region := nullif(v_item ->> 'region_id', '')::uuid;
    IF v_level = 'PROVINCE' THEN
      IF v_region IS NOT NULL OR NOT EXISTS (
        SELECT 1 FROM public.regions r WHERE r.province_code = v_province_code
      ) THEN RAISE EXCEPTION 'USER_PROVISIONING_JURISDICTION_INVALID' USING ERRCODE = '22023'; END IF;
    ELSIF v_level = 'CITY' THEN
      IF v_region IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.regions r WHERE r.id = v_region AND r.province_code = v_province_code
      ) THEN RAISE EXCEPTION 'USER_PROVISIONING_JURISDICTION_INVALID' USING ERRCODE = '22023'; END IF;
    ELSE
      RAISE EXCEPTION 'USER_PROVISIONING_JURISDICTION_LEVEL_INVALID' USING ERRCODE = '22023';
    END IF;
  END LOOP;
  IF (SELECT count(*) FROM pg_catalog.jsonb_array_elements(v_jurisdictions) AS jurisdictions(value))
     <> (SELECT count(DISTINCT jurisdictions.value) FROM pg_catalog.jsonb_array_elements(v_jurisdictions) AS jurisdictions(value))
  THEN RAISE EXCEPTION 'USER_PROVISIONING_JURISDICTION_DUPLICATE' USING ERRCODE = '22023'; END IF;

  INSERT INTO private.user_provisioning_sagas (
    idempotency_record_id, claim_token, actor_user_id, email, username, requested_payload
  ) VALUES (
    p_idempotency_record_id, p_claim_token, p_actor_user_id, v_email, v_username, p_payload
  )
  ON CONFLICT (idempotency_record_id) DO NOTHING;

  SELECT * INTO v_saga
    FROM private.user_provisioning_sagas
   WHERE idempotency_record_id = p_idempotency_record_id
   FOR UPDATE;
  IF v_saga.actor_user_id <> p_actor_user_id OR v_saga.requested_payload IS DISTINCT FROM p_payload THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SAGA_CONFLICT' USING ERRCODE = '40900';
  END IF;
  IF v_saga.state = 'AUTH_INVITE_PENDING' THEN
    UPDATE private.user_provisioning_sagas
       SET claim_token = p_claim_token, updated_at = pg_catalog.clock_timestamp()
     WHERE id = v_saga.id;
  ELSE
    RAISE EXCEPTION 'USER_PROVISIONING_SAGA_NOT_RETRYABLE' USING ERRCODE = '42501';
  END IF;

  RETURN pg_catalog.jsonb_build_object('saga_id', v_saga.id, 'state', 'AUTH_INVITE_PENDING');
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_user_provisioning_auth_invite(
  p_saga_id uuid,
  p_auth_user_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_row private.user_provisioning_sagas%ROWTYPE;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SERVICE_ROLE_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_saga_id IS NULL OR p_auth_user_id IS NULL THEN
    RAISE EXCEPTION 'USER_PROVISIONING_AUTH_ID_REQUIRED' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM private.user_provisioning_sagas WHERE id = p_saga_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_SAGA_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_row.state = 'AUTH_INVITED' AND v_row.auth_user_id = p_auth_user_id THEN
    RETURN pg_catalog.jsonb_build_object('status', 'AUTH_INVITED', 'saga_id', p_saga_id);
  END IF;
  IF EXISTS (SELECT 1 FROM public.users u WHERE u.auth_user_id = p_auth_user_id) THEN
    RAISE EXCEPTION 'USER_PROVISIONING_AUTH_ID_ALREADY_LINKED' USING ERRCODE = '23505';
  END IF;
  IF v_row.state <> 'AUTH_INVITE_PENDING' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SAGA_STATE_INVALID' USING ERRCODE = '42501';
  END IF;
  UPDATE private.user_provisioning_sagas
     SET auth_user_id = p_auth_user_id,
         state = 'AUTH_INVITED',
         updated_at = pg_catalog.clock_timestamp()
   WHERE id = p_saga_id;
  RETURN pg_catalog.jsonb_build_object('status', 'AUTH_INVITED', 'saga_id', p_saga_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.mark_user_provisioning_reconciliation(
  p_saga_id uuid,
  p_auth_user_id uuid,
  p_failure_code text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_row private.user_provisioning_sagas%ROWTYPE;
  v_idempotency_state text;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SERVICE_ROLE_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_saga_id IS NULL OR p_failure_code IS NULL OR p_failure_code !~ '^[A-Z0-9_]{1,64}$' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_RECONCILIATION_INVALID' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM private.user_provisioning_sagas WHERE id = p_saga_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_SAGA_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_row.state = 'PROFILE_CREATED' THEN
    RETURN pg_catalog.jsonb_build_object('status', 'PROFILE_CREATED', 'saga_id', p_saga_id);
  END IF;
  IF v_row.state = 'RECONCILIATION_REQUIRED' THEN
    RETURN pg_catalog.jsonb_build_object('status', 'RECONCILIATION_REQUIRED', 'saga_id', p_saga_id);
  END IF;
  SELECT state INTO v_idempotency_state
    FROM private.api_idempotency_records
   WHERE id = v_row.idempotency_record_id
   FOR UPDATE;
  UPDATE private.user_provisioning_sagas s
     SET state = 'RECONCILIATION_REQUIRED',
         auth_user_id = CASE
           WHEN p_auth_user_id IS NOT NULL
            AND NOT EXISTS (
              SELECT 1 FROM private.user_provisioning_sagas other
               WHERE other.auth_user_id = p_auth_user_id
                 AND other.id <> p_saga_id
            )
           THEN p_auth_user_id
           ELSE s.auth_user_id
         END,
         failure_code = p_failure_code,
         updated_at = pg_catalog.clock_timestamp()
   WHERE s.id = p_saga_id;
  IF v_idempotency_state = 'IN_PROGRESS' THEN
    PERFORM public.release_api_idempotency_key(
      v_row.idempotency_record_id,
      v_row.claim_token,
      false,
      p_failure_code
    );
  ELSIF v_idempotency_state IS DISTINCT FROM 'RECONCILIATION_REQUIRED' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_IDEMPOTENCY_STATE_INVALID' USING ERRCODE = '55000';
  END IF;
  RETURN pg_catalog.jsonb_build_object('status', 'RECONCILIATION_REQUIRED', 'saga_id', p_saga_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_user_provisioning(
  p_saga_id uuid,
  p_response_meta jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_row private.user_provisioning_sagas%ROWTYPE;
  v_actor_role text;
  v_actor_active boolean;
  v_actor_super_admin boolean;
  v_payload jsonb;
  v_role_name text;
  v_role_id uuid;
  v_role_display_name text;
  v_facility_id uuid;
  v_region_id uuid;
  v_user_id uuid;
  v_user public.users%ROWTYPE;
  v_jurisdiction jsonb;
  v_assignment_id uuid;
  v_result jsonb;
  v_response jsonb;
  v_warnings jsonb := '[]'::jsonb;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SERVICE_ROLE_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_saga_id IS NULL OR p_response_meta IS NULL OR pg_catalog.jsonb_typeof(p_response_meta) <> 'object' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_COMPLETE_INVALID' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM private.user_provisioning_sagas WHERE id = p_saga_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_SAGA_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_row.state = 'PROFILE_CREATED' AND v_row.response_user_id IS NOT NULL THEN
    SELECT id, username, full_name, email, phone, role_id, facility_id, region_id,
           is_active, is_first_login, is_super_admin, created_at, updated_at
      INTO v_user FROM public.users WHERE id = v_row.response_user_id;
    SELECT r.role_name, r.display_name INTO v_role_name, v_role_display_name
      FROM public.roles r WHERE r.id = v_user.role_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_PROFILE_ROLE_MISSING' USING ERRCODE = 'P0002'; END IF;
    v_result := pg_catalog.jsonb_build_object(
      'success', true,
      'data', pg_catalog.jsonb_build_object(
        'id', v_user.id, 'username', v_user.username, 'full_name', v_user.full_name,
        'email', v_user.email, 'phone', v_user.phone,
        'role', pg_catalog.jsonb_build_object('id', v_user.role_id, 'name', v_role_name, 'display_name', v_role_display_name),
        'facility_id', v_user.facility_id, 'region_id', v_user.region_id,
        'is_active', v_user.is_active, 'is_first_login', v_user.is_first_login,
        'is_super_admin', v_user.is_super_admin, 'created_at', v_user.created_at,
        'updated_at', v_user.updated_at, 'warnings', v_warnings
      ),
      'meta', p_response_meta
    );
    RETURN v_result;
  END IF;
  IF v_row.state <> 'AUTH_INVITED' OR v_row.auth_user_id IS NULL THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SAGA_STATE_INVALID' USING ERRCODE = '42501';
  END IF;

  v_payload := v_row.requested_payload;
  v_role_name := v_payload ->> 'role_name';
  SELECT u.is_active, u.is_super_admin, r.role_name
    INTO v_actor_active, v_actor_super_admin, v_actor_role
    FROM public.users u JOIN public.roles r ON r.id = u.role_id
   WHERE u.id = v_row.actor_user_id;
  IF NOT FOUND OR NOT v_actor_active OR v_actor_role <> 'PLATFORM_ADMIN' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_ACTOR_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF v_role_name = 'PLATFORM_ADMIN' AND NOT v_actor_super_admin THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SUPER_ADMIN_REQUIRED' USING ERRCODE = '42501';
  END IF;
  SELECT r.id INTO v_role_id FROM public.roles r WHERE r.role_name = v_role_name;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_ROLE_INVALID' USING ERRCODE = '22023'; END IF;

  v_facility_id := nullif(v_payload ->> 'facility_id', '')::uuid;
  v_region_id := nullif(v_payload ->> 'region_id', '')::uuid;
  IF v_role_name = 'FIELD_ENGINEER'
    AND pg_catalog.jsonb_array_length(COALESCE(v_payload -> 'assignment_facility_ids', '[]'::jsonb)) = 0
  THEN v_warnings := pg_catalog.jsonb_build_array('NO_ACTIVE_ASSIGNMENTS'); END IF;

  PERFORM pg_catalog.set_config('ihss.audit_actor_user_id', v_row.actor_user_id::text, true);

  INSERT INTO public.users (
    auth_user_id, facility_id, region_id, role_id, username, full_name, email, phone,
    is_first_login, is_active, is_super_admin
  ) VALUES (
    v_row.auth_user_id,
    v_facility_id,
    v_region_id,
    v_role_id,
    v_row.username,
    pg_catalog.btrim(v_payload ->> 'full_name'),
    v_row.email,
    nullif(pg_catalog.btrim(v_payload ->> 'phone'), ''),
    true,
    true,
    false
  ) RETURNING * INTO v_user;
  v_user_id := v_user.id;

  FOR v_jurisdiction IN SELECT value FROM pg_catalog.jsonb_array_elements(COALESCE(v_payload -> 'jurisdictions', '[]'::jsonb))
  LOOP
    INSERT INTO public.user_jurisdictions (user_id, level, province_code, region_id, is_active)
    VALUES (
      v_user_id,
      (v_jurisdiction ->> 'level')::public.jurisdiction_level,
      pg_catalog.btrim(v_jurisdiction ->> 'province_code'),
      nullif(v_jurisdiction ->> 'region_id', '')::uuid,
      true
    );
  END LOOP;

  FOR v_assignment_id IN
    SELECT value::uuid FROM pg_catalog.jsonb_array_elements_text(COALESCE(v_payload -> 'assignment_facility_ids', '[]'::jsonb))
  LOOP
    INSERT INTO public.engineer_facility_assignments (user_id, facility_id, assigned_by, is_active)
    VALUES (v_user_id, v_assignment_id, v_row.actor_user_id, true);
  END LOOP;

  v_result := pg_catalog.jsonb_build_object(
    'id', v_user.id, 'username', v_user.username, 'full_name', v_user.full_name,
    'email', v_user.email, 'phone', v_user.phone,
    'role', pg_catalog.jsonb_build_object('id', v_user.role_id, 'name', v_role_name, 'display_name', (SELECT r.display_name FROM public.roles r WHERE r.id = v_role_id)),
    'facility_id', v_user.facility_id, 'region_id', v_user.region_id,
    'is_active', v_user.is_active, 'is_first_login', v_user.is_first_login,
    'is_super_admin', v_user.is_super_admin, 'created_at', v_user.created_at,
    'updated_at', v_user.updated_at, 'warnings', v_warnings
  );
  v_response := pg_catalog.jsonb_build_object('success', true, 'data', v_result, 'meta', p_response_meta);

  UPDATE private.user_provisioning_sagas
     SET state = 'PROFILE_CREATED', response_user_id = v_user_id,
         email = NULL, username = NULL,
         requested_payload = NULL, failure_code = NULL,
         resolved_at = pg_catalog.clock_timestamp(), updated_at = pg_catalog.clock_timestamp()
   WHERE id = p_saga_id;

  PERFORM public.complete_api_idempotency_key(
    v_row.idempotency_record_id,
    v_row.claim_token,
    201,
    v_response
  );
  RETURN v_response;
END;
$function$;

CREATE OR REPLACE FUNCTION public.list_user_provisioning_reconciliations()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'USER_PROVISIONING_RECONCILIATION_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', s.id, 'email', s.email, 'username', s.username, 'state', s.state,
        'auth_user_id', s.auth_user_id, 'failure_code', s.failure_code,
        'created_at', s.created_at, 'updated_at', s.updated_at
      ) ORDER BY s.created_at ASC
    ),
    '[]'::jsonb
  ) INTO v_result
  FROM private.user_provisioning_sagas s
  WHERE s.state = 'RECONCILIATION_REQUIRED'
     OR (s.state IN ('AUTH_INVITE_PENDING', 'AUTH_INVITED')
         AND EXISTS (
           SELECT 1 FROM private.api_idempotency_records i
            WHERE i.id = s.idempotency_record_id
              AND (
                i.state = 'RECONCILIATION_REQUIRED'
                OR (i.state = 'IN_PROGRESS' AND i.lease_expires_at <= pg_catalog.clock_timestamp())
              )
         ));
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.begin_user_provisioning(uuid,uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_user_provisioning_auth_invite(uuid,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.mark_user_provisioning_reconciliation(uuid,uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_user_provisioning(uuid,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.begin_user_provisioning(uuid,uuid,uuid,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.record_user_provisioning_auth_invite(uuid,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_user_provisioning_reconciliation(uuid,uuid,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_user_provisioning(uuid,jsonb) TO service_role;

REVOKE ALL ON FUNCTION public.list_user_provisioning_reconciliations() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_user_provisioning_reconciliations() TO authenticated;
 THEN
    RAISE EXCEPTION 'USER_PROVISIONING_RECONCILIATION_INVALID' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM private.user_provisioning_sagas WHERE id = p_saga_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_SAGA_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_row.state = 'PROFILE_CREATED' THEN
    RETURN pg_catalog.jsonb_build_object('status', 'PROFILE_CREATED', 'saga_id', p_saga_id);
  END IF;
  UPDATE private.user_provisioning_sagas
     SET state = 'RECONCILIATION_REQUIRED',
         auth_user_id = COALESCE(p_auth_user_id, auth_user_id),
         failure_code = p_failure_code,
         updated_at = pg_catalog.clock_timestamp()
   WHERE id = p_saga_id;
  PERFORM public.release_api_idempotency_key(
    v_row.idempotency_record_id,
    v_row.claim_token,
    false,
    p_failure_code
  );
  RETURN pg_catalog.jsonb_build_object('status', 'RECONCILIATION_REQUIRED', 'saga_id', p_saga_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_user_provisioning(
  p_saga_id uuid,
  p_response_meta jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_row private.user_provisioning_sagas%ROWTYPE;
  v_actor_role text;
  v_actor_active boolean;
  v_actor_super_admin boolean;
  v_payload jsonb;
  v_role_name text;
  v_role_id uuid;
  v_role_display_name text;
  v_facility_id uuid;
  v_region_id uuid;
  v_user_id uuid;
  v_user public.users%ROWTYPE;
  v_jurisdiction jsonb;
  v_assignment_id uuid;
  v_result jsonb;
  v_response jsonb;
  v_warnings jsonb := '[]'::jsonb;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SERVICE_ROLE_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_saga_id IS NULL OR p_response_meta IS NULL OR pg_catalog.jsonb_typeof(p_response_meta) <> 'object' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_COMPLETE_INVALID' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM private.user_provisioning_sagas WHERE id = p_saga_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_SAGA_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_row.state = 'PROFILE_CREATED' AND v_row.response_user_id IS NOT NULL THEN
    SELECT id, username, full_name, email, phone, role_id, facility_id, region_id,
           is_active, is_first_login, is_super_admin, created_at, updated_at
      INTO v_user FROM public.users WHERE id = v_row.response_user_id;
    SELECT r.role_name, r.display_name INTO v_role_name, v_role_display_name
      FROM public.roles r WHERE r.id = v_user.role_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_PROFILE_ROLE_MISSING' USING ERRCODE = 'P0002'; END IF;
    v_result := pg_catalog.jsonb_build_object(
      'success', true,
      'data', pg_catalog.jsonb_build_object(
        'id', v_user.id, 'username', v_user.username, 'full_name', v_user.full_name,
        'email', v_user.email, 'phone', v_user.phone,
        'role', pg_catalog.jsonb_build_object('id', v_user.role_id, 'name', v_role_name, 'display_name', v_role_display_name),
        'facility_id', v_user.facility_id, 'region_id', v_user.region_id,
        'is_active', v_user.is_active, 'is_first_login', v_user.is_first_login,
        'is_super_admin', v_user.is_super_admin, 'created_at', v_user.created_at,
        'updated_at', v_user.updated_at, 'warnings', v_warnings
      ),
      'meta', p_response_meta
    );
    RETURN v_result;
  END IF;
  IF v_row.state <> 'AUTH_INVITED' OR v_row.auth_user_id IS NULL THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SAGA_STATE_INVALID' USING ERRCODE = '42501';
  END IF;

  v_payload := v_row.requested_payload;
  v_role_name := v_payload ->> 'role_name';
  SELECT u.is_active, u.is_super_admin, r.role_name
    INTO v_actor_active, v_actor_super_admin, v_actor_role
    FROM public.users u JOIN public.roles r ON r.id = u.role_id
   WHERE u.id = v_row.actor_user_id;
  IF NOT FOUND OR NOT v_actor_active OR v_actor_role <> 'PLATFORM_ADMIN' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_ACTOR_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF v_role_name = 'PLATFORM_ADMIN' AND NOT v_actor_super_admin THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SUPER_ADMIN_REQUIRED' USING ERRCODE = '42501';
  END IF;
  SELECT r.id INTO v_role_id FROM public.roles r WHERE r.role_name = v_role_name;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_ROLE_INVALID' USING ERRCODE = '22023'; END IF;

  v_facility_id := nullif(v_payload ->> 'facility_id', '')::uuid;
  v_region_id := nullif(v_payload ->> 'region_id', '')::uuid;
  IF v_role_name = 'FIELD_ENGINEER'
    AND pg_catalog.jsonb_array_length(COALESCE(v_payload -> 'assignment_facility_ids', '[]'::jsonb)) = 0
  THEN v_warnings := pg_catalog.jsonb_build_array('NO_ACTIVE_ASSIGNMENTS'); END IF;

  PERFORM pg_catalog.set_config('ihss.audit_actor_user_id', v_row.actor_user_id::text, true);

  INSERT INTO public.users (
    auth_user_id, facility_id, region_id, role_id, username, full_name, email, phone,
    is_first_login, is_active, is_super_admin
  ) VALUES (
    v_row.auth_user_id,
    v_facility_id,
    v_region_id,
    v_role_id,
    v_row.username,
    pg_catalog.btrim(v_payload ->> 'full_name'),
    v_row.email,
    nullif(pg_catalog.btrim(v_payload ->> 'phone'), ''),
    true,
    true,
    false
  ) RETURNING * INTO v_user;
  v_user_id := v_user.id;

  FOR v_jurisdiction IN SELECT value FROM pg_catalog.jsonb_array_elements(COALESCE(v_payload -> 'jurisdictions', '[]'::jsonb))
  LOOP
    INSERT INTO public.user_jurisdictions (user_id, level, province_code, region_id, is_active)
    VALUES (
      v_user_id,
      (v_jurisdiction ->> 'level')::public.jurisdiction_level,
      pg_catalog.btrim(v_jurisdiction ->> 'province_code'),
      nullif(v_jurisdiction ->> 'region_id', '')::uuid,
      true
    );
  END LOOP;

  FOR v_assignment_id IN
    SELECT value::uuid FROM pg_catalog.jsonb_array_elements_text(COALESCE(v_payload -> 'assignment_facility_ids', '[]'::jsonb))
  LOOP
    INSERT INTO public.engineer_facility_assignments (user_id, facility_id, assigned_by, is_active)
    VALUES (v_user_id, v_assignment_id, v_row.actor_user_id, true);
  END LOOP;

  v_result := pg_catalog.jsonb_build_object(
    'id', v_user.id, 'username', v_user.username, 'full_name', v_user.full_name,
    'email', v_user.email, 'phone', v_user.phone,
    'role', pg_catalog.jsonb_build_object('id', v_user.role_id, 'name', v_role_name, 'display_name', (SELECT r.display_name FROM public.roles r WHERE r.id = v_role_id)),
    'facility_id', v_user.facility_id, 'region_id', v_user.region_id,
    'is_active', v_user.is_active, 'is_first_login', v_user.is_first_login,
    'is_super_admin', v_user.is_super_admin, 'created_at', v_user.created_at,
    'updated_at', v_user.updated_at, 'warnings', v_warnings
  );
  v_response := pg_catalog.jsonb_build_object('success', true, 'data', v_result, 'meta', p_response_meta);

  UPDATE private.user_provisioning_sagas
     SET state = 'PROFILE_CREATED', response_user_id = v_user_id,
         requested_payload = NULL, failure_code = NULL,
         resolved_at = pg_catalog.clock_timestamp(), updated_at = pg_catalog.clock_timestamp()
   WHERE id = p_saga_id;

  PERFORM public.complete_api_idempotency_key(
    v_row.idempotency_record_id,
    v_row.claim_token,
    201,
    v_response
  );
  RETURN v_response;
END;
$function$;

CREATE OR REPLACE FUNCTION public.list_user_provisioning_reconciliations()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'USER_PROVISIONING_RECONCILIATION_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', s.id, 'email', s.email, 'username', s.username,
        'auth_user_id', s.auth_user_id, 'failure_code', s.failure_code,
        'created_at', s.created_at, 'updated_at', s.updated_at
      ) ORDER BY s.created_at ASC
    ),
    '[]'::jsonb
  ) INTO v_result
  FROM private.user_provisioning_sagas s
  WHERE s.state = 'RECONCILIATION_REQUIRED';
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.begin_user_provisioning(uuid,uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_user_provisioning_auth_invite(uuid,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.mark_user_provisioning_reconciliation(uuid,uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_user_provisioning(uuid,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.begin_user_provisioning(uuid,uuid,uuid,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.record_user_provisioning_auth_invite(uuid,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_user_provisioning_reconciliation(uuid,uuid,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_user_provisioning(uuid,jsonb) TO service_role;

REVOKE ALL ON FUNCTION public.list_user_provisioning_reconciliations() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_user_provisioning_reconciliations() TO authenticated;
 THEN
    RAISE EXCEPTION 'USER_PROVISIONING_RECONCILIATION_INVALID' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM private.user_provisioning_sagas WHERE id = p_saga_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_SAGA_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_row.state = 'PROFILE_CREATED' THEN
    RETURN pg_catalog.jsonb_build_object('status', 'PROFILE_CREATED', 'saga_id', p_saga_id);
  END IF;
  IF v_row.state = 'RECONCILIATION_REQUIRED' THEN
    RETURN pg_catalog.jsonb_build_object('status', 'RECONCILIATION_REQUIRED', 'saga_id', p_saga_id);
  END IF;
  SELECT state INTO v_idempotency_state
    FROM private.api_idempotency_records
   WHERE id = v_row.idempotency_record_id
   FOR UPDATE;
  UPDATE private.user_provisioning_sagas s
     SET state = 'RECONCILIATION_REQUIRED',
         auth_user_id = CASE
           WHEN p_auth_user_id IS NOT NULL
            AND NOT EXISTS (
              SELECT 1 FROM private.user_provisioning_sagas other
               WHERE other.auth_user_id = p_auth_user_id
                 AND other.id <> p_saga_id
            )
           THEN p_auth_user_id
           ELSE s.auth_user_id
         END,
         failure_code = p_failure_code,
         updated_at = pg_catalog.clock_timestamp()
   WHERE s.id = p_saga_id;
  IF v_idempotency_state = 'IN_PROGRESS' THEN
    PERFORM public.release_api_idempotency_key(
      v_row.idempotency_record_id,
      v_row.claim_token,
      false,
      p_failure_code
    );
  ELSIF v_idempotency_state <> 'RECONCILIATION_REQUIRED' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_IDEMPOTENCY_STATE_INVALID' USING ERRCODE = '55000';
  END IF;
  RETURN pg_catalog.jsonb_build_object('status', 'RECONCILIATION_REQUIRED', 'saga_id', p_saga_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_user_provisioning(
  p_saga_id uuid,
  p_response_meta jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_row private.user_provisioning_sagas%ROWTYPE;
  v_actor_role text;
  v_actor_active boolean;
  v_actor_super_admin boolean;
  v_payload jsonb;
  v_role_name text;
  v_role_id uuid;
  v_role_display_name text;
  v_facility_id uuid;
  v_region_id uuid;
  v_user_id uuid;
  v_user public.users%ROWTYPE;
  v_jurisdiction jsonb;
  v_assignment_id uuid;
  v_result jsonb;
  v_response jsonb;
  v_warnings jsonb := '[]'::jsonb;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SERVICE_ROLE_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_saga_id IS NULL OR p_response_meta IS NULL OR pg_catalog.jsonb_typeof(p_response_meta) <> 'object' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_COMPLETE_INVALID' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM private.user_provisioning_sagas WHERE id = p_saga_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_SAGA_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_row.state = 'PROFILE_CREATED' AND v_row.response_user_id IS NOT NULL THEN
    SELECT id, username, full_name, email, phone, role_id, facility_id, region_id,
           is_active, is_first_login, is_super_admin, created_at, updated_at
      INTO v_user FROM public.users WHERE id = v_row.response_user_id;
    SELECT r.role_name, r.display_name INTO v_role_name, v_role_display_name
      FROM public.roles r WHERE r.id = v_user.role_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_PROFILE_ROLE_MISSING' USING ERRCODE = 'P0002'; END IF;
    v_result := pg_catalog.jsonb_build_object(
      'success', true,
      'data', pg_catalog.jsonb_build_object(
        'id', v_user.id, 'username', v_user.username, 'full_name', v_user.full_name,
        'email', v_user.email, 'phone', v_user.phone,
        'role', pg_catalog.jsonb_build_object('id', v_user.role_id, 'name', v_role_name, 'display_name', v_role_display_name),
        'facility_id', v_user.facility_id, 'region_id', v_user.region_id,
        'is_active', v_user.is_active, 'is_first_login', v_user.is_first_login,
        'is_super_admin', v_user.is_super_admin, 'created_at', v_user.created_at,
        'updated_at', v_user.updated_at, 'warnings', v_warnings
      ),
      'meta', p_response_meta
    );
    RETURN v_result;
  END IF;
  IF v_row.state <> 'AUTH_INVITED' OR v_row.auth_user_id IS NULL THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SAGA_STATE_INVALID' USING ERRCODE = '42501';
  END IF;

  v_payload := v_row.requested_payload;
  v_role_name := v_payload ->> 'role_name';
  SELECT u.is_active, u.is_super_admin, r.role_name
    INTO v_actor_active, v_actor_super_admin, v_actor_role
    FROM public.users u JOIN public.roles r ON r.id = u.role_id
   WHERE u.id = v_row.actor_user_id;
  IF NOT FOUND OR NOT v_actor_active OR v_actor_role <> 'PLATFORM_ADMIN' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_ACTOR_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF v_role_name = 'PLATFORM_ADMIN' AND NOT v_actor_super_admin THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SUPER_ADMIN_REQUIRED' USING ERRCODE = '42501';
  END IF;
  SELECT r.id INTO v_role_id FROM public.roles r WHERE r.role_name = v_role_name;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_ROLE_INVALID' USING ERRCODE = '22023'; END IF;

  v_facility_id := nullif(v_payload ->> 'facility_id', '')::uuid;
  v_region_id := nullif(v_payload ->> 'region_id', '')::uuid;
  IF v_role_name = 'FIELD_ENGINEER'
    AND pg_catalog.jsonb_array_length(COALESCE(v_payload -> 'assignment_facility_ids', '[]'::jsonb)) = 0
  THEN v_warnings := pg_catalog.jsonb_build_array('NO_ACTIVE_ASSIGNMENTS'); END IF;

  PERFORM pg_catalog.set_config('ihss.audit_actor_user_id', v_row.actor_user_id::text, true);

  INSERT INTO public.users (
    auth_user_id, facility_id, region_id, role_id, username, full_name, email, phone,
    is_first_login, is_active, is_super_admin
  ) VALUES (
    v_row.auth_user_id,
    v_facility_id,
    v_region_id,
    v_role_id,
    v_row.username,
    pg_catalog.btrim(v_payload ->> 'full_name'),
    v_row.email,
    nullif(pg_catalog.btrim(v_payload ->> 'phone'), ''),
    true,
    true,
    false
  ) RETURNING * INTO v_user;
  v_user_id := v_user.id;

  FOR v_jurisdiction IN SELECT value FROM pg_catalog.jsonb_array_elements(COALESCE(v_payload -> 'jurisdictions', '[]'::jsonb))
  LOOP
    INSERT INTO public.user_jurisdictions (user_id, level, province_code, region_id, is_active)
    VALUES (
      v_user_id,
      (v_jurisdiction ->> 'level')::public.jurisdiction_level,
      pg_catalog.btrim(v_jurisdiction ->> 'province_code'),
      nullif(v_jurisdiction ->> 'region_id', '')::uuid,
      true
    );
  END LOOP;

  FOR v_assignment_id IN
    SELECT value::uuid FROM pg_catalog.jsonb_array_elements_text(COALESCE(v_payload -> 'assignment_facility_ids', '[]'::jsonb))
  LOOP
    INSERT INTO public.engineer_facility_assignments (user_id, facility_id, assigned_by, is_active)
    VALUES (v_user_id, v_assignment_id, v_row.actor_user_id, true);
  END LOOP;

  v_result := pg_catalog.jsonb_build_object(
    'id', v_user.id, 'username', v_user.username, 'full_name', v_user.full_name,
    'email', v_user.email, 'phone', v_user.phone,
    'role', pg_catalog.jsonb_build_object('id', v_user.role_id, 'name', v_role_name, 'display_name', (SELECT r.display_name FROM public.roles r WHERE r.id = v_role_id)),
    'facility_id', v_user.facility_id, 'region_id', v_user.region_id,
    'is_active', v_user.is_active, 'is_first_login', v_user.is_first_login,
    'is_super_admin', v_user.is_super_admin, 'created_at', v_user.created_at,
    'updated_at', v_user.updated_at, 'warnings', v_warnings
  );
  v_response := pg_catalog.jsonb_build_object('success', true, 'data', v_result, 'meta', p_response_meta);

  UPDATE private.user_provisioning_sagas
     SET state = 'PROFILE_CREATED', response_user_id = v_user_id,
         requested_payload = NULL, failure_code = NULL,
         resolved_at = pg_catalog.clock_timestamp(), updated_at = pg_catalog.clock_timestamp()
   WHERE id = p_saga_id;

  PERFORM public.complete_api_idempotency_key(
    v_row.idempotency_record_id,
    v_row.claim_token,
    201,
    v_response
  );
  RETURN v_response;
END;
$function$;

CREATE OR REPLACE FUNCTION public.list_user_provisioning_reconciliations()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'USER_PROVISIONING_RECONCILIATION_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', s.id, 'email', s.email, 'username', s.username,
        'auth_user_id', s.auth_user_id, 'failure_code', s.failure_code,
        'created_at', s.created_at, 'updated_at', s.updated_at
      ) ORDER BY s.created_at ASC
    ),
    '[]'::jsonb
  ) INTO v_result
  FROM private.user_provisioning_sagas s
  WHERE s.state = 'RECONCILIATION_REQUIRED'
     OR (s.state IN ('AUTH_INVITE_PENDING', 'AUTH_INVITED')
         AND EXISTS (
           SELECT 1 FROM private.api_idempotency_records i
            WHERE i.id = s.idempotency_record_id
              AND i.state = 'RECONCILIATION_REQUIRED'
         ));
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.begin_user_provisioning(uuid,uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_user_provisioning_auth_invite(uuid,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.mark_user_provisioning_reconciliation(uuid,uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_user_provisioning(uuid,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.begin_user_provisioning(uuid,uuid,uuid,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.record_user_provisioning_auth_invite(uuid,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_user_provisioning_reconciliation(uuid,uuid,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_user_provisioning(uuid,jsonb) TO service_role;

REVOKE ALL ON FUNCTION public.list_user_provisioning_reconciliations() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_user_provisioning_reconciliations() TO authenticated;
 THEN
    RAISE EXCEPTION 'USER_PROVISIONING_RECONCILIATION_INVALID' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM private.user_provisioning_sagas WHERE id = p_saga_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_SAGA_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_row.state = 'PROFILE_CREATED' THEN
    RETURN pg_catalog.jsonb_build_object('status', 'PROFILE_CREATED', 'saga_id', p_saga_id);
  END IF;
  UPDATE private.user_provisioning_sagas
     SET state = 'RECONCILIATION_REQUIRED',
         auth_user_id = COALESCE(p_auth_user_id, auth_user_id),
         failure_code = p_failure_code,
         updated_at = pg_catalog.clock_timestamp()
   WHERE id = p_saga_id;
  PERFORM public.release_api_idempotency_key(
    v_row.idempotency_record_id,
    v_row.claim_token,
    false,
    p_failure_code
  );
  RETURN pg_catalog.jsonb_build_object('status', 'RECONCILIATION_REQUIRED', 'saga_id', p_saga_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_user_provisioning(
  p_saga_id uuid,
  p_response_meta jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_row private.user_provisioning_sagas%ROWTYPE;
  v_actor_role text;
  v_actor_active boolean;
  v_actor_super_admin boolean;
  v_payload jsonb;
  v_role_name text;
  v_role_id uuid;
  v_role_display_name text;
  v_facility_id uuid;
  v_region_id uuid;
  v_user_id uuid;
  v_user public.users%ROWTYPE;
  v_jurisdiction jsonb;
  v_assignment_id uuid;
  v_result jsonb;
  v_response jsonb;
  v_warnings jsonb := '[]'::jsonb;
BEGIN
  IF (auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SERVICE_ROLE_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_saga_id IS NULL OR p_response_meta IS NULL OR pg_catalog.jsonb_typeof(p_response_meta) <> 'object' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_COMPLETE_INVALID' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM private.user_provisioning_sagas WHERE id = p_saga_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_SAGA_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_row.state = 'PROFILE_CREATED' AND v_row.response_user_id IS NOT NULL THEN
    SELECT id, username, full_name, email, phone, role_id, facility_id, region_id,
           is_active, is_first_login, is_super_admin, created_at, updated_at
      INTO v_user FROM public.users WHERE id = v_row.response_user_id;
    SELECT r.role_name, r.display_name INTO v_role_name, v_role_display_name
      FROM public.roles r WHERE r.id = v_user.role_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_PROFILE_ROLE_MISSING' USING ERRCODE = 'P0002'; END IF;
    v_result := pg_catalog.jsonb_build_object(
      'success', true,
      'data', pg_catalog.jsonb_build_object(
        'id', v_user.id, 'username', v_user.username, 'full_name', v_user.full_name,
        'email', v_user.email, 'phone', v_user.phone,
        'role', pg_catalog.jsonb_build_object('id', v_user.role_id, 'name', v_role_name, 'display_name', v_role_display_name),
        'facility_id', v_user.facility_id, 'region_id', v_user.region_id,
        'is_active', v_user.is_active, 'is_first_login', v_user.is_first_login,
        'is_super_admin', v_user.is_super_admin, 'created_at', v_user.created_at,
        'updated_at', v_user.updated_at, 'warnings', v_warnings
      ),
      'meta', p_response_meta
    );
    RETURN v_result;
  END IF;
  IF v_row.state <> 'AUTH_INVITED' OR v_row.auth_user_id IS NULL THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SAGA_STATE_INVALID' USING ERRCODE = '42501';
  END IF;

  v_payload := v_row.requested_payload;
  v_role_name := v_payload ->> 'role_name';
  SELECT u.is_active, u.is_super_admin, r.role_name
    INTO v_actor_active, v_actor_super_admin, v_actor_role
    FROM public.users u JOIN public.roles r ON r.id = u.role_id
   WHERE u.id = v_row.actor_user_id;
  IF NOT FOUND OR NOT v_actor_active OR v_actor_role <> 'PLATFORM_ADMIN' THEN
    RAISE EXCEPTION 'USER_PROVISIONING_ACTOR_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF v_role_name = 'PLATFORM_ADMIN' AND NOT v_actor_super_admin THEN
    RAISE EXCEPTION 'USER_PROVISIONING_SUPER_ADMIN_REQUIRED' USING ERRCODE = '42501';
  END IF;
  SELECT r.id INTO v_role_id FROM public.roles r WHERE r.role_name = v_role_name;
  IF NOT FOUND THEN RAISE EXCEPTION 'USER_PROVISIONING_ROLE_INVALID' USING ERRCODE = '22023'; END IF;

  v_facility_id := nullif(v_payload ->> 'facility_id', '')::uuid;
  v_region_id := nullif(v_payload ->> 'region_id', '')::uuid;
  IF v_role_name = 'FIELD_ENGINEER'
    AND pg_catalog.jsonb_array_length(COALESCE(v_payload -> 'assignment_facility_ids', '[]'::jsonb)) = 0
  THEN v_warnings := pg_catalog.jsonb_build_array('NO_ACTIVE_ASSIGNMENTS'); END IF;

  PERFORM pg_catalog.set_config('ihss.audit_actor_user_id', v_row.actor_user_id::text, true);

  INSERT INTO public.users (
    auth_user_id, facility_id, region_id, role_id, username, full_name, email, phone,
    is_first_login, is_active, is_super_admin
  ) VALUES (
    v_row.auth_user_id,
    v_facility_id,
    v_region_id,
    v_role_id,
    v_row.username,
    pg_catalog.btrim(v_payload ->> 'full_name'),
    v_row.email,
    nullif(pg_catalog.btrim(v_payload ->> 'phone'), ''),
    true,
    true,
    false
  ) RETURNING * INTO v_user;
  v_user_id := v_user.id;

  FOR v_jurisdiction IN SELECT value FROM pg_catalog.jsonb_array_elements(COALESCE(v_payload -> 'jurisdictions', '[]'::jsonb))
  LOOP
    INSERT INTO public.user_jurisdictions (user_id, level, province_code, region_id, is_active)
    VALUES (
      v_user_id,
      (v_jurisdiction ->> 'level')::public.jurisdiction_level,
      pg_catalog.btrim(v_jurisdiction ->> 'province_code'),
      nullif(v_jurisdiction ->> 'region_id', '')::uuid,
      true
    );
  END LOOP;

  FOR v_assignment_id IN
    SELECT value::uuid FROM pg_catalog.jsonb_array_elements_text(COALESCE(v_payload -> 'assignment_facility_ids', '[]'::jsonb))
  LOOP
    INSERT INTO public.engineer_facility_assignments (user_id, facility_id, assigned_by, is_active)
    VALUES (v_user_id, v_assignment_id, v_row.actor_user_id, true);
  END LOOP;

  v_result := pg_catalog.jsonb_build_object(
    'id', v_user.id, 'username', v_user.username, 'full_name', v_user.full_name,
    'email', v_user.email, 'phone', v_user.phone,
    'role', pg_catalog.jsonb_build_object('id', v_user.role_id, 'name', v_role_name, 'display_name', (SELECT r.display_name FROM public.roles r WHERE r.id = v_role_id)),
    'facility_id', v_user.facility_id, 'region_id', v_user.region_id,
    'is_active', v_user.is_active, 'is_first_login', v_user.is_first_login,
    'is_super_admin', v_user.is_super_admin, 'created_at', v_user.created_at,
    'updated_at', v_user.updated_at, 'warnings', v_warnings
  );
  v_response := pg_catalog.jsonb_build_object('success', true, 'data', v_result, 'meta', p_response_meta);

  UPDATE private.user_provisioning_sagas
     SET state = 'PROFILE_CREATED', response_user_id = v_user_id,
         requested_payload = NULL, failure_code = NULL,
         resolved_at = pg_catalog.clock_timestamp(), updated_at = pg_catalog.clock_timestamp()
   WHERE id = p_saga_id;

  PERFORM public.complete_api_idempotency_key(
    v_row.idempotency_record_id,
    v_row.claim_token,
    201,
    v_response
  );
  RETURN v_response;
END;
$function$;

CREATE OR REPLACE FUNCTION public.list_user_provisioning_reconciliations()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'USER_PROVISIONING_RECONCILIATION_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', s.id, 'email', s.email, 'username', s.username,
        'auth_user_id', s.auth_user_id, 'failure_code', s.failure_code,
        'created_at', s.created_at, 'updated_at', s.updated_at
      ) ORDER BY s.created_at ASC
    ),
    '[]'::jsonb
  ) INTO v_result
  FROM private.user_provisioning_sagas s
  WHERE s.state = 'RECONCILIATION_REQUIRED';
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.begin_user_provisioning(uuid,uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_user_provisioning_auth_invite(uuid,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.mark_user_provisioning_reconciliation(uuid,uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_user_provisioning(uuid,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.begin_user_provisioning(uuid,uuid,uuid,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.record_user_provisioning_auth_invite(uuid,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_user_provisioning_reconciliation(uuid,uuid,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_user_provisioning(uuid,jsonb) TO service_role;

REVOKE ALL ON FUNCTION public.list_user_provisioning_reconciliations() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_user_provisioning_reconciliations() TO authenticated;
