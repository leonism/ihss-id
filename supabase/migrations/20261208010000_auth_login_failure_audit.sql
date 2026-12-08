-- Allow anonymous login-failure audit rows without fabricating a user or record subject.
-- The only permitted NULL record_id row is a complete, constrained SYSTEM LOGIN_FAILURE event.

ALTER TABLE public.audit_log
  ALTER COLUMN record_id DROP NOT NULL;

ALTER TABLE public.audit_log
  DROP CONSTRAINT IF EXISTS audit_log_record_required;

ALTER TABLE public.audit_log
  ADD CONSTRAINT audit_log_record_required CHECK (
    record_id IS NOT NULL
    OR (
      table_name = 'auth'
      AND action = 'LOGIN'
      AND actor_type = 'SYSTEM'
      AND user_id IS NULL
      AND before_data IS NULL
      AND request_id IS NOT NULL
      AND after_data IS NOT NULL
      AND CASE
        WHEN jsonb_typeof(after_data) = 'object'
          THEN jsonb_object_length(after_data) = 3
        ELSE false
      END
      AND COALESCE(after_data ->> 'event' = 'LOGIN_FAILURE', false)
      AND COALESCE(
        after_data ->> 'reason' IN (
          'unknown_identifier',
          'inactive_account',
          'invalid_credentials',
          'identity_unresolved'
        ),
        false
      )
      AND COALESCE(
        after_data ->> 'identifier_fingerprint' ~ '^[a-f0-9]{64}$',
        false
      )
    )
  );
