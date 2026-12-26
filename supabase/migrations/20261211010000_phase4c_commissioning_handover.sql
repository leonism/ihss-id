-- Phase 4C-02: guarded commissioning, training and handover workflow.
-- Forward-only migration. All operational writes pass through caller-checked RPCs.
BEGIN;

-- Direct table DML would let a caller forge verification stamps or complete a
-- handover without satisfying the workflow. Reads remain governed by existing RLS.
ALTER TABLE public.functional_tests
  ADD COLUMN checklist jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD CONSTRAINT functional_tests_checklist_array CHECK (jsonb_typeof(checklist)='array' AND jsonb_array_length(checklist)<=100);
ALTER TABLE public.trainings
  ADD COLUMN participants jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN attendance jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD CONSTRAINT trainings_participants_array CHECK (jsonb_typeof(participants)='array' AND jsonb_array_length(participants)<=100),
  ADD CONSTRAINT trainings_attendance_array CHECK (jsonb_typeof(attendance)='array' AND jsonb_array_length(attendance)<=100);

REVOKE INSERT, UPDATE, DELETE ON public.functional_tests FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.trainings FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.handovers FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.functional_tests, public.trainings, public.handovers TO authenticated;

-- The latest attempt, not any historical pass, is authoritative.
CREATE OR REPLACE FUNCTION private.latest_verified_functional_test_pass(p_equipment_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
      FROM public.functional_tests f
     WHERE f.equipment_id = p_equipment_id
       AND f.test_result = 'LULUS'
       AND f.verified_at IS NOT NULL
       AND f.test_doc_object_path IS NOT NULL
       AND jsonb_array_length(f.checklist)>0
       AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(f.checklist) x WHERE x->>'result'='FAIL')
       AND f.id = (
         SELECT f2.id FROM public.functional_tests f2
          WHERE f2.equipment_id = p_equipment_id
          ORDER BY f2.created_at DESC, f2.id DESC LIMIT 1
       )
  );
