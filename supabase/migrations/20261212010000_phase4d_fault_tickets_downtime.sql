-- Phase 4D-01: guarded fault-ticket workflow and downtime integrity.

CREATE OR REPLACE FUNCTION public.guard_ticket_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_actor uuid := private.current_app_user_id();
  v_seed_mode boolean := v_actor IS NULL
    AND COALESCE(current_setting('role',true),'') NOT IN ('anon','authenticated','authenticator','service_role')
    AND EXISTS (
      SELECT 1 FROM pg_catalog.pg_roles r
      WHERE r.rolname=session_user AND (r.rolsuper OR r.rolbypassrls)
    );
BEGIN
  -- Repository seed/reset operations use a privileged database login and
  -- may insert deterministic fixtures without an end-user JWT. PostgREST
  -- sessions must still resolve to an active app user, even when tests or a
  -- privileged SQL session use SET ROLE to emulate an application role.
  IF v_actor IS NULL AND (
    COALESCE(current_setting('role', true), '') IN ('anon','authenticated','authenticator','service_role')
    OR NOT EXISTS (
      SELECT 1 FROM pg_catalog.pg_roles r
      WHERE r.rolname = session_user AND (r.rolsuper OR r.rolbypassrls)
    )
  ) THEN
    RAISE EXCEPTION 'ACTIVE_USER_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF v_actor IS NOT NULL AND NOT private.is_active_app_user() THEN
    RAISE EXCEPTION 'ACTIVE_USER_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF NEW.status <> 'PENDING' OR NEW.responded_at IS NOT NULL OR NEW.resolved_at IS NOT NULL
     OR NEW.follow_up_action IS NOT NULL OR NEW.follow_up_note IS NOT NULL
     OR NEW.assigned_to IS NOT NULL OR NEW.ba_penyelesaian_object_path IS NOT NULL
     OR (NEW.evidence_object_path IS NOT NULL AND NOT v_seed_mode) THEN
    RAISE EXCEPTION 'TICKET_MUST_START_PENDING' USING ERRCODE='23514';
  END IF;
  IF v_actor IS NOT NULL THEN NEW.reported_by := v_actor; END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.guard_ticket_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_seed_mode boolean := private.current_app_user_id() IS NULL
  AND COALESCE(current_setting('role',true),'') NOT IN ('anon','authenticated','authenticator','service_role')
  AND EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles r
    WHERE r.rolname=session_user AND (r.rolsuper OR r.rolbypassrls)
  );
