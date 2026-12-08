-- Corrective: remove tenant facility records from shared-reference audit visibility.
-- Shared reference scope limited to global reference tables.

DROP POLICY IF EXISTS audit_log_read ON public.audit_log;

CREATE POLICY audit_log_read ON public.audit_log
FOR SELECT TO authenticated
USING (
  private.current_is_super_admin()
  OR (
    private.is_active_app_user()
    AND private.current_role_name() IN ('PLATFORM_ADMIN', 'KEMENKES')
    AND (
      user_id = private.current_app_user_id()
      OR table_name IN ('regions', 'equipment_categories', 'roles')
    )
  )
);
