-- Reconcile audit read access with ADR 0009 (super-admin full audit only).
-- Conservative scoped model:
-- - super-admin: full audit log
-- - PLATFORM_ADMIN (non-super-admin) and KEMENKES: own auth events + shared reference-data audit rows only
-- - others: no direct audit_log read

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
      OR table_name IN ('regions', 'facilities', 'equipment_categories', 'roles')
    )
  )
);