BEGIN
  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.ticket_number IS DISTINCT FROM OLD.ticket_number
     OR NEW.equipment_id IS DISTINCT FROM OLD.equipment_id
     OR NEW.facility_id IS DISTINCT FROM OLD.facility_id
     OR NEW.reported_by IS DISTINCT FROM OLD.reported_by
     OR NEW.fault_type IS DISTINCT FROM OLD.fault_type
     OR NEW.description IS DISTINCT FROM OLD.description
     OR NEW.admin_name IS DISTINCT FROM OLD.admin_name
     OR NEW.admin_phone IS DISTINCT FROM OLD.admin_phone
     OR NEW.sla_deadline IS DISTINCT FROM OLD.sla_deadline
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'TICKET_IMMUTABLE_FIELDS' USING ERRCODE='23514';
  END IF;

  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NOT ((OLD.status='PENDING' AND NEW.status='ON_PROGRESS')
      OR (OLD.status='ON_PROGRESS' AND NEW.status='SELESAI')) THEN
      RAISE EXCEPTION 'INVALID_TICKET_TRANSITION: % -> %', OLD.status, NEW.status USING ERRCODE='23514';
    END IF;
    IF NEW.evidence_object_path IS DISTINCT FROM OLD.evidence_object_path THEN
      RAISE EXCEPTION 'TICKET_EVIDENCE_MUST_BE_ATTACHED_SEPARATELY' USING ERRCODE='23514';
    END IF;
    IF NEW.status='ON_PROGRESS' THEN
      IF NEW.follow_up_action IS NULL THEN
        RAISE EXCEPTION 'TICKET_FOLLOWUP_REQUIRED' USING ERRCODE='23514';
      END IF;
      IF OLD.fault_type='OTHER' AND OLD.evidence_object_path IS NULL THEN
        RAISE EXCEPTION 'TICKET_EVIDENCE_REQUIRED' USING ERRCODE='23514';
      END IF;
      IF NEW.ba_penyelesaian_object_path IS DISTINCT FROM OLD.ba_penyelesaian_object_path
         OR NEW.resolved_at IS DISTINCT FROM OLD.resolved_at THEN
        RAISE EXCEPTION 'TICKET_INVALID_PROGRESS_PAYLOAD' USING ERRCODE='23514';
      END IF;
      IF NEW.assigned_to IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.users u WHERE u.id=NEW.assigned_to AND u.is_active=true
      ) THEN
        RAISE EXCEPTION 'TICKET_ASSIGNEE_INACTIVE' USING ERRCODE='23514';
      END IF;
      NEW.responded_at := COALESCE(OLD.responded_at, now());
    ELSE
      IF NEW.ba_penyelesaian_object_path IS NULL OR (NOT EXISTS (
        SELECT 1 FROM public.file_attachments f
        WHERE f.entity_type='TICKET' AND f.entity_id=OLD.id
          AND f.bucket='service-reports'
          AND f.object_path=NEW.ba_penyelesaian_object_path
          AND f.mime_type IN ('application/pdf','image/jpeg','image/png')
          AND f.size_bytes BETWEEN 1 AND 5242880
      ) AND NOT v_seed_mode) THEN
        RAISE EXCEPTION 'TICKET_CLOSURE_REQUIRES_BA_PENYELESAIAN' USING ERRCODE='23514';
      END IF;
      IF NEW.follow_up_action IS DISTINCT FROM OLD.follow_up_action
         OR NEW.assigned_to IS DISTINCT FROM OLD.assigned_to
         OR NEW.responded_at IS DISTINCT FROM OLD.responded_at THEN
        RAISE EXCEPTION 'TICKET_INVALID_RESOLUTION_PAYLOAD' USING ERRCODE='23514';
      END IF;
      NEW.resolved_at := COALESCE(OLD.resolved_at, now());
    END IF;
  ELSE
    IF NEW.evidence_object_path IS DISTINCT FROM OLD.evidence_object_path THEN
      IF current_setting('ihss.ticket_evidence_attach',true) IS DISTINCT FROM 'true'
         OR OLD.evidence_object_path IS NOT NULL
         OR NEW.evidence_object_path IS NULL
         OR NOT EXISTS (
           SELECT 1 FROM public.file_attachments f
           WHERE f.entity_type='TICKET' AND f.entity_id=OLD.id
             AND f.bucket='evidence' AND f.object_path=NEW.evidence_object_path
             AND f.mime_type IN ('application/pdf','image/jpeg','image/png')
             AND f.size_bytes BETWEEN 1 AND 5242880
         ) THEN
        RAISE EXCEPTION 'TICKET_EVIDENCE_ATTACHMENT_INVALID' USING ERRCODE='23514';
      END IF;
    ELSE
      RAISE EXCEPTION 'TICKET_UPDATE_NOT_ALLOWED' USING ERRCODE='23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_fault_ticket(
  p_equipment_id uuid,
  p_facility_id uuid,
  p_fault_type text,
  p_description text,
  p_admin_name text,
  p_admin_phone text
)
RETURNS SETOF public.fault_tickets
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor uuid := private.current_app_user_id();
  v_equipment public.equipment%ROWTYPE;
  v_row public.fault_tickets%ROWTYPE;
  v_phone text := regexp_replace(COALESCE(p_admin_phone,''),'[^0-9]','','g');
