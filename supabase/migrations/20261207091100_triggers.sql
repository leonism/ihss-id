-- IHSS baseline 012: integrity triggers, lifecycle enforcement, audit capture.
-- All application-driven writes pass through these guards.

-- ---------------------------------------------------------------------------
-- updated_at
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DO $$
DECLARE t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'regions', 'facilities', 'users', 'equipment_categories', 'equipment',
    'distributions', 'functional_tests', 'trainings', 'handovers',
    'fault_tickets', 'downtime_records', 'maintenance_schedules',
    'engineer_facility_assignments'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_updated_at ON %I', t);
    EXECUTE format(
      'CREATE TRIGGER trg_updated_at BEFORE UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION public.set_updated_at()',
      t
    );
  END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- Distribution receipt: validate, then move only this batch's items
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_distribution_receipt()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    IF NEW.actual_delivery_date IS NULL OR NEW.receipt_object_path IS NULL OR NEW.receiver_name IS NULL THEN
      RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_INCOMPLETE: actual_delivery_date, receiver_name and receipt_object_path are required'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.apply_distribution_receipt()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    UPDATE equipment e
    SET facility_id = COALESCE(e.facility_id, NEW.facility_id),
        status = 'DELIVERED',
        status_reason = 'Delivery receipt confirmed for batch ' || NEW.batch_code
    FROM distribution_items di
    WHERE di.distribution_id = NEW.id
      AND e.id = di.equipment_id
      AND e.status = 'ON_DELIVERY';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_distribution_receipt_guard ON distributions;
CREATE TRIGGER trg_distribution_receipt_guard
  BEFORE UPDATE OF status ON distributions
  FOR EACH ROW EXECUTE FUNCTION public.guard_distribution_receipt();

DROP TRIGGER IF EXISTS trg_distribution_receipt_apply ON distributions;
CREATE TRIGGER trg_distribution_receipt_apply
  AFTER UPDATE OF status ON distributions
  FOR EACH ROW EXECUTE FUNCTION public.apply_distribution_receipt();

-- ---------------------------------------------------------------------------
-- Functional test / training verification stamps
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.stamp_functional_test_verification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF OLD.verified_by IS NOT NULL AND to_jsonb(NEW) IS DISTINCT FROM to_jsonb(OLD) THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_VERIFIED_IMMUTABLE'
      USING ERRCODE = '23514';
  END IF;
  IF NEW.verified_by IS NOT NULL AND OLD.verified_by IS NULL THEN
    IF NEW.test_result <> 'LULUS' THEN
      RAISE EXCEPTION 'FUNCTIONAL_TEST_VERIFY_REQUIRES_LULUS'
        USING ERRCODE = '23514';
    END IF;
    NEW.verified_at := now();
  ELSIF NEW.verified_by IS NULL AND OLD.verified_by IS NOT NULL THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_VERIFICATION_CANNOT_BE_REVOKED'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_functional_test_verify ON functional_tests;
CREATE TRIGGER trg_functional_test_verify
  BEFORE UPDATE ON functional_tests
  FOR EACH ROW EXECUTE FUNCTION public.stamp_functional_test_verification();

CREATE OR REPLACE FUNCTION public.stamp_training_verification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF OLD.verified_by IS NOT NULL AND to_jsonb(NEW) IS DISTINCT FROM to_jsonb(OLD) THEN
    RAISE EXCEPTION 'TRAINING_VERIFIED_IMMUTABLE'
      USING ERRCODE = '23514';
  END IF;
  IF NEW.verified_by IS NOT NULL AND OLD.verified_by IS NULL THEN
    NEW.verified_at := now();
  ELSIF NEW.verified_by IS NULL AND OLD.verified_by IS NOT NULL THEN
    RAISE EXCEPTION 'TRAINING_VERIFICATION_CANNOT_BE_REVOKED'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_training_verify ON trainings;
CREATE TRIGGER trg_training_verify
  BEFORE UPDATE ON trainings
  FOR EACH ROW EXECUTE FUNCTION public.stamp_training_verification();