$$;
REVOKE ALL ON FUNCTION private.latest_verified_functional_test_pass(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.latest_verified_functional_test_pass(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION private.latest_verified_training_pass(p_equipment_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
      FROM public.trainings t
     WHERE t.equipment_id = p_equipment_id
       AND t.status = 'LULUS'
       AND t.verified_at IS NOT NULL
       AND t.training_doc_object_path IS NOT NULL
       AND jsonb_array_length(t.participants)>0
       AND jsonb_array_length(t.attendance)=jsonb_array_length(t.participants)
       AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(t.attendance) x WHERE x->>'attended'='false')
       AND t.id = (
         SELECT t2.id FROM public.trainings t2
          WHERE t2.equipment_id = p_equipment_id
          ORDER BY t2.created_at DESC, t2.id DESC LIMIT 1
       )
  );
$$;
REVOKE ALL ON FUNCTION private.latest_verified_training_pass(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.latest_verified_training_pass(uuid) TO authenticated;

-- Harden lifecycle gates. A later failed/pending attempt invalidates an older pass.
CREATE OR REPLACE FUNCTION public.validate_equipment_transition()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_reason text := NULLIF(btrim(COALESCE(NEW.status_reason, '')), '');
  v_actor uuid := private.current_app_user_id();
  v_reference_type text := NULLIF(current_setting('ihss.equipment_reference_type', true), '');
  v_reference_id_text text := NULLIF(current_setting('ihss.equipment_reference_id', true), '');
  v_reference_id uuid;
  v_reference_exists boolean := false;
  v_valid boolean;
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
      RAISE EXCEPTION 'INVALID_EQUIPMENT_TRANSITION: % -> %', OLD.status, NEW.status USING ERRCODE = '23514';
    END IF;

    IF NEW.status = 'FUNCTIONAL_TEST' AND NOT private.latest_verified_functional_test_pass(OLD.id) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: functional test LULUS is required before FUNCTIONAL_TEST' USING ERRCODE = '23514';
    END IF;
    IF NEW.status = 'TRAINING' AND NOT private.latest_verified_functional_test_pass(OLD.id) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: verified functional test is required before TRAINING' USING ERRCODE = '23514';
    END IF;
    IF NEW.status = 'HANDOVER' AND NOT private.latest_verified_training_pass(OLD.id) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: successful training is required before HANDOVER' USING ERRCODE = '23514';
    END IF;
    IF NEW.status = 'ACTIVE' AND OLD.status = 'HANDOVER' AND NOT EXISTS (
      SELECT 1 FROM public.handovers h
       WHERE h.equipment_id = OLD.id AND h.status = 'SELESAI'
         AND h.sttb_object_path IS NOT NULL AND h.basto_object_path IS NOT NULL
         AND h.ba_aspak_object_path IS NOT NULL
    ) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: completed handover with STTB, BASTO and BA ASPAK is required before ACTIVE' USING ERRCODE = '23514';
    END IF;
    IF NEW.status IN ('UNDER_MAINTENANCE', 'DECOMMISSIONED') AND v_reason IS NULL THEN
      RAISE EXCEPTION 'TRANSITION_REASON_REQUIRED: % requires a reason', NEW.status USING ERRCODE = '23514';
    END IF;
    IF (v_reference_type IS NULL) <> (v_reference_id_text IS NULL) THEN
      RAISE EXCEPTION 'INVALID_EQUIPMENT_REFERENCE: type and id must be supplied together' USING ERRCODE = '23514';
    END IF;
    IF v_reference_type IS NOT NULL THEN
      BEGIN v_reference_id := v_reference_id_text::uuid;
      EXCEPTION WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'INVALID_EQUIPMENT_REFERENCE: invalid id' USING ERRCODE = '23514';
      END;
      CASE v_reference_type
        WHEN 'DISTRIBUTION' THEN
          SELECT EXISTS (SELECT 1 FROM public.distribution_items di WHERE di.equipment_id=OLD.id AND di.distribution_id=v_reference_id) INTO v_reference_exists;
        WHEN 'FUNCTIONAL_TEST' THEN
          SELECT EXISTS (SELECT 1 FROM public.functional_tests f WHERE f.equipment_id=OLD.id AND f.id=v_reference_id) INTO v_reference_exists;
        WHEN 'TRAINING' THEN
          SELECT EXISTS (SELECT 1 FROM public.trainings t WHERE t.equipment_id=OLD.id AND t.id=v_reference_id) INTO v_reference_exists;
        WHEN 'HANDOVER' THEN
          SELECT EXISTS (SELECT 1 FROM public.handovers h WHERE h.equipment_id=OLD.id AND h.id=v_reference_id) INTO v_reference_exists;
        WHEN 'PM' THEN
          SELECT EXISTS (SELECT 1 FROM public.maintenance_schedules m WHERE m.equipment_id=OLD.id AND m.id=v_reference_id) INTO v_reference_exists;
        WHEN 'TICKET' THEN
          SELECT EXISTS (SELECT 1 FROM public.fault_tickets t WHERE t.equipment_id=OLD.id AND t.id=v_reference_id) INTO v_reference_exists;
        ELSE
          RAISE EXCEPTION 'INVALID_EQUIPMENT_REFERENCE: unsupported type' USING ERRCODE = '23514';
      END CASE;
      IF NOT v_reference_exists THEN
        RAISE EXCEPTION 'INVALID_EQUIPMENT_REFERENCE: record does not belong to equipment' USING ERRCODE = '23514';
      END IF;
    END IF;
    INSERT INTO public.equipment_status_history(equipment_id, changed_by, actor_type, from_status, to_status, reason, reference_type, reference_id)
    VALUES (OLD.id, v_actor, CASE WHEN v_actor IS NULL THEN 'SYSTEM'::public.actor_type ELSE 'USER'::public.actor_type END,
      OLD.status, NEW.status, v_reason, v_reference_type, v_reference_id);
    NEW.status_reason := NULL;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.validate_equipment_transition() FROM PUBLIC, anon, authenticated;

-- Functional test attempt. Each call inserts a new immutable attempt record;
-- failed and superseded attempts are never overwritten.
CREATE OR REPLACE FUNCTION public.record_functional_test(
  p_reference_code text, p_equipment_id uuid, p_actual_test_date date,
  p_test_result public.test_result, p_notes text, p_test_doc_object_path text, p_checklist jsonb
) RETURNS SETOF public.functional_tests
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_actor uuid := private.current_app_user_id(); v_facility uuid; v_row public.functional_tests%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user() OR private.current_role_name() NOT IN ('PLATFORM_ADMIN','FIELD_ENGINEER') THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_RECORD_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  IF p_reference_code IS NULL OR length(btrim(p_reference_code)) NOT BETWEEN 2 AND 50
     OR p_equipment_id IS NULL OR p_actual_test_date IS NULL OR p_actual_test_date>CURRENT_DATE OR p_test_result IS NULL
     OR (p_notes IS NOT NULL AND length(p_notes)>4000)
     OR p_checklist IS NULL OR jsonb_typeof(p_checklist)<>'array' OR (CASE WHEN jsonb_typeof(p_checklist)='array' THEN jsonb_array_length(p_checklist) ELSE 0 END) NOT BETWEEN 1 AND 100
     OR EXISTS (SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_checklist)='array' THEN p_checklist ELSE '[]'::jsonb END) x
       WHERE jsonb_typeof(x)<>'object' OR length(COALESCE(x->>'key','')) NOT BETWEEN 1 AND 80
         OR length(COALESCE(x->>'label','')) NOT BETWEEN 1 AND 300
         OR COALESCE(x->>'result','') NOT IN ('PASS','FAIL','NA'))
     OR (SELECT count(*) FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_checklist)='array' THEN p_checklist ELSE '[]'::jsonb END) x) <>
        (SELECT count(DISTINCT x->>'key') FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_checklist)='array' THEN p_checklist ELSE '[]'::jsonb END) x)
     OR (p_test_result='LULUS' AND EXISTS (SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_checklist)='array' THEN p_checklist ELSE '[]'::jsonb END) x WHERE x->>'result'='FAIL')) THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_INPUT_INVALID' USING ERRCODE='22023';
  END IF;
  SELECT e.facility_id INTO v_facility FROM public.equipment e WHERE e.id=p_equipment_id FOR UPDATE;
  IF NOT FOUND OR (v_facility IS NOT NULL AND NOT private.can_access_facility(v_facility)) THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_EQUIPMENT_NOT_FOUND' USING ERRCODE='42501';
  END IF;
  IF (SELECT status FROM public.equipment WHERE id=p_equipment_id) NOT IN ('DELIVERED','INSTALLATION','FUNCTIONAL_TEST') THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_EQUIPMENT_STATE_INVALID' USING ERRCODE='23514';
  END IF;
  -- Evidence is attached after the attempt is created so its entity_id can
  -- be bound to the generated functional_test UUID without accepting a path
  -- belonging to another attempt.
  IF p_test_doc_object_path IS NOT NULL THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_EVIDENCE_ATTACH_AFTER_CREATE' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.functional_tests(reference_code,equipment_id,facility_id,technician_id,actual_test_date,test_result,notes,test_doc_object_path,checklist)
  VALUES(btrim(p_reference_code),p_equipment_id,v_facility,v_actor,p_actual_test_date,p_test_result,NULLIF(btrim(p_notes),''),NULL,p_checklist)
  RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_functional_test(p_test_id uuid)