BEGIN
  IF NOT private.is_active_app_user() OR v_actor IS NULL
     OR private.current_role_name() NOT IN ('PLATFORM_ADMIN','FACILITY_ADMIN') THEN
    RAISE EXCEPTION 'TICKET_CREATE_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  IF p_equipment_id IS NULL OR p_facility_id IS NULL OR p_fault_type IS NULL
     OR p_fault_type NOT IN ('HARDWARE','SOFTWARE','POWER_BATTERY','OTHER')
     OR length(btrim(COALESCE(p_description,''))) NOT BETWEEN 10 AND 2000
     OR length(btrim(COALESCE(p_admin_name,''))) NOT BETWEEN 1 AND 200
     OR length(v_phone) NOT BETWEEN 8 AND 20 THEN
    RAISE EXCEPTION 'TICKET_VALIDATION_ERROR' USING ERRCODE='22023';
  END IF;
  IF NOT private.can_access_facility(p_facility_id) THEN
    RAISE EXCEPTION 'TICKET_FACILITY_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_equipment FROM public.equipment WHERE id=p_equipment_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'TICKET_EQUIPMENT_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_equipment.facility_id IS DISTINCT FROM p_facility_id THEN
    RAISE EXCEPTION 'TICKET_EQUIPMENT_FACILITY_MISMATCH' USING ERRCODE='23514';
  END IF;
  IF v_equipment.status='DECOMMISSIONED' THEN
    RAISE EXCEPTION 'TICKET_EQUIPMENT_DECOMMISSIONED' USING ERRCODE='23514';
  END IF;

  INSERT INTO public.fault_tickets(
    equipment_id,facility_id,reported_by,fault_type,description,admin_name,admin_phone,status
  ) VALUES (
    p_equipment_id,p_facility_id,v_actor,p_fault_type::public.ticket_fault,
    btrim(p_description),btrim(p_admin_name),v_phone,'PENDING'
  ) RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.attach_ticket_evidence(p_ticket_id uuid,p_object_path text)
