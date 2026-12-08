-- Allow anonymous login-failure audit rows (no fabricated user/record subject).
-- Narrow exception only: SYSTEM LOGIN on auth with LOGIN_FAILURE payload.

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
      AND after_data ->> 'event' = 'LOGIN_FAILURE'
    )
  );