RETURNS SETOF public.functional_tests
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_row public.functional_tests%ROWTYPE; v_actor uuid := private.current_app_user_id();
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_VERIFY_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_row FROM public.functional_tests WHERE id=p_test_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'FUNCTIONAL_TEST_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_row.test_result <> 'LULUS' OR v_row.test_doc_object_path IS NULL
     OR jsonb_array_length(v_row.checklist)=0
     OR EXISTS (SELECT 1 FROM jsonb_array_elements(v_row.checklist) x WHERE x->>'result'='FAIL') THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_VERIFY_REQUIRES_PASS_AND_EVIDENCE' USING ERRCODE='23514';
  END IF;
  IF EXISTS (SELECT 1 FROM public.functional_tests f WHERE f.equipment_id=v_row.equipment_id
      AND (f.created_at,f.id)>(v_row.created_at,v_row.id)) THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_NOT_LATEST_ATTEMPT' USING ERRCODE='23514';
  END IF;
  UPDATE public.functional_tests SET verified_by=v_actor WHERE id=p_test_id RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.attach_functional_test_evidence(p_test_id uuid,p_object_path text)
RETURNS SETOF public.functional_tests
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_row public.functional_tests%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user() OR private.current_role_name() NOT IN ('PLATFORM_ADMIN','FIELD_ENGINEER') THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_EVIDENCE_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_row FROM public.functional_tests WHERE id=p_test_id FOR UPDATE;
  IF NOT FOUND OR NOT private.can_access_facility(v_row.facility_id) THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_NOT_FOUND' USING ERRCODE='42501';
  END IF;
  IF v_row.verified_at IS NOT NULL OR v_row.test_doc_object_path IS NOT NULL THEN
    RAISE EXCEPTION 'FUNCTIONAL_TEST_EVIDENCE_LOCKED' USING ERRCODE='23514';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.file_attachments f
     WHERE f.entity_type='UJI_FUNGSI' AND f.entity_id=p_test_id
       AND f.bucket='uji-fungsi-docs' AND f.object_path=p_object_path
       AND f.mime_type IN ('application/pdf','image/jpeg','image/png')
       AND f.size_bytes BETWEEN 1 AND 5242880
  ) THEN RAISE EXCEPTION 'FUNCTIONAL_TEST_EVIDENCE_INVALID' USING ERRCODE='23514'; END IF;
  UPDATE public.functional_tests SET test_doc_object_path=p_object_path
   WHERE id=p_test_id RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

