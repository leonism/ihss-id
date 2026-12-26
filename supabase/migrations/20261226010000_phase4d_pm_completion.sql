BEGIN;

-- PM completion evidence is structured and immutable with the completed cycle.
ALTER TABLE public.maintenance_schedules
  ADD COLUMN IF NOT EXISTS checklist jsonb NOT NULL DEFAULT '[]'::jsonb;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.maintenance_schedules'::regclass
      AND conname='pm_checklist_is_array'
  ) THEN
    ALTER TABLE public.maintenance_schedules
      ADD CONSTRAINT pm_checklist_is_array CHECK (jsonb_typeof(checklist)='array');
  END IF;
END;
$$;

-- There can be only one open PM cycle per equipment. Successors are created
-- by complete_pm_cycle after the prior cycle is marked SELESAI.
CREATE UNIQUE INDEX IF NOT EXISTS idx_pm_one_open_schedule_per_equipment
  ON public.maintenance_schedules(equipment_id)
  WHERE status='BELUM_SELESAI';

-- The only application write path is the guarded completion RPC. Seed and
-- trigger-owned successor writes run with the table owner privileges.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.maintenance_schedules FROM anon, authenticated;
DROP POLICY IF EXISTS pm_insert ON public.maintenance_schedules;
DROP POLICY IF EXISTS pm_update ON public.maintenance_schedules;
DROP POLICY IF EXISTS pm_delete ON public.maintenance_schedules;

CREATE OR REPLACE FUNCTION public.complete_pm_cycle()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_interval integer;
  v_equipment public.equipment%ROWTYPE;