RETURNS SETOF public.fault_tickets
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_row public.fault_tickets%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user()
     OR private.current_role_name() NOT IN ('PLATFORM_ADMIN','FACILITY_ADMIN')
     OR NOT private.can_view_ticket(p_ticket_id) THEN
    RAISE EXCEPTION 'TICKET_EVIDENCE_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_row FROM public.fault_tickets WHERE id=p_ticket_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'TICKET_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_row.status<>'PENDING' OR v_row.evidence_object_path IS NOT NULL THEN
    RAISE EXCEPTION 'TICKET_EVIDENCE_NOT_ATTACHABLE' USING ERRCODE='23514';
  END IF;
  IF p_object_path IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.file_attachments f
    WHERE f.entity_type='TICKET' AND f.entity_id=p_ticket_id
      AND f.bucket='evidence' AND f.object_path=p_object_path
      AND f.mime_type IN ('application/pdf','image/jpeg','image/png')
      AND f.size_bytes BETWEEN 1 AND 5242880
  ) THEN
    RAISE EXCEPTION 'TICKET_EVIDENCE_NOT_REGISTERED' USING ERRCODE='23514';
  END IF;
  PERFORM set_config('ihss.ticket_evidence_attach','true',true);
  UPDATE public.fault_tickets SET evidence_object_path=p_object_path WHERE id=p_ticket_id
  RETURNING * INTO v_row;
  PERFORM set_config('ihss.ticket_evidence_attach','',true);
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.post_ticket_message(
  p_ticket_id uuid,p_message text,p_attachment_object_path text DEFAULT NULL
)
RETURNS SETOF public.ticket_messages
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_actor uuid := private.current_app_user_id(); v_status public.ticket_status; v_row public.ticket_messages%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user() OR v_actor IS NULL
     OR private.current_role_name() NOT IN ('PLATFORM_ADMIN','FACILITY_ADMIN')
     OR NOT private.can_view_ticket(p_ticket_id) THEN
    RAISE EXCEPTION 'TICKET_MESSAGE_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  IF length(btrim(COALESCE(p_message,''))) NOT BETWEEN 1 AND 4000 THEN
    RAISE EXCEPTION 'TICKET_MESSAGE_INVALID' USING ERRCODE='22023';
  END IF;
  SELECT status INTO v_status FROM public.fault_tickets WHERE id=p_ticket_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'TICKET_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_status='SELESAI' THEN RAISE EXCEPTION 'TICKET_ALREADY_RESOLVED' USING ERRCODE='23514'; END IF;
  IF p_attachment_object_path IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.file_attachments f
    WHERE f.entity_type='TICKET' AND f.entity_id=p_ticket_id
      AND f.bucket='evidence' AND f.object_path=p_attachment_object_path
      AND f.mime_type IN ('application/pdf','image/jpeg','image/png')
      AND f.size_bytes BETWEEN 1 AND 5242880
  ) THEN
    RAISE EXCEPTION 'TICKET_MESSAGE_ATTACHMENT_NOT_REGISTERED' USING ERRCODE='23514';
  END IF;
  INSERT INTO public.ticket_messages(ticket_id,sender_id,message,attachment_object_path)
  VALUES(p_ticket_id,v_actor,btrim(p_message),p_attachment_object_path)
  RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.progress_fault_ticket(
  p_ticket_id uuid,p_follow_up_action text,p_follow_up_note text DEFAULT NULL,p_assigned_to uuid DEFAULT NULL
)
RETURNS SETOF public.fault_tickets
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_row public.fault_tickets%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'TICKET_PROGRESS_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  IF p_follow_up_action IS NULL OR p_follow_up_action NOT IN ('SERVICE','RETURN','DISKUSI') THEN
    RAISE EXCEPTION 'TICKET_FOLLOWUP_REQUIRED' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_row FROM public.fault_tickets WHERE id=p_ticket_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'TICKET_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_row.status<>'PENDING' THEN RAISE EXCEPTION 'INVALID_TICKET_TRANSITION' USING ERRCODE='23514'; END IF;
  IF v_row.fault_type='OTHER' AND v_row.evidence_object_path IS NULL THEN
    RAISE EXCEPTION 'TICKET_EVIDENCE_REQUIRED' USING ERRCODE='23514';
  END IF;
  UPDATE public.fault_tickets
  SET status='ON_PROGRESS',follow_up_action=p_follow_up_action::public.followup_action,
      follow_up_note=p_follow_up_note,assigned_to=p_assigned_to
  WHERE id=p_ticket_id
  RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.resolve_fault_ticket(
  p_ticket_id uuid,p_ba_object_path text,p_follow_up_note text DEFAULT NULL
)
RETURNS SETOF public.fault_tickets
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_row public.fault_tickets%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'TICKET_RESOLVE_FORBIDDEN' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_row FROM public.fault_tickets WHERE id=p_ticket_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'TICKET_NOT_FOUND' USING ERRCODE='P0002'; END IF;
  IF v_row.status<>'ON_PROGRESS' THEN RAISE EXCEPTION 'INVALID_TICKET_TRANSITION' USING ERRCODE='23514'; END IF;
  IF p_ba_object_path IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.file_attachments f
    WHERE f.entity_type='TICKET' AND f.entity_id=p_ticket_id
      AND f.bucket='service-reports' AND f.object_path=p_ba_object_path
      AND f.mime_type IN ('application/pdf','image/jpeg','image/png')
      AND f.size_bytes BETWEEN 1 AND 5242880
  ) THEN
    RAISE EXCEPTION 'TICKET_CLOSURE_REQUIRES_BA_PENYELESAIAN' USING ERRCODE='23514';
  END IF;
  UPDATE public.fault_tickets
  SET status='SELESAI',ba_penyelesaian_object_path=p_ba_object_path,
      follow_up_note=COALESCE(p_follow_up_note,follow_up_note)
  WHERE id=p_ticket_id
  RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

