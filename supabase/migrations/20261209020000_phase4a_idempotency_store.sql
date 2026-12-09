-- Phase 4A-01: durable request idempotency reservation and replay store.
-- Private table, service-role-only RPCs, bounded claim leases and explicit
-- reconciliation state. This does not claim exactly-once semantics across
-- arbitrary external Auth/API side effects.

CREATE TABLE private.api_idempotency_records (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  actor_user_id uuid NOT NULL,
  operation_key text NOT NULL
    CHECK (operation_key ~ '^[a-z][a-z0-9]*(?:[._:-][a-z0-9]+)*$' AND length(operation_key) <= 128),
  idempotency_key text NOT NULL
    CHECK (idempotency_key ~ '^[A-Za-z0-9._~-]{8,128}$'),
  request_hash text NOT NULL
    CHECK (request_hash ~ '^[a-f0-9]{64}$'),
  state text NOT NULL DEFAULT 'IN_PROGRESS'
    CHECK (state IN ('IN_PROGRESS', 'COMPLETED', 'RETRYABLE', 'RECONCILIATION_REQUIRED')),
  claim_token uuid,
  lease_expires_at timestamptz,
  response_status integer,
  response_body jsonb,
  failure_code text
    CHECK (failure_code IS NULL OR failure_code ~ '^[A-Z0-9_]{1,64}$'),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp(),
  completed_at timestamptz,
  expires_at timestamptz NOT NULL,
  CONSTRAINT api_idempotency_actor_operation_key_unique
    UNIQUE (actor_user_id, operation_key, idempotency_key),
  CONSTRAINT api_idempotency_claim_state_consistent
    CHECK (
      (state = 'IN_PROGRESS' AND claim_token IS NOT NULL AND lease_expires_at IS NOT NULL)
      OR (state <> 'IN_PROGRESS' AND claim_token IS NULL AND lease_expires_at IS NULL)
    ),
  CONSTRAINT api_idempotency_response_state_consistent
    CHECK (
      (state = 'COMPLETED' AND response_status IS NOT NULL AND response_body IS NOT NULL AND completed_at IS NOT NULL)
      OR (state <> 'COMPLETED' AND response_status IS NULL AND response_body IS NULL AND completed_at IS NULL)
    ),
  CONSTRAINT api_idempotency_response_status_valid
    CHECK (response_status IS NULL OR response_status BETWEEN 200 AND 299)
);

COMMENT ON TABLE private.api_idempotency_records IS
  'Private durable idempotency records. Browser/client roles have no table access; use service-only RPC functions.';

COMMENT ON COLUMN private.api_idempotency_records.actor_user_id IS
  'Application users.id established by requireIdentity on the trusted server, never accepted from the HTTP body.';

COMMENT ON COLUMN private.api_idempotency_records.operation_key IS
  'Stable versioned operation identifier such as users.create.v1, not a raw URL.';

COMMENT ON COLUMN private.api_idempotency_records.request_hash IS
  'SHA-256 of canonical JSON containing every input that affects the operation result.';

COMMENT ON COLUMN private.api_idempotency_records.state IS
  'IN_PROGRESS has a lease; COMPLETED replays its saved 2xx response; RETRYABLE is safe to reclaim only after a known no-side-effect failure; RECONCILIATION_REQUIRED must never auto-retry.';

CREATE INDEX api_idempotency_expiry_idx
  ON private.api_idempotency_records (expires_at)
  WHERE state IN ('COMPLETED', 'RETRYABLE');

ALTER TABLE private.api_idempotency_records ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE private.api_idempotency_records FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE private.api_idempotency_records TO service_role;