BEGIN
  IF NEW.status='SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    SELECT * INTO v_equipment
    FROM public.equipment
    WHERE id=NEW.equipment_id
    FOR UPDATE;

    SELECT ec.maintenance_interval_days INTO v_interval
    FROM public.equipment_categories ec
    WHERE ec.id=v_equipment.category_id;

    IF v_equipment.status='UNDER_MAINTENANCE' THEN
      PERFORM pg_catalog.set_config('ihss.equipment_reference_type','PM',true);
      PERFORM pg_catalog.set_config('ihss.equipment_reference_id',NEW.id::text,true);
    END IF;

    UPDATE public.equipment
    SET last_maintenance_at = NEW.actual_date::timestamp AT TIME ZONE 'Asia/Jakarta',
        maintenance_counter = maintenance_counter + 1,
        status = CASE WHEN status='UNDER_MAINTENANCE'
          THEN 'ACTIVE'::public.equipment_status ELSE status END,
        status_reason = CASE WHEN status='UNDER_MAINTENANCE'
          THEN 'Preventive maintenance completed' ELSE status_reason END
    WHERE id=NEW.equipment_id;

    INSERT INTO public.maintenance_schedules (
      equipment_id, facility_id, maintenance_type, counter, due_date, status
    ) VALUES (
      NEW.equipment_id,
      NEW.facility_id,
      NEW.maintenance_type,
      NEW.counter + 1,
      NEW.actual_date + COALESCE(v_interval,180),
      'BELUM_SELESAI'
    )
    ON CONFLICT (equipment_id,counter) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_maintenance_schedule(
  p_schedule_id uuid,
  p_actual_date date,
  p_proof_file_id uuid,
  p_checklist jsonb,
  p_notes text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor uuid := private.current_app_user_id();
  v_role text := private.current_role_name();
  v_schedule public.maintenance_schedules%ROWTYPE;
  v_equipment public.equipment%ROWTYPE;
  v_file public.file_attachments%ROWTYPE;
  v_auth_user uuid;
  v_previous_date date;
  v_item_count integer;
  v_unique_key_count integer;
  v_completed public.maintenance_schedules%ROWTYPE;
  v_next public.maintenance_schedules%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user()
    OR v_role IS NULL
    OR v_role NOT IN ('PLATFORM_ADMIN','FACILITY_ADMIN','FIELD_ENGINEER')
  THEN
    RAISE EXCEPTION 'PM_COMPLETION_FORBIDDEN' USING ERRCODE='42501';
  END IF;

  IF p_schedule_id IS NULL OR p_actual_date IS NULL OR p_proof_file_id IS NULL
    OR p_checklist IS NULL OR (p_notes IS NOT NULL AND length(btrim(p_notes))>4000)
  THEN
    RAISE EXCEPTION 'PM_COMPLETION_INPUT_INVALID' USING ERRCODE='22023';
  END IF;

  IF jsonb_typeof(p_checklist) IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_checklist) NOT BETWEEN 1 AND 100
  THEN
    RAISE EXCEPTION 'PM_CHECKLIST_INVALID' USING ERRCODE='22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_checklist) AS item(value)
    WHERE jsonb_typeof(item.value) IS DISTINCT FROM 'object'
      OR jsonb_typeof(item.value->'key') IS DISTINCT FROM 'string'
      OR length(btrim(COALESCE(item.value->>'key',''))) NOT BETWEEN 1 AND 64
      OR item.value->>'key' !~ '^[A-Za-z0-9._-]+$'
      OR jsonb_typeof(item.value->'label') IS DISTINCT FROM 'string'
      OR length(btrim(COALESCE(item.value->>'label',''))) NOT BETWEEN 2 AND 250
      OR jsonb_typeof(item.value->'result') IS DISTINCT FROM 'string'
      OR COALESCE(item.value->>'result','') NOT IN ('PASS','FLAGGED','NOT_APPLICABLE')
      OR (item.value ? 'notes' AND jsonb_typeof(item.value->'notes') IS DISTINCT FROM 'string')
      OR (item.value->>'result'='FLAGGED'
        AND length(btrim(COALESCE(item.value->>'notes',''))) NOT BETWEEN 2 AND 2000)
  ) THEN
    RAISE EXCEPTION 'PM_CHECKLIST_INVALID' USING ERRCODE='22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_checklist) AS item(value)
    CROSS JOIN LATERAL jsonb_object_keys(item.value) AS item_key(key)
    WHERE item_key.key NOT IN ('key','label','result','notes')
  ) THEN
    RAISE EXCEPTION 'PM_CHECKLIST_INVALID' USING ERRCODE='22023';
  END IF;

  SELECT count(*), count(DISTINCT item.value->>'key')
  INTO v_item_count,v_unique_key_count
  FROM jsonb_array_elements(p_checklist) AS item(value);
  IF v_item_count<>v_unique_key_count THEN
    RAISE EXCEPTION 'PM_CHECKLIST_DUPLICATE_KEY' USING ERRCODE='22023';
  END IF;

  IF p_actual_date > (now() AT TIME ZONE 'Asia/Jakarta')::date THEN
    RAISE EXCEPTION 'PM_ACTUAL_DATE_FUTURE' USING ERRCODE='23514';
  END IF;

  SELECT * INTO v_schedule
  FROM public.maintenance_schedules
  WHERE id=p_schedule_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'PM_SCHEDULE_NOT_FOUND' USING ERRCODE='P0002';
  END IF;
  IF v_schedule.status<>'BELUM_SELESAI' THEN
    RAISE EXCEPTION 'PM_ALREADY_COMPLETED' USING ERRCODE='23514';
  END IF;
  IF NOT private.can_access_facility(v_schedule.facility_id) THEN
    RAISE EXCEPTION 'PM_COMPLETION_FORBIDDEN' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_equipment
  FROM public.equipment
  WHERE id=v_schedule.equipment_id
  FOR UPDATE;
  IF NOT FOUND OR v_equipment.facility_id IS DISTINCT FROM v_schedule.facility_id THEN
    RAISE EXCEPTION 'PM_EQUIPMENT_NOT_FOUND' USING ERRCODE='P0002';
  END IF;
  IF v_equipment.status NOT IN ('ACTIVE','UNDER_MAINTENANCE') THEN
    RAISE EXCEPTION 'PM_EQUIPMENT_NOT_READY' USING ERRCODE='23514';
  END IF;
  IF v_schedule.counter<>v_equipment.maintenance_counter+1 THEN
    RAISE EXCEPTION 'PM_COUNTER_MISMATCH' USING ERRCODE='23514';
  END IF;

  SELECT max(m.actual_date) INTO v_previous_date
  FROM public.maintenance_schedules m
  WHERE m.equipment_id=v_schedule.equipment_id
    AND m.status='SELESAI'
    AND m.counter<v_schedule.counter;
  IF v_equipment.last_maintenance_at IS NOT NULL THEN
    IF v_previous_date IS NULL
      OR (v_equipment.last_maintenance_at AT TIME ZONE 'Asia/Jakarta')::date>v_previous_date
    THEN
      v_previous_date := (v_equipment.last_maintenance_at AT TIME ZONE 'Asia/Jakarta')::date;
    END IF;
  END IF;
  IF v_previous_date IS NOT NULL AND p_actual_date<v_previous_date THEN
    RAISE EXCEPTION 'PM_ACTUAL_DATE_BEFORE_PREVIOUS' USING ERRCODE='23514';
  END IF;

  SELECT * INTO v_file
  FROM public.file_attachments fa
  WHERE fa.id=p_proof_file_id
    AND fa.entity_type='PM'
    AND fa.entity_id=p_schedule_id
    AND fa.bucket='pm-proofs'
    AND fa.uploaded_by=v_actor
    AND fa.is_current IS TRUE
    AND fa.checksum_sha256 IS NOT NULL
    AND length(fa.checksum_sha256)=64
    AND fa.mime_type IN ('application/pdf','image/jpeg','image/png')
    AND fa.size_bytes BETWEEN 1 AND 5242880;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'PM_PROOF_FILE_INVALID' USING ERRCODE='23514';
  END IF;

  SELECT u.auth_user_id INTO v_auth_user
  FROM public.users u
  WHERE u.id=v_actor;
  IF v_auth_user IS NULL OR NOT EXISTS (
    SELECT 1
    FROM storage.objects so
    WHERE so.bucket_id='pm-proofs'
      AND so.name=v_file.object_path
      AND so.owner_id=v_auth_user::text
      AND so.metadata @> jsonb_build_object('size',v_file.size_bytes,'mimetype',v_file.mime_type)
      AND public.storage_entity_type(v_file.object_path)='PM'
      AND public.storage_entity_id(v_file.object_path)=p_schedule_id
  ) THEN
    RAISE EXCEPTION 'PM_PROOF_FILE_INVALID' USING ERRCODE='23514';
  END IF;

  UPDATE public.maintenance_schedules
  SET status='SELESAI',
      actual_date=p_actual_date,
      proof_doc_object_path=v_file.object_path,
      completed_by=v_actor,
      checklist=p_checklist,
      notes=NULLIF(btrim(COALESCE(p_notes,'')),'')
  WHERE id=p_schedule_id
  RETURNING * INTO v_completed;

  SELECT * INTO v_next
  FROM public.maintenance_schedules
  WHERE equipment_id=v_schedule.equipment_id
    AND counter=v_schedule.counter+1;
  IF NOT FOUND OR v_next.status<>'BELUM_SELESAI' THEN
    RAISE EXCEPTION 'PM_SUCCESSOR_NOT_CREATED' USING ERRCODE='23514';
  END IF;

  RETURN jsonb_build_object(
    'completed',jsonb_build_object(
      'id',v_completed.id,
      'equipment_id',v_completed.equipment_id,
      'facility_id',v_completed.facility_id,
      'maintenance_type',v_completed.maintenance_type,
      'counter',v_completed.counter,
      'due_date',v_completed.due_date,
      'status',v_completed.status,
      'actual_date',v_completed.actual_date,
      'proof_file_id',p_proof_file_id,
      'completed_by',v_completed.completed_by,
      'checklist',v_completed.checklist,
      'notes',v_completed.notes,
      'updated_at',v_completed.updated_at
    ),
    'next_schedule',jsonb_build_object(
      'id',v_next.id,
      'equipment_id',v_next.equipment_id,
      'facility_id',v_next.facility_id,
      'maintenance_type',v_next.maintenance_type,
      'counter',v_next.counter,
      'due_date',v_next.due_date,
      'status',v_next.status,
      'created_at',v_next.created_at
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.complete_pm_cycle() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.complete_maintenance_schedule(uuid,date,uuid,jsonb,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.complete_maintenance_schedule(uuid,date,uuid,jsonb,text) TO authenticated;

COMMENT ON FUNCTION public.complete_maintenance_schedule(uuid,date,uuid,jsonb,text) IS
  'Completes one open PM schedule for an active scoped Platform Admin, Facility Admin or assigned Field Engineer. Requires actor-owned private proof, structured checklist and an atomic successor cycle.';

COMMIT;