-- Keep downtime open while any other ticket for the same equipment remains open.
CREATE OR REPLACE FUNCTION public.open_ticket_downtime()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_equipment_status public.equipment_status;
BEGIN
  IF NEW.status='ON_PROGRESS' AND OLD.status='PENDING' THEN
    -- Serialize competing ticket progressions for the same asset.
    SELECT status INTO v_equipment_status
    FROM public.equipment
    WHERE id=NEW.equipment_id
    FOR UPDATE;

    INSERT INTO public.downtime_records (
      equipment_id,facility_id,ticket_id,status,problem_type,
      follow_up_action,follow_up_note,trigger_type
    ) VALUES (
      NEW.equipment_id,NEW.facility_id,NEW.id,'ON_PROGRESS',
      NEW.fault_type::text,NEW.follow_up_action::text,NEW.follow_up_note,'MANUAL'
    ) ON CONFLICT DO NOTHING;

    IF v_equipment_status='ACTIVE' THEN
      PERFORM pg_catalog.set_config('ihss.equipment_reference_type','TICKET',true);
      PERFORM pg_catalog.set_config('ihss.equipment_reference_id',NEW.id::text,true);
      UPDATE public.equipment
      SET status='DOWNTIME',
          status_reason='Fault follow-up assigned for ticket '||NEW.ticket_number
      WHERE id=NEW.equipment_id AND status='ACTIVE';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.close_ticket_downtime()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_unresolved integer;
BEGIN
  IF NEW.status='SELESAI' AND OLD.status='ON_PROGRESS' THEN
    -- Serialize resolutions for the same asset before checking other tickets.
    PERFORM 1 FROM public.equipment WHERE id=NEW.equipment_id FOR UPDATE;

    SELECT count(*) INTO v_unresolved
    FROM public.fault_tickets t
    WHERE t.equipment_id=NEW.equipment_id
      AND t.id<>NEW.id
      AND t.status IN ('PENDING','ON_PROGRESS');

    -- A shared outage remains open until every ticket for this equipment is
    -- resolved. Do not close the downtime row for the first resolved ticket.
    IF v_unresolved=0 THEN
      UPDATE public.downtime_records
      SET status='RESOLVED',
          resolve_date=CURRENT_DATE,
          resolved_hours=ROUND(EXTRACT(EPOCH FROM (now()-created_at))/3600.0,2)
      WHERE equipment_id=NEW.equipment_id AND status='ON_PROGRESS';

      IF NOT EXISTS (
        SELECT 1 FROM public.downtime_records d
        WHERE d.equipment_id=NEW.equipment_id AND d.status='ON_PROGRESS'
      ) THEN
        PERFORM pg_catalog.set_config('ihss.equipment_reference_type','TICKET',true);
        PERFORM pg_catalog.set_config('ihss.equipment_reference_id',NEW.id::text,true);
        UPDATE public.equipment
        SET status='ACTIVE',status_reason='All fault tickets resolved'
        WHERE id=NEW.equipment_id AND status='DOWNTIME';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE INSERT, UPDATE, DELETE ON public.fault_tickets, public.ticket_messages FROM authenticated;
GRANT SELECT ON public.fault_tickets, public.ticket_messages, public.downtime_records TO authenticated;

REVOKE ALL ON FUNCTION public.create_fault_ticket(uuid,uuid,text,text,text,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.attach_ticket_evidence(uuid,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.post_ticket_message(uuid,text,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.progress_fault_ticket(uuid,text,text,uuid) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.resolve_fault_ticket(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.create_fault_ticket(uuid,uuid,text,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.attach_ticket_evidence(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.post_ticket_message(uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.progress_fault_ticket(uuid,text,text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_fault_ticket(uuid,text,text) TO authenticated;

REVOKE ALL ON FUNCTION public.guard_ticket_insert() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.guard_ticket_update() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.close_ticket_downtime() FROM PUBLIC,anon,authenticated;
