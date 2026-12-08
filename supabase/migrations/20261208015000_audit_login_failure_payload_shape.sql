-- Corrective: enforce full anonymous LOGIN_FAILURE payload shape (boolean-safe, no jsonb_object_length).

ALTER TABLE public.audit_log
  DROP CONSTRAINT IF EXISTS audit_log_record_required;

ALTER TABLE public.audit_log
  ADD CONSTRAINT audit_log_record_required CHECK (
    record_id IS NOT NULL
    OR (
      record_id IS NULL
      AND user_id IS NULL
      AND actor_type = 'SYSTEM'
      AND table_name = 'auth'
      AND action = 'LOGIN'
      AND before_data IS NULL
      AND request_id IS NOT NULL
      AND after_data IS NOT NULL
      AND jsonb_typeof(after_data) = 'object'
      AND CASE
        WHEN jsonb_typeof(after_data) = 'object'
          THEN (SELECT count(*) = 3 FROM jsonb_object_keys(after_data))
        ELSE false
      END
      AND COALESCE(after_data ? 'event', false)
      AND COALESCE(after_data ? 'reason', false)
      AND COALESCE(after_data ? 'identifier_fingerprint', false)
      AND COALESCE(after_data ->> 'event', '') = 'LOGIN_FAILURE'
      AND COALESCE(after_data ->> 'reason', '') IN ('unknown_identifier', 'inactive_account', 'invalid_credentials', 'identity_unresolved')
      AND COALESCE(after_data ->> 'identifier_fingerprint', '') ~ '^[a-f0-9]{64}$'
    )
  );
