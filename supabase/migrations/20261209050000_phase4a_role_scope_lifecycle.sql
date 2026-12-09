-- Phase 4A-05/06: guarded role, scope and user lifecycle mutations.
-- The caller uses its verified JWT. No actor ID is accepted from the request.
-- The role/scope/lifecycle changes and their audit entries share one transaction.

ALTER TABLE public.audit_log
  ADD COLUMN IF NOT EXISTS reason text;

ALTER TABLE public.audit_log
  ADD CONSTRAINT audit_log_reason_length
  CHECK (reason IS NULL OR pg_catalog.char_length(pg_catalog.btrim(reason)) BETWEEN 8 AND 500);

COMMENT ON COLUMN public.audit_log.reason IS
  'Human-entered rationale for privileged administrative changes. Null for events that do not require a reason.';

CREATE OR REPLACE FUNCTION public.write_audit_log()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user uuid := private.current_audit_actor_id();
  v_record_id uuid;
  v_action public.audit_action;
  v_reason text := nullif(pg_catalog.btrim(pg_catalog.current_setting('ihss.audit_reason', true)), '');
BEGIN
  v_record_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.id ELSE NEW.id END;

  v_action := CASE
    WHEN TG_OP = 'INSERT' THEN 'CREATE'::public.audit_action
    WHEN TG_OP = 'DELETE' THEN 'DELETE'::public.audit_action
    WHEN (pg_catalog.to_jsonb(OLD) ? 'status')
      AND (pg_catalog.to_jsonb(OLD) ->> 'status') IS DISTINCT FROM (pg_catalog.to_jsonb(NEW) ->> 'status')
      THEN 'STATUS_CHANGE'::public.audit_action
    ELSE 'UPDATE'::public.audit_action
  END;

  INSERT INTO public.audit_log (
    user_id, actor_type, action, table_name, record_id,
    before_data, after_data, reason
  ) VALUES (
    v_user,
    CASE WHEN v_user IS NULL THEN 'SYSTEM'::public.actor_type ELSE 'USER'::public.actor_type END,
    v_action,
    TG_TABLE_NAME,
    v_record_id,
    CASE WHEN TG_OP <> 'INSERT' THEN pg_catalog.to_jsonb(OLD) END,
    CASE WHEN TG_OP <> 'DELETE' THEN pg_catalog.to_jsonb(NEW) END,
    v_reason
  );

  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END;
$function$;

REVOKE ALL ON FUNCTION public.write_audit_log() FROM PUBLIC, anon, authenticated;

