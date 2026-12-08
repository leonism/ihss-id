-- IHSS baseline 014: append-only guarantees for audit/history and metadata fixes.

-- audit_log and equipment_status_history are append-only. Privilege revocation
-- alone is not enough when a future grant forgets the table, so deny mutation
-- at the trigger level too.
CREATE OR REPLACE FUNCTION public.deny_row_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  RAISE EXCEPTION 'APPEND_ONLY_TABLE: % rows cannot be updated or deleted', TG_TABLE_NAME
    USING ERRCODE = '42501';
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_append_only ON audit_log;
CREATE TRIGGER trg_audit_append_only
  BEFORE UPDATE OR DELETE ON audit_log
  FOR EACH ROW EXECUTE FUNCTION public.deny_row_mutation();

DROP TRIGGER IF EXISTS trg_status_history_append_only ON equipment_status_history;
CREATE TRIGGER trg_status_history_append_only
  BEFORE UPDATE OR DELETE ON equipment_status_history
  FOR EACH ROW EXECUTE FUNCTION public.deny_row_mutation();

-- Versioning needs the previous row to be marked non-current; allow only the
-- uploader (or platform admin) to update their own metadata row.
CREATE POLICY file_attachments_update ON file_attachments FOR UPDATE TO authenticated
  USING (
    private.is_platform_admin()
    OR (uploaded_by = private.current_app_user_id()
        AND private.can_access_attachment(entity_type, entity_id))
  )
  WITH CHECK (
    private.is_platform_admin()
    OR (uploaded_by = private.current_app_user_id()
        AND private.can_access_attachment(entity_type, entity_id))
  );

-- A user profile must always resolve to one of the five known roles.
CREATE OR REPLACE FUNCTION public.guard_user_role()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM roles r
    WHERE r.id = NEW.role_id
      AND r.role_name IN (
        'FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN',
        'DINAS_KESEHATAN', 'KEMENKES'
      )
  ) THEN
    RAISE EXCEPTION 'UNKNOWN_USER_ROLE'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_user_role_guard ON users;
CREATE TRIGGER trg_user_role_guard
  BEFORE INSERT OR UPDATE OF role_id ON users
  FOR EACH ROW EXECUTE FUNCTION public.guard_user_role();

REVOKE ALL ON FUNCTION public.deny_row_mutation() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_user_role() FROM PUBLIC, anon, authenticated;
