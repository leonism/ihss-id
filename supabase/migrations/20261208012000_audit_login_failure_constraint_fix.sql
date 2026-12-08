-- Corrective: make anonymous LOGIN_FAILURE audit exception boolean-safe.
-- PostgreSQL CHECK accepts NULL; previous condition could pass when after_data is NULL/missing/null event.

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
      AND after_data IS NOT NULL
      AND jsonb_typeof(after_data) = 'object'
      AND COALESCE(after_data ->> 'event', '') = 'LOGIN_FAILURE'
    )
  );
