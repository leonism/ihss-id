-- IHSS baseline 011: complete RLS matrix and table privileges.

-- Ticket visibility is narrower than facility visibility: Field Engineers do
-- not get the Laporan Kendala module (PRD H).
CREATE OR REPLACE FUNCTION private.can_view_ticket(p_ticket_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.fault_tickets t
    WHERE t.id = p_ticket_id
      AND (
        private.is_national_scope()
        OR (private.current_role_name() = 'FACILITY_ADMIN' AND t.facility_id = private.current_facility_id())
        OR (private.current_role_name() = 'DINAS_KESEHATAN' AND private.has_region_access(
          (SELECT f.region_id FROM public.facilities f WHERE f.id = t.facility_id)
        ))
      )
  );
$$;
REVOKE ALL ON FUNCTION private.can_view_ticket(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.can_view_ticket(uuid) TO authenticated;

ALTER TABLE regions ENABLE ROW LEVEL SECURITY;
ALTER TABLE facilities ENABLE ROW LEVEL SECURITY;
ALTER TABLE roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_jurisdictions ENABLE ROW LEVEL SECURITY;
ALTER TABLE engineer_facility_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE equipment_categories ENABLE ROW LEVEL SECURITY;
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
ALTER TABLE file_attachments ENABLE ROW LEVEL SECURITY;
ALTER TABLE equipment_status_history ENABLE ROW LEVEL SECURITY;

-- Privileges: authenticated gets DML by default, then sensitive tables are
-- narrowed. Anonymous gets nothing; the Nuxt server mediates login.
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon;

REVOKE INSERT, UPDATE, DELETE ON audit_log FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON equipment_status_history FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON downtime_records FROM authenticated;
REVOKE INSERT, DELETE ON notifications FROM authenticated;
REVOKE DELETE ON regions, facilities, roles, users, user_jurisdictions,
  engineer_facility_assignments, equipment_categories, equipment, distributions,
  distribution_items, functional_tests, trainings, handovers, fault_tickets,
  ticket_messages, maintenance_schedules, file_attachments FROM authenticated;

-- Reference data -----------------------------------------------------------
CREATE POLICY regions_read ON regions FOR SELECT TO authenticated
  USING (private.is_active_app_user());
CREATE POLICY regions_write ON regions FOR ALL TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());

CREATE POLICY facilities_read ON facilities FOR SELECT TO authenticated
  USING (private.can_access_facility(id));
CREATE POLICY facilities_write ON facilities FOR ALL TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());

CREATE POLICY roles_read ON roles FOR SELECT TO authenticated
  USING (private.is_active_app_user());
CREATE POLICY roles_write ON roles FOR ALL TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());

CREATE POLICY equipment_categories_read ON equipment_categories FOR SELECT TO authenticated
  USING (private.is_active_app_user());
CREATE POLICY equipment_categories_write ON equipment_categories FOR ALL TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());

-- Identity and jurisdiction -------------------------------------------------
-- Least privilege: a user reads their own profile. Only Platform Admin reads
-- other profiles. Facility peers do not see each other's email or phone.
CREATE POLICY users_read ON users FOR SELECT TO authenticated
  USING (
    id = private.current_app_user_id()
    OR private.is_platform_admin()
  );
CREATE POLICY users_update ON users FOR UPDATE TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());
CREATE POLICY users_insert ON users FOR INSERT TO authenticated
  WITH CHECK (private.is_platform_admin());

CREATE POLICY user_jurisdictions_read ON user_jurisdictions FOR SELECT TO authenticated
  USING (user_id = private.current_app_user_id() OR private.is_platform_admin());
CREATE POLICY user_jurisdictions_write ON user_jurisdictions FOR ALL TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());

CREATE POLICY efa_read ON engineer_facility_assignments FOR SELECT TO authenticated
  USING (user_id = private.current_app_user_id() OR private.is_platform_admin());
CREATE POLICY efa_write ON engineer_facility_assignments FOR ALL TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());

-- Equipment ----------------------------------------------------------------
CREATE POLICY equipment_read ON equipment FOR SELECT TO authenticated
  USING (private.can_access_equipment(id));
CREATE POLICY equipment_write ON equipment FOR ALL TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());

-- Distribution -------------------------------------------------------------
CREATE POLICY distributions_read ON distributions FOR SELECT TO authenticated
  USING (private.can_access_facility(facility_id));
CREATE POLICY distributions_insert ON distributions FOR INSERT TO authenticated
  WITH CHECK (private.is_platform_admin());
CREATE POLICY distributions_update ON distributions FOR UPDATE TO authenticated
  USING (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FACILITY_ADMIN' AND facility_id = private.current_facility_id())
  )
  WITH CHECK (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FACILITY_ADMIN' AND facility_id = private.current_facility_id())
  );

CREATE POLICY distribution_items_read ON distribution_items FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM distributions d
    WHERE d.id = distribution_items.distribution_id
      AND private.can_access_facility(d.facility_id)
  ));
