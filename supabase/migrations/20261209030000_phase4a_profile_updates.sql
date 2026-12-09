-- Phase 4A-03: self/admin profile edits with least-privilege columns.
-- Ordinary authenticated callers can edit only full_name and phone. Role,
-- scope, email, status, Auth linkage and lifecycle fields remain privileged
-- workflows and must use their dedicated future server-side services/RPCs.

DROP POLICY IF EXISTS users_update ON public.users;
CREATE POLICY users_update ON public.users
  FOR UPDATE TO authenticated
  USING (
    id = private.current_app_user_id()
    OR private.is_platform_admin()
  )
  WITH CHECK (
    id = private.current_app_user_id()
    OR private.is_platform_admin()
  );

-- Supabase's broad default table grants must not let a profile endpoint become
-- a privilege-escalation endpoint. Revoke table-level UPDATE and grant only
-- the two profile columns supported in this slice.
REVOKE UPDATE ON TABLE public.users FROM PUBLIC, anon, authenticated;
GRANT UPDATE (full_name, phone) ON TABLE public.users TO authenticated;

COMMENT ON POLICY users_update ON public.users IS
  'Self or Platform Admin may update the row, but authenticated column grants permit only full_name and phone. Role, scope, email and lifecycle changes require dedicated guarded services.';