-- This helper checks whether an existing set of scope rows is compatible with
-- a proposed role. It is callable only by function owners, not API roles.
CREATE OR REPLACE FUNCTION private.user_scope_matches_role(
  p_user_id uuid,
  p_role_name text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT COALESCE((
    SELECT CASE p_role_name
      WHEN 'FACILITY_ADMIN' THEN
        u.facility_id IS NOT NULL
        AND u.region_id IS NULL
        AND NOT EXISTS (
          SELECT 1 FROM public.user_jurisdictions j
          WHERE j.user_id = u.id AND j.is_active
        )
        AND NOT EXISTS (
          SELECT 1 FROM public.engineer_facility_assignments a
          WHERE a.user_id = u.id AND a.is_active
        )
      WHEN 'FIELD_ENGINEER' THEN
        u.facility_id IS NULL
        -- region_id is retained as home-region metadata; facility assignments govern access.
        AND NOT EXISTS (
          SELECT 1 FROM public.user_jurisdictions j
          WHERE j.user_id = u.id AND j.is_active
        )
      WHEN 'DINAS_KESEHATAN' THEN
        u.facility_id IS NULL
        -- region_id is descriptive only; active jurisdiction rows govern access.
        AND EXISTS (
          SELECT 1 FROM public.user_jurisdictions j
          WHERE j.user_id = u.id AND j.is_active
        )
        AND NOT EXISTS (
          SELECT 1 FROM public.engineer_facility_assignments a
          WHERE a.user_id = u.id AND a.is_active
        )
      WHEN 'PLATFORM_ADMIN' THEN
        u.facility_id IS NULL
        AND u.region_id IS NULL
        AND NOT EXISTS (
          SELECT 1 FROM public.user_jurisdictions j
          WHERE j.user_id = u.id AND j.is_active
        )
        AND NOT EXISTS (
          SELECT 1 FROM public.engineer_facility_assignments a
          WHERE a.user_id = u.id AND a.is_active
        )
      WHEN 'KEMENKES' THEN
        u.facility_id IS NULL
        AND u.region_id IS NULL
        AND NOT EXISTS (
          SELECT 1 FROM public.user_jurisdictions j
          WHERE j.user_id = u.id AND j.is_active
        )
        AND NOT EXISTS (
          SELECT 1 FROM public.engineer_facility_assignments a
          WHERE a.user_id = u.id AND a.is_active
        )
      ELSE false
    END
    FROM public.users u
    WHERE u.id = p_user_id
  ), false);
$function$;

REVOKE ALL ON FUNCTION private.user_scope_matches_role(uuid, text) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.assign_user_role(
  p_target_user_id uuid,
  p_role_name text,
  p_reason text,
  p_expected_updated_at timestamptz
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_id uuid := private.current_app_user_id();
  v_target public.users%ROWTYPE;
  v_role_id uuid;
  v_role_display_name text;
BEGIN
  IF auth.uid() IS NULL OR v_actor_id IS NULL
    OR NOT private.is_active_app_user()
    OR NOT private.is_platform_admin()
    OR NOT private.current_is_super_admin()
  THEN
    RAISE EXCEPTION 'USER_ROLE_ASSIGN_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF p_target_user_id IS NULL OR p_role_name IS NULL
    OR p_role_name NOT IN ('FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES')
  THEN
    RAISE EXCEPTION 'USER_ROLE_ASSIGN_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_target_user_id = v_actor_id THEN
    RAISE EXCEPTION 'USER_ROLE_SELF_CHANGE_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF p_expected_updated_at IS NULL THEN
    RAISE EXCEPTION 'USER_PRECONDITION_REQUIRED' USING ERRCODE = '22023';
  END IF;
  IF p_reason IS NULL OR pg_catalog.char_length(pg_catalog.btrim(p_reason)) NOT BETWEEN 8 AND 500 THEN
    RAISE EXCEPTION 'USER_ADMIN_REASON_INVALID' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_target
    FROM public.users u
   WHERE u.id = p_target_user_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF v_target.updated_at IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'USER_VERSION_CONFLICT' USING ERRCODE = '40001';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.roles r
     WHERE r.id = v_target.role_id AND r.role_name = p_role_name
  ) THEN
    RETURN pg_catalog.jsonb_build_object(
      'id', v_target.id,
      'role_name', p_role_name,
      'updated_at', v_target.updated_at,
      'unchanged', true
    );
  END IF;

  IF NOT private.user_scope_matches_role(p_target_user_id, p_role_name) THEN
    RAISE EXCEPTION 'USER_ROLE_SCOPE_INCOMPATIBLE' USING ERRCODE = '23514';
  END IF;

  SELECT r.id, r.display_name
    INTO v_role_id, v_role_display_name
    FROM public.roles r
   WHERE r.role_name = p_role_name;
  IF v_role_id IS NULL THEN
    RAISE EXCEPTION 'USER_ROLE_NOT_FOUND' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.set_config('ihss.audit_reason', pg_catalog.btrim(p_reason), true);
  UPDATE public.users
     SET role_id = v_role_id
   WHERE id = p_target_user_id
  RETURNING * INTO v_target;

  RETURN pg_catalog.jsonb_build_object(
    'id', v_target.id,
    'username', v_target.username,
    'full_name', v_target.full_name,
    'email', v_target.email,
    'phone', v_target.phone,
    'role', pg_catalog.jsonb_build_object(
      'id', v_role_id,
      'name', p_role_name,
      'display_name', v_role_display_name
    ),
    'facility_id', v_target.facility_id,
    'region_id', v_target.region_id,
    'is_active', v_target.is_active,
    'is_super_admin', v_target.is_super_admin,
    'updated_at', v_target.updated_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.update_user_scope(
  p_target_user_id uuid,
  p_role_name text,
  p_facility_id uuid,
  p_region_id uuid,
  p_jurisdictions jsonb,
  p_assignment_facility_ids jsonb,
  p_reason text,
  p_expected_updated_at timestamptz
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_id uuid := private.current_app_user_id();
  v_target public.users%ROWTYPE;
  v_role_name text;
  v_role_id uuid;
  v_role_display_name text;
  v_jurisdiction jsonb;
  v_scope_key text;
  v_level text;
  v_province_code text;
  v_region_id uuid;
  v_facility_id uuid;
  v_facility_count integer;
  v_jurisdiction_count integer;
  v_assignment_count integer;
  v_user_jurisdictions jsonb;
  v_assignments jsonb;
BEGIN
  IF auth.uid() IS NULL OR v_actor_id IS NULL
    OR NOT private.is_active_app_user()
    OR NOT private.is_platform_admin()
  THEN
    RAISE EXCEPTION 'USER_SCOPE_ASSIGN_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF p_target_user_id IS NULL OR p_expected_updated_at IS NULL THEN
    RAISE EXCEPTION 'USER_SCOPE_ASSIGN_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_reason IS NULL OR pg_catalog.char_length(pg_catalog.btrim(p_reason)) NOT BETWEEN 8 AND 500 THEN
    RAISE EXCEPTION 'USER_ADMIN_REASON_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_jurisdictions IS NULL OR pg_catalog.jsonb_typeof(p_jurisdictions) <> 'array'
    OR pg_catalog.jsonb_array_length(p_jurisdictions) > 500
    OR p_assignment_facility_ids IS NULL
    OR pg_catalog.jsonb_typeof(p_assignment_facility_ids) <> 'array'
    OR pg_catalog.jsonb_array_length(p_assignment_facility_ids) > 500
  THEN
    RAISE EXCEPTION 'USER_SCOPE_ARRAY_INVALID' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_target
    FROM public.users u
   WHERE u.id = p_target_user_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF p_target_user_id = v_actor_id THEN
    RAISE EXCEPTION 'USER_SCOPE_SELF_CHANGE_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF v_target.updated_at IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'USER_VERSION_CONFLICT' USING ERRCODE = '40001';
  END IF;

  SELECT r.role_name INTO v_role_name
    FROM public.roles r
   WHERE r.id = v_target.role_id;
  IF p_role_name IS NOT NULL AND p_role_name IS DISTINCT FROM v_role_name THEN
    IF NOT private.current_is_super_admin() OR p_target_user_id = v_actor_id THEN
      RAISE EXCEPTION 'USER_ROLE_ASSIGN_FORBIDDEN' USING ERRCODE = '42501';
    END IF;
    v_role_name := p_role_name;
  END IF;
  IF v_role_name NOT IN ('FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES') THEN
    RAISE EXCEPTION 'USER_ROLE_INVALID' USING ERRCODE = '22023';
  END IF;

  -- Validate exact scope shapes and reference rows before changing anything.
  v_facility_id := p_facility_id;
  IF v_facility_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.facilities f WHERE f.id = v_facility_id AND f.is_active
  ) THEN
    RAISE EXCEPTION 'USER_SCOPE_FACILITY_INVALID' USING ERRCODE = '23503';
  END IF;
  IF p_region_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.regions r WHERE r.id = p_region_id
  ) THEN
    RAISE EXCEPTION 'USER_SCOPE_REGION_INVALID' USING ERRCODE = '23503';
  END IF;

  SELECT pg_catalog.count(*)::integer INTO v_jurisdiction_count
    FROM pg_catalog.jsonb_array_elements(p_jurisdictions) AS j(value);
  SELECT pg_catalog.count(*)::integer INTO v_assignment_count
    FROM pg_catalog.jsonb_array_elements(p_assignment_facility_ids) AS a(value);

  IF v_role_name = 'FACILITY_ADMIN' THEN
    IF v_facility_id IS NULL OR p_region_id IS NOT NULL OR v_jurisdiction_count <> 0 OR v_assignment_count <> 0 THEN
      RAISE EXCEPTION 'USER_SCOPE_FACILITY_ADMIN_INVALID' USING ERRCODE = '22023';
    END IF;
  ELSIF v_role_name = 'FIELD_ENGINEER' THEN
    IF v_facility_id IS NOT NULL OR v_jurisdiction_count <> 0 THEN
      RAISE EXCEPTION 'USER_SCOPE_ENGINEER_INVALID' USING ERRCODE = '22023';
    END IF;
  ELSIF v_role_name = 'DINAS_KESEHATAN' THEN
    IF v_facility_id IS NOT NULL OR v_jurisdiction_count = 0 OR v_assignment_count <> 0 THEN
      RAISE EXCEPTION 'USER_SCOPE_DINAS_INVALID' USING ERRCODE = '22023';
    END IF;
  ELSE
    IF v_facility_id IS NOT NULL OR p_region_id IS NOT NULL OR v_jurisdiction_count <> 0 OR v_assignment_count <> 0 THEN
      RAISE EXCEPTION 'USER_SCOPE_NATIONAL_INVALID' USING ERRCODE = '22023';
    END IF;
  END IF;

  -- Jurisdiction objects must be exact, unique and grounded in the current
  -- regions reference table. The province dataset itself remains an approved
  -- data-governance dependency (OD-03).
  FOR v_jurisdiction IN SELECT value FROM pg_catalog.jsonb_array_elements(p_jurisdictions)
  LOOP
    IF pg_catalog.jsonb_typeof(v_jurisdiction) <> 'object' THEN
      RAISE EXCEPTION 'USER_SCOPE_JURISDICTION_INVALID' USING ERRCODE = '22023';
    END IF;
    SELECT k.key INTO v_scope_key
      FROM pg_catalog.jsonb_object_keys(v_jurisdiction) AS k(key)
     WHERE k.key <> ALL (ARRAY['level', 'province_code', 'region_id'])
     LIMIT 1;
    IF v_scope_key IS NOT NULL THEN
      RAISE EXCEPTION 'USER_SCOPE_JURISDICTION_FIELD_INVALID' USING ERRCODE = '22023';
    END IF;

    v_level := v_jurisdiction ->> 'level';
    v_province_code := pg_catalog.btrim(v_jurisdiction ->> 'province_code');
    IF v_province_code IS NULL OR v_province_code !~ '^\d{1,10}$' THEN
      RAISE EXCEPTION 'USER_SCOPE_PROVINCE_CODE_INVALID' USING ERRCODE = '22023';
    END IF;
    IF v_level = 'PROVINCE' THEN
      IF nullif(v_jurisdiction ->> 'region_id', '') IS NOT NULL
        OR NOT EXISTS (SELECT 1 FROM public.regions r WHERE r.province_code = v_province_code)
      THEN
        RAISE EXCEPTION 'USER_SCOPE_PROVINCE_INVALID' USING ERRCODE = '23503';
      END IF;
    ELSIF v_level = 'CITY' THEN
      IF coalesce(v_jurisdiction ->> 'region_id', '') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
        RAISE EXCEPTION 'USER_SCOPE_CITY_REGION_REQUIRED' USING ERRCODE = '22023';
      END IF;
      v_region_id := (v_jurisdiction ->> 'region_id')::uuid;
      IF NOT EXISTS (
        SELECT 1 FROM public.regions r
        WHERE r.id = v_region_id AND r.province_code = v_province_code
      ) THEN
        RAISE EXCEPTION 'USER_SCOPE_CITY_REGION_INVALID' USING ERRCODE = '23503';
      END IF;
    ELSE
      RAISE EXCEPTION 'USER_SCOPE_JURISDICTION_LEVEL_INVALID' USING ERRCODE = '22023';
    END IF;
  END LOOP;

  IF v_jurisdiction_count <> (
    SELECT pg_catalog.count(DISTINCT CASE
      WHEN j.value ->> 'level' = 'PROVINCE' THEN 'P:' || (j.value ->> 'province_code')
      ELSE 'C:' || (j.value ->> 'region_id')
    END)::integer
    FROM pg_catalog.jsonb_array_elements(p_jurisdictions) AS j(value)
  ) THEN
    RAISE EXCEPTION 'USER_SCOPE_JURISDICTION_DUPLICATE' USING ERRCODE = '22023';
  END IF;

  -- Facility assignment IDs must be valid, unique and active.
  IF EXISTS (
    SELECT 1 FROM pg_catalog.jsonb_array_elements(p_assignment_facility_ids) AS a(value)
    WHERE pg_catalog.jsonb_typeof(a.value) <> 'string'
       OR coalesce(a.value #>> '{}', '') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  ) THEN
    RAISE EXCEPTION 'USER_SCOPE_ASSIGNMENT_UUID_INVALID' USING ERRCODE = '22023';
  END IF;
  IF v_assignment_count <> (
    SELECT pg_catalog.count(DISTINCT lower(a.value #>> '{}'))::integer
    FROM pg_catalog.jsonb_array_elements(p_assignment_facility_ids) AS a(value)
  ) THEN
    RAISE EXCEPTION 'USER_SCOPE_ASSIGNMENT_DUPLICATE' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT 1
      FROM pg_catalog.jsonb_array_elements_text(p_assignment_facility_ids) AS a(value)
     WHERE NOT EXISTS (
       SELECT 1 FROM public.facilities f
        WHERE f.id = a.value::uuid AND f.is_active
     )
  ) THEN
    RAISE EXCEPTION 'USER_SCOPE_ASSIGNMENT_FACILITY_INVALID' USING ERRCODE = '23503';
  END IF;

  SELECT id, display_name INTO v_role_id, v_role_display_name
    FROM public.roles WHERE role_name = v_role_name;
  IF v_role_id IS NULL THEN
    RAISE EXCEPTION 'USER_SCOPE_ROLE_NOT_FOUND' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.set_config('ihss.audit_reason', pg_catalog.btrim(p_reason), true);
  UPDATE public.users
     SET role_id = v_role_id,
         facility_id = v_facility_id,
         region_id = p_region_id
   WHERE id = p_target_user_id
  RETURNING * INTO v_target;

  -- Retain historical assignments as inactive rows; reactivating an existing
  -- unique row is safe and avoids duplicate membership records.
  UPDATE public.user_jurisdictions AS existing
     SET is_active = false
   WHERE existing.user_id = p_target_user_id
     AND existing.is_active
     AND NOT EXISTS (
       SELECT 1
         FROM pg_catalog.jsonb_array_elements(p_jurisdictions) AS desired(value)
        WHERE desired.value ->> 'level' = existing.level::text
          AND (
            (existing.level::text = 'PROVINCE'
              AND desired.value ->> 'province_code' = existing.province_code)
            OR
            (existing.level::text = 'CITY'
              AND (desired.value ->> 'region_id')::uuid = existing.region_id)
          )
     );
  FOR v_jurisdiction IN SELECT value FROM pg_catalog.jsonb_array_elements(p_jurisdictions)
  LOOP
    v_level := v_jurisdiction ->> 'level';
    v_province_code := pg_catalog.btrim(v_jurisdiction ->> 'province_code');
    v_region_id := nullif(v_jurisdiction ->> 'region_id', '')::uuid;
    IF v_level = 'PROVINCE' THEN
      INSERT INTO public.user_jurisdictions (user_id, level, province_code, region_id, is_active)
      VALUES (p_target_user_id, 'PROVINCE', v_province_code, NULL, true)
      ON CONFLICT (user_id, province_code) WHERE level = 'PROVINCE'
      DO UPDATE SET is_active = true
      WHERE NOT public.user_jurisdictions.is_active;
    ELSE
      INSERT INTO public.user_jurisdictions (user_id, level, province_code, region_id, is_active)
      VALUES (p_target_user_id, 'CITY', v_province_code, v_region_id, true)
      ON CONFLICT (user_id, region_id) WHERE level = 'CITY'
      DO UPDATE SET province_code = EXCLUDED.province_code, is_active = true
      WHERE NOT public.user_jurisdictions.is_active
         OR public.user_jurisdictions.province_code IS DISTINCT FROM EXCLUDED.province_code;
    END IF;
  END LOOP;

  UPDATE public.engineer_facility_assignments AS existing
     SET is_active = false
   WHERE existing.user_id = p_target_user_id
     AND existing.is_active
     AND NOT EXISTS (
       SELECT 1
         FROM pg_catalog.jsonb_array_elements_text(p_assignment_facility_ids) AS desired(value)
        WHERE desired.value::uuid = existing.facility_id
     );
  FOR v_facility_id IN
    SELECT (a.value #>> '{}')::uuid
      FROM pg_catalog.jsonb_array_elements(p_assignment_facility_ids) AS a(value)
  LOOP
    INSERT INTO public.engineer_facility_assignments
      (user_id, facility_id, assigned_by, is_active, assigned_at)
    VALUES (p_target_user_id, v_facility_id, v_actor_id, true, pg_catalog.clock_timestamp())
    ON CONFLICT (user_id, facility_id)
    DO UPDATE SET is_active = true,
                  assigned_by = EXCLUDED.assigned_by,
                  assigned_at = EXCLUDED.assigned_at
    WHERE NOT public.engineer_facility_assignments.is_active;
  END LOOP;

  SELECT coalesce(
    pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'level', j.level,
      'province_code', j.province_code,
      'region_id', j.region_id
    ) ORDER BY j.level, j.province_code, j.region_id),
    '[]'::jsonb
  ) INTO v_user_jurisdictions
  FROM public.user_jurisdictions j
  WHERE j.user_id = p_target_user_id AND j.is_active;

  SELECT coalesce(
    pg_catalog.jsonb_agg(a.facility_id ORDER BY a.facility_id),
    '[]'::jsonb
  ) INTO v_assignments
  FROM public.engineer_facility_assignments a
  WHERE a.user_id = p_target_user_id AND a.is_active;

  RETURN pg_catalog.jsonb_build_object(
    'id', v_target.id,
    'username', v_target.username,
    'full_name', v_target.full_name,
    'email', v_target.email,
    'phone', v_target.phone,
    'role', pg_catalog.jsonb_build_object('id', v_role_id, 'name', v_role_name, 'display_name', v_role_display_name),
    'facility_id', v_target.facility_id,
    'region_id', v_target.region_id,
    'jurisdictions', v_user_jurisdictions,
    'assignment_facility_ids', v_assignments,
    'is_active', v_target.is_active,
    'is_super_admin', v_target.is_super_admin,
    'updated_at', v_target.updated_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.set_user_active_state(
  p_target_user_id uuid,
  p_is_active boolean,
  p_reason text,
  p_expected_updated_at timestamptz
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_id uuid := private.current_app_user_id();
  v_target public.users%ROWTYPE;
  v_role_name text;
BEGIN
  IF auth.uid() IS NULL OR v_actor_id IS NULL
    OR NOT private.is_active_app_user()
    OR NOT private.is_platform_admin()
  THEN
    RAISE EXCEPTION 'USER_LIFECYCLE_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF p_target_user_id IS NULL OR p_is_active IS NULL OR p_expected_updated_at IS NULL THEN
    RAISE EXCEPTION 'USER_LIFECYCLE_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_reason IS NULL OR pg_catalog.char_length(pg_catalog.btrim(p_reason)) NOT BETWEEN 8 AND 500 THEN
    RAISE EXCEPTION 'USER_ADMIN_REASON_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_target_user_id = v_actor_id AND NOT p_is_active THEN
    RAISE EXCEPTION 'USER_SELF_DEACTIVATE_FORBIDDEN' USING ERRCODE = '42501';
  END IF;

  SELECT u.*
    INTO v_target
    FROM public.users u
   WHERE u.id = p_target_user_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  SELECT r.role_name INTO v_role_name
    FROM public.roles r WHERE r.id = v_target.role_id;
  IF v_target.updated_at IS DISTINCT FROM p_expected_updated_at THEN
    RAISE EXCEPTION 'USER_VERSION_CONFLICT' USING ERRCODE = '40001';
  END IF;
  IF v_target.is_active = p_is_active THEN
    RETURN pg_catalog.jsonb_build_object(
      'id', v_target.id,
      'username', v_target.username,
      'full_name', v_target.full_name,
      'role_name', v_role_name,
      'is_active', v_target.is_active,
      'is_super_admin', v_target.is_super_admin,
      'updated_at', v_target.updated_at,
      'unchanged', true
    );
  END IF;

  PERFORM pg_catalog.set_config('ihss.audit_reason', pg_catalog.btrim(p_reason), true);
  UPDATE public.users SET is_active = p_is_active
   WHERE id = p_target_user_id
  RETURNING * INTO v_target;

  RETURN pg_catalog.jsonb_build_object(
    'id', v_target.id,
    'username', v_target.username,
    'full_name', v_target.full_name,
    'role_name', v_role_name,
    'is_active', v_target.is_active,
    'is_super_admin', v_target.is_super_admin,
    'updated_at', v_target.updated_at
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.assign_user_role(uuid, text, text, timestamptz) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_user_scope(uuid, text, uuid, uuid, jsonb, jsonb, text, timestamptz) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_user_active_state(uuid, boolean, text, timestamptz) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.assign_user_role(uuid, text, text, timestamptz) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_user_scope(uuid, text, uuid, uuid, jsonb, jsonb, text, timestamptz) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_user_active_state(uuid, boolean, text, timestamptz) TO authenticated;