-- Training session lifecycle. Verification is a separate privileged action.
CREATE OR REPLACE FUNCTION public.create_training(
  p_reference_code text,p_equipment_id uuid,p_trainer_name text,p_scheduled_date date,p_notes text,p_participants jsonb
) RETURNS SETOF public.trainings
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_facility uuid; v_row public.trainings%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user() OR private.current_role_name() NOT IN ('PLATFORM_ADMIN','FIELD_ENGINEER') THEN
    RAISE EXCEPTION 'TRAINING_CREATE_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  IF p_reference_code IS NULL OR length(btrim(p_reference_code)) NOT BETWEEN 2 AND 50
     OR p_equipment_id IS NULL OR (p_trainer_name IS NOT NULL AND length(btrim(p_trainer_name))>200)
     OR (p_notes IS NOT NULL AND length(p_notes)>4000)
     OR p_participants IS NULL OR jsonb_typeof(p_participants)<>'array' OR (CASE WHEN jsonb_typeof(p_participants)='array' THEN jsonb_array_length(p_participants) ELSE 0 END) NOT BETWEEN 1 AND 100
     OR EXISTS (SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_participants)='array' THEN p_participants ELSE '[]'::jsonb END) x
       WHERE jsonb_typeof(x)<>'object' OR length(COALESCE(x->>'name','')) NOT BETWEEN 1 AND 200
         OR (x ? 'role' AND length(COALESCE(x->>'role',''))>100)) THEN
    RAISE EXCEPTION 'TRAINING_INPUT_INVALID' USING ERRCODE='22023';
  END IF;
  SELECT facility_id INTO v_facility FROM public.equipment WHERE id=p_equipment_id FOR UPDATE;
  IF NOT FOUND OR (v_facility IS NOT NULL AND NOT private.can_access_facility(v_facility)) THEN
    RAISE EXCEPTION 'TRAINING_EQUIPMENT_NOT_FOUND' USING ERRCODE='42501';
  END IF;
  IF NOT private.latest_verified_functional_test_pass(p_equipment_id) THEN
    RAISE EXCEPTION 'TRAINING_REQUIRES_VERIFIED_FUNCTIONAL_TEST' USING ERRCODE='23514';
  END IF;
  IF (SELECT status FROM public.equipment WHERE id=p_equipment_id) NOT IN ('FUNCTIONAL_TEST','TRAINING') THEN
    RAISE EXCEPTION 'TRAINING_EQUIPMENT_STATE_INVALID' USING ERRCODE='23514';
  END IF;
  IF (SELECT count(*) FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_participants)='array' THEN p_participants ELSE '[]'::jsonb END) x) <>
     (SELECT count(DISTINCT x->>'name') FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_participants)='array' THEN p_participants ELSE '[]'::jsonb END) x) THEN
    RAISE EXCEPTION 'TRAINING_PARTICIPANTS_DUPLICATE' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.trainings(reference_code,equipment_id,facility_id,trainer_name,scheduled_date,status,notes,participants)
  VALUES(btrim(p_reference_code),p_equipment_id,v_facility,NULLIF(btrim(p_trainer_name),''),p_scheduled_date,'TERJADWAL',NULLIF(btrim(p_notes),''),p_participants)
  RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.record_training(
  p_training_id uuid,p_actual_date date,p_status public.training_status,p_training_doc_object_path text,p_notes text,p_attendance jsonb
) RETURNS SETOF public.trainings
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_row public.trainings%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user() OR private.current_role_name() NOT IN ('PLATFORM_ADMIN','FIELD_ENGINEER') THEN
    RAISE EXCEPTION 'TRAINING_RECORD_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_row FROM public.trainings WHERE id=p_training_id FOR UPDATE;
  IF NOT FOUND OR NOT private.can_access_facility(v_row.facility_id) THEN RAISE EXCEPTION 'TRAINING_NOT_FOUND' USING ERRCODE='42501'; END IF;
  IF v_row.verified_at IS NOT NULL THEN RAISE EXCEPTION 'TRAINING_ALREADY_VERIFIED' USING ERRCODE='23514'; END IF;
  IF (SELECT status FROM public.equipment WHERE id=v_row.equipment_id) NOT IN ('FUNCTIONAL_TEST','TRAINING') THEN
    RAISE EXCEPTION 'TRAINING_EQUIPMENT_STATE_INVALID' USING ERRCODE='23514';
  END IF;
  IF p_status IS NULL OR p_status NOT IN ('LULUS','GAGAL','BELUM_DILAKSANAKAN','TERJADWAL','MENUNGGU_JADWAL')
     OR (p_status IN ('LULUS','GAGAL') AND (p_actual_date IS NULL OR p_actual_date>CURRENT_DATE))
     OR (p_notes IS NOT NULL AND length(p_notes)>4000)
     OR p_attendance IS NULL OR jsonb_typeof(p_attendance)<>'array'
     OR (CASE WHEN jsonb_typeof(p_attendance)='array' THEN jsonb_array_length(p_attendance) ELSE 0 END)>100
     OR (CASE WHEN jsonb_typeof(p_attendance)='array' THEN jsonb_array_length(p_attendance) ELSE 0 END) <> jsonb_array_length(v_row.participants)
     OR (SELECT count(*) FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_attendance)='array' THEN p_attendance ELSE '[]'::jsonb END) x) <>
        (SELECT count(DISTINCT x->>'name') FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_attendance)='array' THEN p_attendance ELSE '[]'::jsonb END) x)
     OR EXISTS (SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_attendance)='array' THEN p_attendance ELSE '[]'::jsonb END) x
       WHERE jsonb_typeof(x)<>'object' OR length(COALESCE(x->>'name','')) NOT BETWEEN 1 AND 200
         OR COALESCE(jsonb_typeof(x->'attended'),'')<>'boolean'
         OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_row.participants) p WHERE p->>'name'=x->>'name')) THEN
    RAISE EXCEPTION 'TRAINING_RESULT_INVALID' USING ERRCODE='22023';
  END IF;
  IF p_training_doc_object_path IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.file_attachments fa WHERE fa.entity_type='TRAINING'
      AND fa.entity_id=p_training_id AND fa.bucket='training-docs'
      AND fa.object_path=p_training_doc_object_path AND fa.mime_type IN ('application/pdf','image/jpeg','image/png') AND fa.size_bytes BETWEEN 1 AND 5242880
  ) THEN RAISE EXCEPTION 'TRAINING_EVIDENCE_INVALID' USING ERRCODE='23514'; END IF;
  IF p_status='LULUS' AND EXISTS (SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_attendance)='array' THEN p_attendance ELSE '[]'::jsonb END) x WHERE x->>'attended'='false') THEN
    RAISE EXCEPTION 'TRAINING_PASS_REQUIRES_FULL_ATTENDANCE' USING ERRCODE='23514';
  END IF;
  UPDATE public.trainings SET actual_date=p_actual_date,status=p_status,
    training_doc_object_path=p_training_doc_object_path,attendance=p_attendance,
    notes=COALESCE(NULLIF(btrim(p_notes),''),notes)
  WHERE id=p_training_id RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_training(p_training_id uuid)
