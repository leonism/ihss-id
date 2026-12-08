-- Tighten scoped audit read: own rows only for auth events, not arbitrary personal rows.
-- super-admin: full cross-tenant audit log
-- PLATFORM_ADMIN (non-super-admin) and KEMENKES: own auth events + approved shared reference-data rows
-- others: no direct audit_log read

DROP POLICY IF EXISTS audit_log_read ON public.audit_log;

CREATE POLICY audit_log_read ON public.audit_log
FOR SELECT TO authenticated
USING (
  private.current_is_super_admin()
  OR (
    private.is_active_app_user()
    AND private.current_role_name() IN ('PLATFORM_ADMIN', 'KEMENKES')
    AND (
      (table_name = 'auth' AND user_id = private.current_app_user_id())
      OR table_name IN ('regions', 'equipment_categories', 'roles')
    )
  )
);
