-- Reconcile audit read access with ADR 0009.
-- - super-admin: complete cross-tenant audit log
-- - KEMENKES: read-only access to its own auth events and shared reference-data events
-- - ordinary PLATFORM_ADMIN and all other roles: no direct audit_log read
-- Export remains a super-admin-only application permission.

DROP POLICY IF EXISTS audit_log_read ON public.audit_log;

CREATE POLICY audit_log_read ON public.audit_log
FOR SELECT TO authenticated
USING (
  private.current_is_super_admin()
  OR (
    private.is_active_app_user()
    AND private.current_role_name() = 'KEMENKES'
    AND (
      (table_name = 'auth' AND user_id = private.current_app_user_id())
      OR table_name IN ('regions', 'facilities', 'equipment_categories', 'roles')
    )
  )
);