-- ---------------------------------------------------------------------------
-- Handover completion: mandatory documents, then commission equipment
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_handover_completion()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    IF NEW.sttb_object_path IS NULL OR NEW.basto_object_path IS NULL OR NEW.ba_aspak_object_path IS NULL THEN
      RAISE EXCEPTION 'HANDOVER_DOCUMENTS_REQUIRED: STTB, BASTO and BA ASPAK are mandatory'
        USING ERRCODE = '23514';
    END IF;
    IF NEW.verified_by IS NULL THEN
      RAISE EXCEPTION 'HANDOVER_VERIFIER_REQUIRED'
        USING ERRCODE = '23514';
    END IF;
    NEW.completed_at := COALESCE(NEW.completed_at, now());
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.apply_handover_completion()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    UPDATE equipment
    SET status = 'ACTIVE',
        aspak_registered = true,
        status_reason = 'Handover completed'
    WHERE id = NEW.equipment_id
      AND status = 'HANDOVER';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_handover_guard ON handovers;
CREATE TRIGGER trg_handover_guard
  BEFORE UPDATE OF status ON handovers
  FOR EACH ROW EXECUTE FUNCTION public.guard_handover_completion();

DROP TRIGGER IF EXISTS trg_handover_apply ON handovers;
CREATE TRIGGER trg_handover_apply
  AFTER UPDATE OF status ON handovers
  FOR EACH ROW EXECUTE FUNCTION public.apply_handover_completion();

-- ---------------------------------------------------------------------------
-- Equipment lifecycle: one validator, explicit gates, automatic history
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.validate_equipment_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_reason TEXT := NULLIF(btrim(COALESCE(NEW.status_reason, '')), '');
  v_valid BOOLEAN;
  v_actor UUID := private.current_app_user_id();
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status THEN
    v_valid := (
      (OLD.status = 'PENDING_DELIVERY' AND NEW.status = 'ON_DELIVERY') OR
      (OLD.status = 'ON_DELIVERY' AND NEW.status = 'DELIVERED') OR
      (OLD.status = 'DELIVERED' AND NEW.status = 'INSTALLATION') OR
      (OLD.status = 'INSTALLATION' AND NEW.status = 'FUNCTIONAL_TEST') OR
      (OLD.status = 'FUNCTIONAL_TEST' AND NEW.status = 'TRAINING') OR
      (OLD.status = 'TRAINING' AND NEW.status = 'HANDOVER') OR
      (OLD.status = 'HANDOVER' AND NEW.status = 'ACTIVE') OR
      (OLD.status = 'ACTIVE' AND NEW.status = 'UNDER_MAINTENANCE') OR
      (OLD.status = 'UNDER_MAINTENANCE' AND NEW.status = 'ACTIVE') OR
      (OLD.status = 'ACTIVE' AND NEW.status = 'DOWNTIME') OR
      (OLD.status = 'DOWNTIME' AND NEW.status = 'ACTIVE') OR
      (OLD.status IN ('ACTIVE', 'DOWNTIME', 'UNDER_MAINTENANCE') AND NEW.status = 'DECOMMISSIONED')
    );

    IF NOT v_valid THEN
      RAISE EXCEPTION 'INVALID_EQUIPMENT_TRANSITION: % -> %', OLD.status, NEW.status
        USING ERRCODE = '23514';
    END IF;

    IF NEW.status = 'FUNCTIONAL_TEST' AND NOT EXISTS (
      SELECT 1 FROM functional_tests f
      WHERE f.equipment_id = OLD.id AND f.test_result = 'LULUS'
    ) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: functional test LULUS is required before FUNCTIONAL_TEST'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.status = 'TRAINING' AND NOT EXISTS (
      SELECT 1 FROM functional_tests f
      WHERE f.equipment_id = OLD.id AND f.test_result = 'LULUS' AND f.verified_at IS NOT NULL
    ) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: verified functional test is required before TRAINING'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.status = 'HANDOVER' AND NOT EXISTS (
      SELECT 1 FROM trainings t
      WHERE t.equipment_id = OLD.id AND t.status = 'LULUS'
    ) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: successful training is required before HANDOVER'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.status = 'ACTIVE' AND OLD.status = 'HANDOVER' AND NOT EXISTS (
      SELECT 1 FROM handovers h
      WHERE h.equipment_id = OLD.id
        AND h.status = 'SELESAI'
        AND h.sttb_object_path IS NOT NULL
        AND h.basto_object_path IS NOT NULL
        AND h.ba_aspak_object_path IS NOT NULL
    ) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: completed handover with STTB, BASTO and BA ASPAK is required before ACTIVE'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.status IN ('UNDER_MAINTENANCE', 'DECOMMISSIONED') AND v_reason IS NULL THEN
      RAISE EXCEPTION 'TRANSITION_REASON_REQUIRED: % requires a reason', NEW.status
        USING ERRCODE = '23514';
    END IF;

    INSERT INTO equipment_status_history (
      equipment_id, changed_by, actor_type, from_status, to_status, reason
    ) VALUES (
      OLD.id,
      v_actor,
      CASE WHEN v_actor IS NULL THEN 'SYSTEM'::actor_type ELSE 'USER'::actor_type END,
      OLD.status,
      NEW.status,
      v_reason
    );

    NEW.status_reason := NULL;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_equipment_transition ON equipment;
