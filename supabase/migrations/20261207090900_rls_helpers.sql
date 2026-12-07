-- IHSS baseline 010: RLS identity helpers (ADR 0005).
-- Identity comes only from the verified Supabase JWT via auth.uid().
-- No app.* session variable is read for authorization.

CREATE OR REPLACE FUNCTION public.current_app_user_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.id FROM public.users u WHERE u.auth_user_id = auth.uid() LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.current_role_name()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT r.role_name
  FROM public.users u
  JOIN public.roles r ON r.id = u.role_id
  WHERE u.auth_user_id = auth.uid()
  LIMIT 1;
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

CREATE OR REPLACE FUNCTION public.is_national_scope()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(public.current_role_name() IN ('PLATFORM_ADMIN', 'KEMENKES'), false);
$$;

CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(public.current_role_name() = 'PLATFORM_ADMIN', false);
$$;

-- A user profile must exist and be active for any application access.
CREATE OR REPLACE FUNCTION public.is_active_app_user()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users u
    WHERE u.auth_user_id = auth.uid() AND u.is_active
  );
$$;

CREATE OR REPLACE FUNCTION public.has_region_access(p_region_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    public.is_national_scope()
    OR EXISTS (
      SELECT 1
      FROM public.user_jurisdictions j
      WHERE j.user_id = public.current_app_user_id()
        AND j.is_active
        AND (
          (j.level = 'CITY' AND j.region_id = p_region_id)
          OR (
            j.level = 'PROVINCE'
            AND j.province_code = (SELECT r.province_code FROM public.regions r WHERE r.id = p_region_id)
          )
        )
    );
$$;

CREATE OR REPLACE FUNCTION public.can_access_facility(p_facility_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    public.is_active_app_user()
    AND (
      public.is_national_scope()
      OR EXISTS (
        SELECT 1 FROM public.facilities f
        WHERE f.id = p_facility_id
          AND (
            (public.current_role_name() = 'FACILITY_ADMIN' AND f.id = public.current_facility_id())
            OR (
              public.current_role_name() = 'FIELD_ENGINEER'
              AND EXISTS (
                SELECT 1 FROM public.engineer_facility_assignments efa
                WHERE efa.user_id = public.current_app_user_id()
                  AND efa.facility_id = f.id
                  AND efa.is_active
              )
            )
            OR (
              public.current_role_name() = 'DINAS_KESEHATAN'
              AND public.has_region_access(f.region_id)
            )
          )
      )
    );
$$;

CREATE OR REPLACE FUNCTION public.can_access_equipment(p_equipment_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.equipment e
    WHERE e.id = p_equipment_id
      AND (
        public.is_national_scope()
        OR (e.facility_id IS NOT NULL AND public.can_access_facility(e.facility_id))
      )
  );
$$;

CREATE OR REPLACE FUNCTION public.can_access_ticket(p_ticket_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.fault_tickets t
    WHERE t.id = p_ticket_id
      AND (public.is_national_scope() OR public.can_access_facility(t.facility_id))
  );
$$;

CREATE OR REPLACE FUNCTION public.can_access_attachment(p_entity_type text, p_entity_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE p_entity_type
    WHEN 'EQUIPMENT' THEN public.can_access_equipment(p_entity_id)
    WHEN 'TICKET' THEN public.can_access_ticket(p_entity_id)
    WHEN 'PM' THEN EXISTS (
      SELECT 1 FROM public.maintenance_schedules m
      WHERE m.id = p_entity_id AND public.can_access_facility(m.facility_id)
    )
    WHEN 'HANDOVER' THEN EXISTS (
      SELECT 1 FROM public.handovers h
      WHERE h.id = p_entity_id AND public.can_access_facility(h.facility_id)
    )
    WHEN 'DISTRIBUTION' THEN EXISTS (
      SELECT 1 FROM public.distributions d
      WHERE d.id = p_entity_id AND public.can_access_facility(d.facility_id)
    )
    WHEN 'TRAINING' THEN EXISTS (
      SELECT 1 FROM public.trainings t
      WHERE t.id = p_entity_id AND public.can_access_facility(t.facility_id)
    )
    WHEN 'UJI_FUNGSI' THEN EXISTS (
      SELECT 1 FROM public.functional_tests f
      WHERE f.id = p_entity_id AND public.can_access_facility(f.facility_id)
    )
    ELSE false
  END;
$$;

REVOKE ALL ON FUNCTION public.current_app_user_id() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.current_role_name() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.current_facility_id() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.current_region_id() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_national_scope() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_platform_admin() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_active_app_user() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.has_region_access(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.can_access_facility(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.can_access_equipment(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.can_access_ticket(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.can_access_attachment(text, uuid) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.current_app_user_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.current_role_name() TO authenticated;
GRANT EXECUTE ON FUNCTION public.current_facility_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.current_region_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_national_scope() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_platform_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_active_app_user() TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_region_access(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_facility(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_equipment(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_ticket(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_attachment(text, uuid) TO authenticated;
