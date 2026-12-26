-- Phase 4E-01: synchronous in-app notification fan-out.
-- Email and scheduled reminders remain deferred under OD-06 / OD-09.

CREATE OR REPLACE FUNCTION private.emit_notification(
  p_event_key text,
  p_user_id uuid,
  p_type public.notif_type,
  p_title text,
  p_body text,
  p_reference_id uuid,
  p_reference_type text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF p_user_id IS NULL OR p_event_key IS NULL OR p_event_key = '' THEN
    RETURN;
  END IF;

  INSERT INTO public.notifications (
    user_id, type, title, body, reference_id, reference_type, dedupe_key
  ) VALUES (
    p_user_id,
    p_type,
    left(COALESCE(p_title, ''), 200),
    COALESCE(p_body, ''),
    p_reference_id,
    p_reference_type,
    'notify:' || p_event_key || ':' || p_user_id::text
  )
  ON CONFLICT (dedupe_key) DO NOTHING;
END;
$$;

CREATE OR REPLACE FUNCTION private.guard_notification_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (to_jsonb(NEW) - 'is_read') IS DISTINCT FROM (to_jsonb(OLD) - 'is_read') THEN
    RAISE EXCEPTION 'NOTIFICATION_IMMUTABLE_FIELDS'
      USING ERRCODE = '23514';
  END IF;

  IF OLD.is_read OR NEW.is_read IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'NOTIFICATION_READ_IS_ONE_WAY'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notification_read_guard ON public.notifications;
CREATE TRIGGER trg_notification_read_guard
  BEFORE UPDATE ON public.notifications
  FOR EACH ROW EXECUTE FUNCTION private.guard_notification_update();

CREATE OR REPLACE FUNCTION private.notify_ticket_created()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_user_id uuid;
BEGIN
  FOR v_user_id IN
    SELECT DISTINCT u.id
    FROM public.users u
    JOIN public.roles r ON r.id = u.role_id
    WHERE u.is_active
      AND (
        r.role_name = 'PLATFORM_ADMIN'
        OR (r.role_name = 'FACILITY_ADMIN' AND u.facility_id = NEW.facility_id)
      )
  LOOP
    PERFORM private.emit_notification(
      'ticket.created:' || NEW.id::text,
      v_user_id,
      'TICKET_CREATED'::public.notif_type,
      'Tiket baru / New ticket',
      'Tiket ' || NEW.ticket_number || ' dibuat. / Ticket ' || NEW.ticket_number || ' was created.',
      NEW.id,
      'TICKET'
    );
  END LOOP;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION private.notify_ticket_responded()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_user_id uuid;
BEGIN
  IF NEW.status = 'ON_PROGRESS' AND OLD.status IS DISTINCT FROM NEW.status THEN
    FOR v_user_id IN
      SELECT DISTINCT u.id
      FROM public.users u
      JOIN public.roles r ON r.id = u.role_id
      WHERE u.is_active
        AND (
          (r.role_name = 'FACILITY_ADMIN' AND u.facility_id = NEW.facility_id)
          OR (
            r.role_name = 'FIELD_ENGINEER'
            AND u.id = NEW.assigned_to
            AND EXISTS (
              SELECT 1
              FROM public.engineer_facility_assignments efa
              WHERE efa.user_id = u.id
                AND efa.facility_id = NEW.facility_id
                AND efa.is_active
            )
          )
        )
    LOOP
      PERFORM private.emit_notification(
        'ticket.responded:' || NEW.id::text,
        v_user_id,
        'TICKET_RESPONDED'::public.notif_type,
        'Tiket ditindaklanjuti / Ticket updated',
        'Tiket ' || NEW.ticket_number || ' telah ditindaklanjuti. / Ticket ' || NEW.ticket_number || ' is being handled.',
        NEW.id,
        'TICKET'
      );
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION private.notify_ticket_resolved()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_user_id uuid;
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM NEW.status THEN
    FOR v_user_id IN
      SELECT DISTINCT u.id
      FROM public.users u
      JOIN public.roles r ON r.id = u.role_id
      WHERE u.is_active
        AND (
          r.role_name = 'PLATFORM_ADMIN'
          OR (r.role_name = 'FACILITY_ADMIN' AND u.facility_id = NEW.facility_id)
        )
    LOOP
      PERFORM private.emit_notification(
        'ticket.resolved:' || NEW.id::text,
        v_user_id,
        'TICKET_RESOLVED'::public.notif_type,
        'Tiket selesai / Ticket resolved',
        'Tiket ' || NEW.ticket_number || ' telah diselesaikan. / Ticket ' || NEW.ticket_number || ' was resolved.',
        NEW.id,
        'TICKET'
      );
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION private.notify_delivery_arrived()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_user_id uuid;
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM NEW.status THEN
    FOR v_user_id IN
      SELECT DISTINCT u.id
      FROM public.users u
      JOIN public.roles r ON r.id = u.role_id
      WHERE u.is_active
        AND (
          r.role_name = 'PLATFORM_ADMIN'
          OR (r.role_name = 'FACILITY_ADMIN' AND u.facility_id = NEW.facility_id)
        )
    LOOP
      PERFORM private.emit_notification(
        'delivery.arrived:' || NEW.id::text,
        v_user_id,
        'DELIVERY_ARRIVED'::public.notif_type,
        'Perangkat tiba / Delivery received',
        'Pengiriman ' || NEW.batch_code || ' telah diterima. / Shipment ' || NEW.batch_code || ' was received.',
        NEW.id,
        'DISTRIBUTION'
      );
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION private.notify_handover_completed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_user_id uuid;
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM NEW.status THEN
    FOR v_user_id IN
      SELECT DISTINCT u.id
      FROM public.users u
      JOIN public.roles r ON r.id = u.role_id
      JOIN public.facilities f ON f.id = NEW.facility_id
      JOIN public.regions region ON region.id = f.region_id
      WHERE u.is_active
        AND (
          r.role_name = 'PLATFORM_ADMIN'
          OR (r.role_name = 'FACILITY_ADMIN' AND u.facility_id = NEW.facility_id)
          OR (
            r.role_name = 'DINAS_KESEHATAN'
            AND EXISTS (
              SELECT 1
              FROM public.user_jurisdictions uj
              WHERE uj.user_id = u.id
                AND uj.is_active
                AND (
                  (uj.level = 'CITY' AND uj.region_id = f.region_id)
                  OR (uj.level = 'PROVINCE' AND uj.province_code = region.province_code)
                )
            )
          )
        )
    LOOP
      PERFORM private.emit_notification(
        'handover.completed:' || NEW.id::text,
        v_user_id,
        'HANDOVER_COMPLETE'::public.notif_type,
        'Serah terima selesai / Handover completed',
        'Serah terima perangkat telah diselesaikan. / Equipment handover has been completed.',
        NEW.id,
        'HANDOVER'
      );
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION private.notify_pm_completed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_user_id uuid;
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM NEW.status THEN
    FOR v_user_id IN
      SELECT DISTINCT u.id
      FROM public.users u
      JOIN public.roles r ON r.id = u.role_id
      WHERE u.is_active
        AND (
          r.role_name = 'PLATFORM_ADMIN'
          OR (r.role_name = 'FACILITY_ADMIN' AND u.facility_id = NEW.facility_id)
        )
    LOOP
      PERFORM private.emit_notification(
        'pm.completed:' || NEW.id::text,
        v_user_id,
        'PM_COMPLETED'::public.notif_type,
        'Pemeliharaan selesai / Maintenance completed',
        'Siklus pemeliharaan perangkat telah diselesaikan. / The equipment maintenance cycle was completed.',
        NEW.id,
        'PM'
      );
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_ticket_created ON public.fault_tickets;
CREATE TRIGGER trg_notify_ticket_created
  AFTER INSERT ON public.fault_tickets
  FOR EACH ROW EXECUTE FUNCTION private.notify_ticket_created();

DROP TRIGGER IF EXISTS trg_notify_ticket_responded ON public.fault_tickets;
CREATE TRIGGER trg_notify_ticket_responded
  AFTER UPDATE OF status ON public.fault_tickets
  FOR EACH ROW EXECUTE FUNCTION private.notify_ticket_responded();

DROP TRIGGER IF EXISTS trg_notify_ticket_resolved ON public.fault_tickets;
CREATE TRIGGER trg_notify_ticket_resolved
  AFTER UPDATE OF status ON public.fault_tickets
  FOR EACH ROW EXECUTE FUNCTION private.notify_ticket_resolved();

DROP TRIGGER IF EXISTS trg_notify_delivery_arrived ON public.distributions;
CREATE TRIGGER trg_notify_delivery_arrived
  AFTER UPDATE OF status ON public.distributions
  FOR EACH ROW EXECUTE FUNCTION private.notify_delivery_arrived();

DROP TRIGGER IF EXISTS trg_notify_handover_completed ON public.handovers;
CREATE TRIGGER trg_notify_handover_completed
  AFTER UPDATE OF status ON public.handovers
  FOR EACH ROW EXECUTE FUNCTION private.notify_handover_completed();

DROP TRIGGER IF EXISTS trg_notify_pm_completed ON public.maintenance_schedules;
CREATE TRIGGER trg_notify_pm_completed
  AFTER UPDATE OF status ON public.maintenance_schedules
  FOR EACH ROW EXECUTE FUNCTION private.notify_pm_completed();

REVOKE ALL ON FUNCTION private.emit_notification(text, uuid, public.notif_type, text, text, uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_notification_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.notify_ticket_created() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.notify_ticket_responded() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.notify_ticket_resolved() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.notify_delivery_arrived() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.notify_handover_completed() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.notify_pm_completed() FROM PUBLIC, anon, authenticated;