CREATE TRIGGER trg_equipment_transition
  BEFORE UPDATE ON equipment
  FOR EACH ROW EXECUTE FUNCTION public.validate_equipment_transition();

-- ---------------------------------------------------------------------------
-- Fault ticket: numbering, facts, progress, resolution, downtime coupling
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_ticket_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE v_facility UUID;
BEGIN
  SELECT e.facility_id INTO v_facility FROM equipment e WHERE e.id = NEW.equipment_id;
  IF v_facility IS NOT NULL AND v_facility <> NEW.facility_id THEN
    RAISE EXCEPTION 'TICKET_EQUIPMENT_FACILITY_MISMATCH'
      USING ERRCODE = '23514';
  END IF;
  IF NEW.status <> 'PENDING' THEN
    RAISE EXCEPTION 'TICKET_MUST_START_PENDING'
      USING ERRCODE = '23514';
  END IF;
  NEW.reported_by := COALESCE(NEW.reported_by, private.current_app_user_id());
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.guard_ticket_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NOT (
      (OLD.status = 'PENDING' AND NEW.status = 'ON_PROGRESS') OR
      (OLD.status = 'ON_PROGRESS' AND NEW.status = 'SELESAI')
    ) THEN
      RAISE EXCEPTION 'INVALID_TICKET_TRANSITION: % -> %', OLD.status, NEW.status
        USING ERRCODE = '23514';
    END IF;

    IF NEW.status = 'ON_PROGRESS' THEN
      IF NEW.follow_up_action IS NULL THEN
        RAISE EXCEPTION 'TICKET_FOLLOWUP_REQUIRED'
          USING ERRCODE = '23514';
      END IF;
      NEW.responded_at := COALESCE(NEW.responded_at, now());
    END IF;

    IF NEW.status = 'SELESAI' THEN
      IF NEW.ba_penyelesaian_object_path IS NULL THEN
        RAISE EXCEPTION 'TICKET_CLOSURE_REQUIRES_BA_PENYELESAIAN'
          USING ERRCODE = '23514';
      END IF;
      NEW.resolved_at := COALESCE(NEW.resolved_at, now());
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.open_ticket_downtime()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.status = 'ON_PROGRESS' AND OLD.status = 'PENDING' THEN
    INSERT INTO downtime_records (
      equipment_id, facility_id, ticket_id, status, problem_type,
      follow_up_action, follow_up_note, trigger_type
    ) VALUES (
      NEW.equipment_id, NEW.facility_id, NEW.id, 'ON_PROGRESS', NEW.fault_type::text,
      NEW.follow_up_action::text, NEW.follow_up_note, 'MANUAL'
    )
    ON CONFLICT DO NOTHING;

    UPDATE equipment
    SET status = 'DOWNTIME',
        status_reason = 'Fault follow-up assigned for ticket ' || NEW.ticket_number
    WHERE id = NEW.equipment_id
      AND status = 'ACTIVE';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.close_ticket_downtime()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE v_unresolved INTEGER;
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status = 'ON_PROGRESS' THEN
    UPDATE downtime_records
    SET status = 'RESOLVED',
        resolve_date = CURRENT_DATE,
        resolved_hours = ROUND(EXTRACT(EPOCH FROM (now() - created_at)) / 3600.0, 2)
    WHERE equipment_id = NEW.equipment_id
      AND status = 'ON_PROGRESS';

    SELECT COUNT(*) INTO v_unresolved
    FROM fault_tickets t
    WHERE t.equipment_id = NEW.equipment_id
      AND t.status IN ('PENDING', 'ON_PROGRESS');

    IF v_unresolved = 0 AND NOT EXISTS (
      SELECT 1 FROM downtime_records d
      WHERE d.equipment_id = NEW.equipment_id AND d.status = 'ON_PROGRESS'
    ) THEN
      UPDATE equipment
      SET status = 'ACTIVE',
          status_reason = 'All fault tickets resolved'
      WHERE id = NEW.equipment_id
        AND status = 'DOWNTIME';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ticket_insert ON fault_tickets;