RETURNS SETOF public.trainings
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_row public.trainings%ROWTYPE; v_actor uuid := private.current_app_user_id();
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'TRAINING_VERIFY_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_row FROM public.trainings WHERE id=p_training_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'TRAINING_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_row.status <> 'LULUS' OR v_row.training_doc_object_path IS NULL
     OR jsonb_array_length(v_row.participants)=0
     OR jsonb_array_length(v_row.participants) <> jsonb_array_length(v_row.attendance)
     OR EXISTS (SELECT 1 FROM jsonb_array_elements(v_row.attendance) x WHERE x->>'attended'='false') THEN
    RAISE EXCEPTION 'TRAINING_VERIFY_REQUIRES_PASS_ATTENDANCE_AND_EVIDENCE' USING ERRCODE='23514';
  END IF;
  IF EXISTS (SELECT 1 FROM public.trainings t WHERE t.equipment_id=v_row.equipment_id
      AND (t.created_at,t.id)>(v_row.created_at,v_row.id)) THEN
    RAISE EXCEPTION 'TRAINING_NOT_LATEST_ATTEMPT' USING ERRCODE='23514';
  END IF;
  UPDATE public.trainings SET verified_by=v_actor WHERE id=p_training_id RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

-- Create a handover only after the latest functional test and training are
-- verified passes. The equipment transition is tied to this handover record.
CREATE OR REPLACE FUNCTION public.create_handover(p_reference_code text,p_equipment_id uuid)
RETURNS SETOF public.handovers
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_facility uuid; v_row public.handovers%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'HANDOVER_CREATE_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  IF p_reference_code IS NULL OR length(btrim(p_reference_code)) NOT BETWEEN 2 AND 50 OR p_equipment_id IS NULL THEN
    RAISE EXCEPTION 'HANDOVER_INPUT_INVALID' USING ERRCODE='22023';
  END IF;
  SELECT facility_id INTO v_facility FROM public.equipment WHERE id=p_equipment_id FOR UPDATE;
  IF NOT FOUND OR v_facility IS NULL THEN RAISE EXCEPTION 'HANDOVER_EQUIPMENT_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF NOT private.latest_verified_functional_test_pass(p_equipment_id) OR NOT private.latest_verified_training_pass(p_equipment_id) THEN
    RAISE EXCEPTION 'HANDOVER_COMMISSIONING_INCOMPLETE' USING ERRCODE='23514';
  END IF;
  IF (SELECT status FROM public.equipment WHERE id=p_equipment_id) NOT IN ('TRAINING','HANDOVER') THEN
    RAISE EXCEPTION 'HANDOVER_EQUIPMENT_STATE_INVALID' USING ERRCODE='23514';
  END IF;
  INSERT INTO public.handovers(reference_code,equipment_id,facility_id,status)
  VALUES(btrim(p_reference_code),p_equipment_id,v_facility,'PENDING') RETURNING * INTO v_row;
  IF (SELECT status FROM public.equipment WHERE id=p_equipment_id)='TRAINING' THEN
    PERFORM pg_catalog.set_config('ihss.equipment_reference_type','HANDOVER',true);
    PERFORM pg_catalog.set_config('ihss.equipment_reference_id',v_row.id::text,true);
    UPDATE public.equipment SET status='HANDOVER',status_reason='Commissioning passed; handover opened' WHERE id=p_equipment_id;
  END IF;
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_handover(
  p_handover_id uuid,p_sttb_object_path text,p_basto_object_path text,p_ba_aspak_object_path text
) RETURNS SETOF public.handovers
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_row public.handovers%ROWTYPE; v_actor uuid := private.current_app_user_id();
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'HANDOVER_COMPLETE_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_row FROM public.handovers WHERE id=p_handover_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'HANDOVER_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_row.status <> 'PENDING' THEN RAISE EXCEPTION 'HANDOVER_ALREADY_COMPLETED' USING ERRCODE='23514'; END IF;
  IF NOT private.latest_verified_functional_test_pass(v_row.equipment_id)
     OR NOT private.latest_verified_training_pass(v_row.equipment_id) THEN
    RAISE EXCEPTION 'HANDOVER_COMMISSIONING_INCOMPLETE' USING ERRCODE='23514';
  END IF;
  IF p_sttb_object_path IS NULL OR p_basto_object_path IS NULL OR p_ba_aspak_object_path IS NULL
     OR (SELECT count(DISTINCT x) FROM unnest(ARRAY[p_sttb_object_path,p_basto_object_path,p_ba_aspak_object_path]) x)<>3 THEN
    RAISE EXCEPTION 'HANDOVER_DOCUMENTS_REQUIRED' USING ERRCODE='23514';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.file_attachments f WHERE f.entity_type='HANDOVER' AND f.entity_id=v_row.id AND f.bucket='handover-docs' AND f.object_path=p_sttb_object_path AND left(f.file_name,6)='STTB__' AND f.mime_type IN ('application/pdf','image/jpeg','image/png') AND f.size_bytes BETWEEN 1 AND 5242880)
     OR NOT EXISTS (SELECT 1 FROM public.file_attachments f WHERE f.entity_type='HANDOVER' AND f.entity_id=v_row.id AND f.bucket='handover-docs' AND f.object_path=p_basto_object_path AND left(f.file_name,7)='BASTO__' AND f.mime_type IN ('application/pdf','image/jpeg','image/png') AND f.size_bytes BETWEEN 1 AND 5242880)
     OR NOT EXISTS (SELECT 1 FROM public.file_attachments f WHERE f.entity_type='HANDOVER' AND f.entity_id=v_row.id AND f.bucket='handover-docs' AND f.object_path=p_ba_aspak_object_path AND left(f.file_name,10)='BA_ASPAK__' AND f.mime_type IN ('application/pdf','image/jpeg','image/png') AND f.size_bytes BETWEEN 1 AND 5242880) THEN
    RAISE EXCEPTION 'HANDOVER_DOCUMENT_EVIDENCE_INVALID' USING ERRCODE='23514';
  END IF;
  UPDATE public.handovers SET status='SELESAI',sttb_object_path=p_sttb_object_path,
    basto_object_path=p_basto_object_path,ba_aspak_object_path=p_ba_aspak_object_path,
    verified_by=v_actor,completed_at=now()
  WHERE id=p_handover_id RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