CREATE OR REPLACE FUNCTION public.claim_api_idempotency_key(
  p_actor_user_id uuid,
  p_operation_key text,
  p_idempotency_key text,
  p_request_hash text,
  p_lease_seconds integer DEFAULT 300
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_now timestamptz;
  v_claim_token uuid := pg_catalog.gen_random_uuid();
  v_row private.api_idempotency_records%ROWTYPE;
BEGIN
  IF p_actor_user_id IS NULL THEN
    RAISE EXCEPTION 'IDEMPOTENCY_ACTOR_REQUIRED' USING ERRCODE = '22023';
  END IF;
  IF p_operation_key IS NULL
    OR length(p_operation_key) > 128
    OR p_operation_key !~ '^[a-z][a-z0-9]*(?:[._:-][a-z0-9]+)*$'
  THEN
    RAISE EXCEPTION 'IDEMPOTENCY_OPERATION_KEY_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_idempotency_key IS NULL
    OR p_idempotency_key !~ '^[A-Za-z0-9._~-]{8,128}$'
  THEN
    RAISE EXCEPTION 'IDEMPOTENCY_KEY_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_request_hash IS NULL OR p_request_hash !~ '^[a-f0-9]{64}$' THEN
    RAISE EXCEPTION 'IDEMPOTENCY_REQUEST_HASH_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_lease_seconds IS NULL OR p_lease_seconds NOT BETWEEN 30 AND 900 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_LEASE_INVALID' USING ERRCODE = '22023';
  END IF;

  v_now := pg_catalog.clock_timestamp();

  INSERT INTO private.api_idempotency_records (
    actor_user_id,
    operation_key,
    idempotency_key,
    request_hash,
    state,
    claim_token,
    lease_expires_at,
    expires_at
  )
  VALUES (
    p_actor_user_id,
    p_operation_key,
    p_idempotency_key,
    p_request_hash,
    'IN_PROGRESS',
    v_claim_token,
    v_now + (p_lease_seconds * interval '1 second'),
    v_now + interval '24 hours'
  )
  ON CONFLICT (actor_user_id, operation_key, idempotency_key) DO NOTHING
  RETURNING * INTO v_row;

  IF FOUND THEN
    RETURN pg_catalog.jsonb_build_object(
      'status', 'CLAIMED',
      'record_id', v_row.id,
      'claim_token', v_row.claim_token,
      'lease_expires_at', v_row.lease_expires_at,
      'expires_at', v_row.expires_at
    );
  END IF;

  SELECT *
    INTO v_row
    FROM private.api_idempotency_records r
   WHERE r.actor_user_id = p_actor_user_id
     AND r.operation_key = p_operation_key
     AND r.idempotency_key = p_idempotency_key
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'IDEMPOTENCY_RECORD_LOOKUP_FAILED' USING ERRCODE = '40001';
  END IF;

  -- Retention has elapsed for a known terminal record. The key may now be
  -- reused as a new operation. An expired IN_PROGRESS lease is never reused.
  v_now := pg_catalog.clock_timestamp();
  IF v_row.expires_at <= v_now AND v_row.state IN ('COMPLETED', 'RETRYABLE') THEN
    UPDATE private.api_idempotency_records
       SET request_hash = p_request_hash,
           state = 'IN_PROGRESS',
           claim_token = v_claim_token,
           lease_expires_at = v_now + (p_lease_seconds * interval '1 second'),
           response_status = NULL,
           response_body = NULL,
           failure_code = NULL,
           completed_at = NULL,
           created_at = v_now,
           updated_at = v_now,
           expires_at = v_now + interval '24 hours'
     WHERE id = v_row.id
     RETURNING * INTO v_row;

    RETURN pg_catalog.jsonb_build_object(
      'status', 'CLAIMED',
      'record_id', v_row.id,
      'claim_token', v_row.claim_token,
      'lease_expires_at', v_row.lease_expires_at,
      'expires_at', v_row.expires_at
    );
  END IF;

  IF v_row.request_hash <> p_request_hash THEN
    RETURN pg_catalog.jsonb_build_object(
      'status', 'CONFLICT',
      'record_id', v_row.id
    );
  END IF;

  IF v_row.state = 'COMPLETED' THEN
    RETURN pg_catalog.jsonb_build_object(
      'status', 'REPLAY',
      'record_id', v_row.id,
      'response_status', v_row.response_status,
      'response_body', v_row.response_body,
      'completed_at', v_row.completed_at
    );
  END IF;

  IF v_row.state = 'IN_PROGRESS' THEN
    IF v_row.lease_expires_at > v_now THEN
      RETURN pg_catalog.jsonb_build_object(
        'status', 'IN_PROGRESS',
        'record_id', v_row.id,
        'retry_after_seconds',
          GREATEST(
            1,
            pg_catalog.ceil(EXTRACT(EPOCH FROM (v_row.lease_expires_at - v_now)))::integer
          )
      );
    END IF;

    UPDATE private.api_idempotency_records
       SET state = 'RECONCILIATION_REQUIRED',
           claim_token = NULL,
           lease_expires_at = NULL,
           failure_code = 'LEASE_EXPIRED_REQUIRES_RECONCILIATION',
           updated_at = v_now
     WHERE id = v_row.id
     RETURNING * INTO v_row;

    RETURN pg_catalog.jsonb_build_object(
      'status', 'RECONCILIATION_REQUIRED',
      'record_id', v_row.id,
      'failure_code', v_row.failure_code
    );
  END IF;

  IF v_row.state = 'RETRYABLE' THEN
    UPDATE private.api_idempotency_records
       SET state = 'IN_PROGRESS',
           claim_token = v_claim_token,
           lease_expires_at = v_now + (p_lease_seconds * interval '1 second'),
           failure_code = NULL,
           updated_at = v_now
     WHERE id = v_row.id
     RETURNING * INTO v_row;

    RETURN pg_catalog.jsonb_build_object(
      'status', 'CLAIMED',
      'record_id', v_row.id,
      'claim_token', v_row.claim_token,
      'lease_expires_at', v_row.lease_expires_at,
      'expires_at', v_row.expires_at
    );
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'status', 'RECONCILIATION_REQUIRED',
    'record_id', v_row.id,
    'failure_code', v_row.failure_code
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_api_idempotency_key(
  p_record_id uuid,
  p_claim_token uuid,
  p_response_status integer,
  p_response_body jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_body jsonb := COALESCE(p_response_body, 'null'::jsonb);
  v_row_count integer;
BEGIN
  IF p_record_id IS NULL OR p_claim_token IS NULL THEN
    RAISE EXCEPTION 'IDEMPOTENCY_CLAIM_REQUIRED' USING ERRCODE = '22023';
  END IF;
  IF p_response_status IS NULL OR p_response_status NOT BETWEEN 200 AND 299 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_RESPONSE_STATUS_INVALID' USING ERRCODE = '22023';
  END IF;
  IF pg_catalog.octet_length(v_body::text) > 65536 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_RESPONSE_TOO_LARGE' USING ERRCODE = '22023';
  END IF;

  UPDATE private.api_idempotency_records
     SET state = 'COMPLETED',
         claim_token = NULL,
         lease_expires_at = NULL,
         response_status = p_response_status,
         response_body = v_body,
         failure_code = NULL,
         completed_at = v_now,
         updated_at = v_now,
         expires_at = v_now + interval '24 hours'
   WHERE id = p_record_id
     AND state = 'IN_PROGRESS'
     AND claim_token = p_claim_token;

  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count <> 1 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_CLAIM_NOT_OWNED' USING ERRCODE = '42501';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'status', 'COMPLETED',
    'record_id', p_record_id,
    'response_status', p_response_status,
    'completed_at', v_now,
    'expires_at', v_now + interval '24 hours'
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.release_api_idempotency_key(
  p_record_id uuid,
  p_claim_token uuid,
  p_safe_to_retry boolean,
  p_failure_code text DEFAULT 'UNKNOWN_FAILURE'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_state text;
BEGIN
  IF p_record_id IS NULL OR p_claim_token IS NULL OR p_safe_to_retry IS NULL THEN
    RAISE EXCEPTION 'IDEMPOTENCY_CLAIM_REQUIRED' USING ERRCODE = '22023';
  END IF;
  IF p_failure_code IS NULL
    OR length(p_failure_code) > 64
    OR p_failure_code !~ '^[A-Z0-9_]{1,64}$'
  THEN
    RAISE EXCEPTION 'IDEMPOTENCY_FAILURE_CODE_INVALID' USING ERRCODE = '22023';
  END IF;

  UPDATE private.api_idempotency_records
     SET state = CASE WHEN p_safe_to_retry THEN 'RETRYABLE' ELSE 'RECONCILIATION_REQUIRED' END,
         claim_token = NULL,
         lease_expires_at = NULL,
         failure_code = p_failure_code,
         updated_at = pg_catalog.clock_timestamp()
   WHERE id = p_record_id
     AND state = 'IN_PROGRESS'
     AND claim_token = p_claim_token
  RETURNING state INTO v_state;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'IDEMPOTENCY_CLAIM_NOT_OWNED' USING ERRCODE = '42501';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'status', v_state,
    'record_id', p_record_id,
    'failure_code', p_failure_code
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.purge_expired_api_idempotency_keys(
  p_batch_size integer DEFAULT 100
)
RETURNS integer
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_deleted integer;
BEGIN
  IF p_batch_size IS NULL OR p_batch_size NOT BETWEEN 1 AND 1000 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_BATCH_SIZE_INVALID' USING ERRCODE = '22023';
  END IF;

  WITH expired AS (
    SELECT r.id
      FROM private.api_idempotency_records r
     WHERE r.state IN ('COMPLETED', 'RETRYABLE')
       AND r.expires_at <= pg_catalog.clock_timestamp()
     ORDER BY r.expires_at
     FOR UPDATE SKIP LOCKED
     LIMIT p_batch_size
  )
  DELETE FROM private.api_idempotency_records r
   USING expired e
   WHERE r.id = e.id;

  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  RETURN v_deleted;
END;
$function$;

REVOKE ALL ON FUNCTION public.claim_api_idempotency_key(uuid, text, text, text, integer)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_api_idempotency_key(uuid, uuid, integer, jsonb)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.release_api_idempotency_key(uuid, uuid, boolean, text)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.purge_expired_api_idempotency_keys(integer)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.claim_api_idempotency_key(uuid, text, text, text, integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_api_idempotency_key(uuid, uuid, integer, jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.release_api_idempotency_key(uuid, uuid, boolean, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.purge_expired_api_idempotency_keys(integer) TO service_role;

COMMENT ON FUNCTION public.claim_api_idempotency_key(uuid, text, text, text, integer) IS
  'Service-only atomic claim/replay endpoint. Expired IN_PROGRESS leases transition to RECONCILIATION_REQUIRED and are never re-executed automatically.';

COMMENT ON FUNCTION public.release_api_idempotency_key(uuid, uuid, boolean, text) IS
  'Service-only release. RETRYABLE is permitted only when the caller knows no side effect occurred; otherwise RECONCILIATION_REQUIRED.';

COMMENT ON FUNCTION public.purge_expired_api_idempotency_keys(integer) IS
  'Service-only bounded cleanup of expired COMPLETED and RETRYABLE records. IN_PROGRESS and RECONCILIATION_REQUIRED records are retained.';