CREATE TRIGGER trg_ticket_insert
  BEFORE INSERT ON fault_tickets
  FOR EACH ROW EXECUTE FUNCTION public.guard_ticket_insert();

DROP TRIGGER IF EXISTS trg_ticket_update ON fault_tickets;
CREATE TRIGGER trg_ticket_update
  BEFORE UPDATE ON fault_tickets
  FOR EACH ROW EXECUTE FUNCTION public.guard_ticket_update();

DROP TRIGGER IF EXISTS trg_ticket_open_downtime ON fault_tickets;
CREATE TRIGGER trg_ticket_open_downtime
  AFTER UPDATE ON fault_tickets
  FOR EACH ROW EXECUTE FUNCTION public.open_ticket_downtime();

DROP TRIGGER IF EXISTS trg_ticket_close_downtime ON fault_tickets;
CREATE TRIGGER trg_ticket_close_downtime
  AFTER UPDATE ON fault_tickets
  FOR EACH ROW EXECUTE FUNCTION public.close_ticket_downtime();

-- ---------------------------------------------------------------------------
-- Preventive maintenance: completion facts, equipment stamp, next cycle
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.complete_pm_cycle()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE v_interval INTEGER;
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    UPDATE equipment
    SET last_maintenance_at = now(),
        maintenance_counter = maintenance_counter + 1
    WHERE id = NEW.equipment_id;

    SELECT ec.maintenance_interval_days INTO v_interval
    FROM equipment e
    LEFT JOIN equipment_categories ec ON ec.id = e.category_id
    WHERE e.id = NEW.equipment_id;

    INSERT INTO maintenance_schedules (
      equipment_id, facility_id, maintenance_type, counter, due_date, status
    ) VALUES (
      NEW.equipment_id,
      NEW.facility_id,
      NEW.maintenance_type,
      NEW.counter + 1,
      COALESCE(NEW.actual_date, CURRENT_DATE) + COALESCE(v_interval, 180),
      'BELUM_SELESAI'
    )
    ON CONFLICT (equipment_id, counter) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_pm_complete ON maintenance_schedules;
CREATE TRIGGER trg_pm_complete
  AFTER UPDATE OF status ON maintenance_schedules
  FOR EACH ROW EXECUTE FUNCTION public.complete_pm_cycle();

-- ---------------------------------------------------------------------------
-- Audit log: append-only, covers all critical tables
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.write_audit_log()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user UUID := private.current_app_user_id();
  v_record_id UUID;
  v_action audit_action;
BEGIN
  v_record_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.id ELSE NEW.id END;

  v_action := CASE
    WHEN TG_OP = 'INSERT' THEN 'CREATE'::audit_action
    WHEN TG_OP = 'DELETE' THEN 'DELETE'::audit_action
    WHEN (to_jsonb(OLD) ? 'status')
      AND (to_jsonb(OLD) ->> 'status') IS DISTINCT FROM (to_jsonb(NEW) ->> 'status')
      THEN 'STATUS_CHANGE'::audit_action
    ELSE 'UPDATE'::audit_action
  END;

  INSERT INTO public.audit_log (
    user_id, actor_type, action, table_name, record_id, before_data, after_data
  ) VALUES (
    v_user,
    CASE WHEN v_user IS NULL THEN 'SYSTEM'::actor_type ELSE 'USER'::actor_type END,
    v_action,
    TG_TABLE_NAME,
    v_record_id,
    CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END,
    CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END
  );

  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END;
$$;

DO $$
DECLARE t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'facilities', 'roles', 'users', 'user_jurisdictions',
    'engineer_facility_assignments', 'equipment_categories', 'equipment',
    'distributions', 'distribution_items', 'functional_tests', 'trainings',
    'handovers', 'fault_tickets', 'ticket_messages', 'downtime_records',
    'maintenance_schedules', 'file_attachments'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_audit ON %I', t);
    EXECUTE format(
      'CREATE TRIGGER trg_audit AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION public.write_audit_log()',
      t
    );
  END LOOP;
END;
$$;

REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_distribution_receipt() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.apply_distribution_receipt() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.stamp_functional_test_verification() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.stamp_training_verification() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_handover_completion() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.apply_handover_completion() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.validate_equipment_transition() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_ticket_insert() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_ticket_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.open_ticket_downtime() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.close_ticket_downtime() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_pm_cycle() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.write_audit_log() FROM PUBLIC, anon, authenticated;