CREATE POLICY distribution_items_write ON distribution_items FOR ALL TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());

-- Commissioning ------------------------------------------------------------
CREATE POLICY functional_tests_read ON functional_tests FOR SELECT TO authenticated
  USING (private.can_access_facility(facility_id));
CREATE POLICY functional_tests_insert ON functional_tests FOR INSERT TO authenticated
  WITH CHECK (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FIELD_ENGINEER' AND private.can_access_facility(facility_id))
  );
CREATE POLICY functional_tests_update ON functional_tests FOR UPDATE TO authenticated
  USING (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FIELD_ENGINEER' AND private.can_access_facility(facility_id))
  )
  WITH CHECK (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FIELD_ENGINEER' AND private.can_access_facility(facility_id))
  );

CREATE POLICY trainings_read ON trainings FOR SELECT TO authenticated
  USING (private.can_access_facility(facility_id));
CREATE POLICY trainings_insert ON trainings FOR INSERT TO authenticated
  WITH CHECK (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FIELD_ENGINEER' AND private.can_access_facility(facility_id))
  );
CREATE POLICY trainings_update ON trainings FOR UPDATE TO authenticated
  USING (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FIELD_ENGINEER' AND private.can_access_facility(facility_id))
  )
  WITH CHECK (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FIELD_ENGINEER' AND private.can_access_facility(facility_id))
  );

CREATE POLICY handovers_read ON handovers FOR SELECT TO authenticated
  USING (private.can_access_facility(facility_id));
CREATE POLICY handovers_write ON handovers FOR ALL TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());

-- Ticketing ----------------------------------------------------------------
CREATE POLICY fault_tickets_read ON fault_tickets FOR SELECT TO authenticated
  USING (private.can_view_ticket(id));
CREATE POLICY fault_tickets_insert ON fault_tickets FOR INSERT TO authenticated
  WITH CHECK (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FACILITY_ADMIN' AND facility_id = private.current_facility_id())
  );
CREATE POLICY fault_tickets_update ON fault_tickets FOR UPDATE TO authenticated
  USING (private.is_platform_admin()) WITH CHECK (private.is_platform_admin());

CREATE POLICY ticket_messages_read ON ticket_messages FOR SELECT TO authenticated
  USING (private.can_view_ticket(ticket_id));
CREATE POLICY ticket_messages_insert ON ticket_messages FOR INSERT TO authenticated
  WITH CHECK (
    private.can_view_ticket(ticket_id)
    AND sender_id = private.current_app_user_id()
  );

CREATE POLICY downtime_read ON downtime_records FOR SELECT TO authenticated
  USING (private.can_access_facility(facility_id));

-- Preventive maintenance ---------------------------------------------------
CREATE POLICY pm_read ON maintenance_schedules FOR SELECT TO authenticated
  USING (private.can_access_facility(facility_id));
CREATE POLICY pm_insert ON maintenance_schedules FOR INSERT TO authenticated
  WITH CHECK (private.is_platform_admin());
CREATE POLICY pm_update ON maintenance_schedules FOR UPDATE TO authenticated
  USING (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FACILITY_ADMIN' AND facility_id = private.current_facility_id())
    OR (private.current_role_name() = 'FIELD_ENGINEER' AND private.can_access_facility(facility_id))
  )
  WITH CHECK (
    private.is_platform_admin()
    OR (private.current_role_name() = 'FACILITY_ADMIN' AND facility_id = private.current_facility_id())
    OR (private.current_role_name() = 'FIELD_ENGINEER' AND private.can_access_facility(facility_id))
  );

-- Notifications ------------------------------------------------------------
CREATE POLICY notifications_read ON notifications FOR SELECT TO authenticated
  USING (user_id = private.current_app_user_id());
CREATE POLICY notifications_mark_read ON notifications FOR UPDATE TO authenticated
  USING (user_id = private.current_app_user_id())
  WITH CHECK (user_id = private.current_app_user_id());

-- Audit and history are read-only for application roles ---------------------
CREATE POLICY audit_log_read ON audit_log FOR SELECT TO authenticated
  USING (private.current_role_name() IN ('PLATFORM_ADMIN', 'KEMENKES'));

CREATE POLICY equipment_status_history_read ON equipment_status_history FOR SELECT TO authenticated
  USING (private.can_access_equipment(equipment_id));

-- Files --------------------------------------------------------------------
CREATE POLICY file_attachments_read ON file_attachments FOR SELECT TO authenticated
  USING (
    uploaded_by = private.current_app_user_id()
    OR private.can_access_attachment(entity_type, entity_id)
  );
CREATE POLICY file_attachments_insert ON file_attachments FOR INSERT TO authenticated
  WITH CHECK (
    uploaded_by = private.current_app_user_id()
    AND private.can_access_attachment(entity_type, entity_id)
  );
CREATE POLICY file_attachments_delete ON file_attachments FOR DELETE TO authenticated
  USING (private.is_platform_admin());
