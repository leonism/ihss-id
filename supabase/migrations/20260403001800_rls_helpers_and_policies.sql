-- Logical V018: RLS helpers and baseline policies (ADR 0005)
-- Identity source: Supabase Auth JWT / auth.uid() mapped to public.users.

CREATE OR REPLACE FUNCTION public.current_app_user()
RETURNS public.users
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.* FROM public.users u WHERE u.auth_user_id = auth.uid() LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.current_role_name()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT r.role_name FROM public.users u JOIN public.roles r ON r.id = u.role_id WHERE u.auth_user_id = auth.uid() LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.current_facility_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.facility_id FROM public.users u WHERE u.auth_user_id = auth.uid() LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.current_region_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.region_id FROM public.users u WHERE u.auth_user_id = auth.uid() LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.is_admin_like()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.current_role_name() IN ('PLATFORM_ADMIN','KEMENKES');
$$;

-- Enable RLS (tables not already enabled)
ALTER TABLE facilities ENABLE ROW LEVEL SECURITY;
ALTER TABLE equipment ENABLE ROW LEVEL SECURITY;
ALTER TABLE distributions ENABLE ROW LEVEL SECURITY;
ALTER TABLE distribution_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE functional_tests ENABLE ROW LEVEL SECURITY;
ALTER TABLE trainings ENABLE ROW LEVEL SECURITY;
ALTER TABLE handovers ENABLE ROW LEVEL SECURITY;
ALTER TABLE fault_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE ticket_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE downtime_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE maintenance_schedules ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_log ENABLE ROW LEVEL SECURITY;

-- Audit immutability
REVOKE UPDATE, DELETE ON audit_log FROM anon, authenticated;

-- Notifications: own only
CREATE POLICY notifications_own ON notifications
FOR ALL TO authenticated
USING (user_id = (SELECT id FROM public.users WHERE auth_user_id = auth.uid()))
WITH CHECK (user_id = (SELECT id FROM public.users WHERE auth_user_id = auth.uid()));

-- Audit log: Platform Admin/Kemenkes read only
CREATE POLICY audit_log_read ON audit_log
FOR SELECT TO authenticated
USING (public.current_role_name() IN ('PLATFORM_ADMIN','KEMENKES'));

-- Equipment baseline scope
CREATE POLICY equipment_select ON equipment
FOR SELECT TO authenticated
USING (
  public.current_role_name() IN ('PLATFORM_ADMIN','KEMENKES')
  OR (public.current_role_name() = 'FACILITY_ADMIN' AND facility_id = public.current_facility_id())
  OR (public.current_role_name() = 'DINAS_KESEHATAN' AND facility_id IN (
      SELECT f.id FROM facilities f WHERE f.region_id = public.current_region_id()))
  OR (public.current_role_name() = 'FIELD_ENGINEER' AND facility_id IN (
      SELECT efa.facility_id FROM engineer_facility_assignments efa
      JOIN users u ON u.id = efa.user_id
      WHERE u.auth_user_id = auth.uid() AND efa.is_active = true))
);

-- Fault tickets baseline scope
CREATE POLICY fault_tickets_select ON fault_tickets
FOR SELECT TO authenticated
USING (
  public.current_role_name() IN ('PLATFORM_ADMIN','KEMENKES')
  OR (public.current_role_name() = 'FACILITY_ADMIN' AND facility_id = public.current_facility_id())
  OR (public.current_role_name() = 'DINAS_KESEHATAN' AND facility_id IN (
      SELECT f.id FROM facilities f WHERE f.region_id = public.current_region_id()))
);

-- Maintenance schedules baseline scope
CREATE POLICY pm_select ON maintenance_schedules
FOR SELECT TO authenticated
USING (
  public.current_role_name() IN ('PLATFORM_ADMIN','KEMENKES')
  OR (public.current_role_name() = 'FACILITY_ADMIN' AND facility_id = public.current_facility_id())
  OR (public.current_role_name() = 'DINAS_KESEHATAN' AND facility_id IN (
      SELECT f.id FROM facilities f WHERE f.region_id = public.current_region_id()))
  OR (public.current_role_name() = 'FIELD_ENGINEER' AND facility_id IN (
      SELECT efa.facility_id FROM engineer_facility_assignments efa
      JOIN users u ON u.id = efa.user_id
      WHERE u.auth_user_id = auth.uid() AND efa.is_active = true))
);

-- NOTE: This is a baseline draft. Extend write policies per PRD RBAC and validate all policies before production.