-- Existing AFTER trigger activates equipment. Make the lifecycle reference
-- explicit and let the transaction roll back if activation cannot complete.
CREATE OR REPLACE FUNCTION public.apply_handover_completion()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_changed integer;
BEGIN
  IF NEW.status='SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    PERFORM pg_catalog.set_config('ihss.equipment_reference_type','HANDOVER',true);
    PERFORM pg_catalog.set_config('ihss.equipment_reference_id',NEW.id::text,true);
    UPDATE public.equipment SET status='ACTIVE',aspak_registered=true,status_reason='Handover completed'
     WHERE id=NEW.equipment_id AND status='HANDOVER';
    GET DIAGNOSTICS v_changed = ROW_COUNT;
    IF v_changed <> 1 THEN RAISE EXCEPTION 'HANDOVER_EQUIPMENT_STATE_MISMATCH' USING ERRCODE='23514'; END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.guard_handover_completion()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF NEW.status='SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    IF NEW.sttb_object_path IS NULL OR NEW.basto_object_path IS NULL OR NEW.ba_aspak_object_path IS NULL OR NEW.verified_by IS NULL
       OR (SELECT count(DISTINCT x) FROM unnest(ARRAY[NEW.sttb_object_path,NEW.basto_object_path,NEW.ba_aspak_object_path]) x)<>3 THEN
      RAISE EXCEPTION 'HANDOVER_DOCUMENTS_REQUIRED' USING ERRCODE='23514';
    END IF;
    IF NOT private.latest_verified_functional_test_pass(NEW.equipment_id)
       OR NOT private.latest_verified_training_pass(NEW.equipment_id) THEN
      RAISE EXCEPTION 'HANDOVER_COMMISSIONING_INCOMPLETE' USING ERRCODE='23514';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM public.file_attachments f WHERE f.entity_type='HANDOVER' AND f.entity_id=NEW.id AND f.bucket='handover-docs' AND f.object_path=NEW.sttb_object_path AND left(f.file_name,6)='STTB__' AND f.mime_type IN ('application/pdf','image/jpeg','image/png') AND f.size_bytes BETWEEN 1 AND 5242880)
       OR NOT EXISTS (SELECT 1 FROM public.file_attachments f WHERE f.entity_type='HANDOVER' AND f.entity_id=NEW.id AND f.bucket='handover-docs' AND f.object_path=NEW.basto_object_path AND left(f.file_name,7)='BASTO__' AND f.mime_type IN ('application/pdf','image/jpeg','image/png') AND f.size_bytes BETWEEN 1 AND 5242880)
       OR NOT EXISTS (SELECT 1 FROM public.file_attachments f WHERE f.entity_type='HANDOVER' AND f.entity_id=NEW.id AND f.bucket='handover-docs' AND f.object_path=NEW.ba_aspak_object_path AND left(f.file_name,10)='BA_ASPAK__' AND f.mime_type IN ('application/pdf','image/jpeg','image/png') AND f.size_bytes BETWEEN 1 AND 5242880) THEN
      RAISE EXCEPTION 'HANDOVER_DOCUMENT_EVIDENCE_INVALID' USING ERRCODE='23514';
    END IF;
    NEW.completed_at := COALESCE(NEW.completed_at,now());
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.record_functional_test(text,uuid,date,public.test_result,text,text,jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.verify_functional_test(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.attach_functional_test_evidence(uuid,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_training(text,uuid,text,date,text,jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_training(uuid,date,public.training_status,text,text,jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.verify_training(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_handover(text,uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.complete_handover(uuid,text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_functional_test(text,uuid,date,public.test_result,text,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.verify_functional_test(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.attach_functional_test_evidence(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_training(text,uuid,text,date,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_training(uuid,date,public.training_status,text,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.verify_training(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_handover(text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_handover(uuid,text,text,text) TO authenticated;

COMMIT;
