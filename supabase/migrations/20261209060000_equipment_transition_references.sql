-- Phase 4B-02: persist optional source references in the same transaction as a
-- status change. The caller cannot write history directly; the existing
-- lifecycle trigger remains the sole history and audit writer.

-- Equipment and attachment visibility must also be denied to inactive users,
-- including Platform Admin and Kemenkes roles whose old Auth JWTs remain valid.
CREATE OR REPLACE FUNCTION private.can_access_equipment(p_equipment_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.is_active_app_user()
    AND EXISTS (
      SELECT 1 FROM public.equipment e
      WHERE e.id = p_equipment_id
        AND (
          private.is_national_scope()
          OR (e.facility_id IS NOT NULL AND private.can_access_facility(e.facility_id))
        )
    );
$$;
REVOKE ALL ON FUNCTION private.can_access_equipment(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.can_access_equipment(uuid) TO authenticated;

-- Equipment writes remain limited to active Platform Admin sessions even
-- when an older Supabase Auth JWT has not yet expired after deactivation.
DROP POLICY IF EXISTS equipment_write ON public.equipment;
CREATE POLICY equipment_write ON public.equipment FOR ALL TO authenticated
  USING (private.is_active_app_user() AND private.is_platform_admin())
  WITH CHECK (private.is_active_app_user() AND private.is_platform_admin());

-- Column-level grants prevent direct Data API writes from bypassing API-owned
-- lifecycle fields. Status changes are available only through the guarded RPC.
REVOKE INSERT, UPDATE ON public.equipment FROM PUBLIC, anon, authenticated;
GRANT INSERT (
  product_code, serial_number, product_name, category_id, facility_id,
  manufacturer, manufacture_date, warranty_expiry, notes
) ON public.equipment TO authenticated;
GRANT UPDATE (
  product_name, manufacturer, manufacture_date, warranty_expiry, category_id, notes
) ON public.equipment TO authenticated;

CREATE OR REPLACE FUNCTION public.validate_equipment_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_reason text := NULLIF(btrim(COALESCE(NEW.status_reason, '')), '');
  v_valid boolean;
  v_actor uuid := private.current_app_user_id();
  v_reference_type text := NULLIF(pg_catalog.current_setting('ihss.equipment_reference_type', true), '');
  v_reference_id_text text := NULLIF(pg_catalog.current_setting('ihss.equipment_reference_id', true), '');
  v_reference_id uuid;
  v_reference_exists boolean := false;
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
      SELECT 1 FROM public.functional_tests f
      WHERE f.equipment_id = OLD.id AND f.test_result = 'LULUS'
    ) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: functional test LULUS is required before FUNCTIONAL_TEST'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.status = 'TRAINING' AND NOT EXISTS (
      SELECT 1 FROM public.functional_tests f
      WHERE f.equipment_id = OLD.id AND f.test_result = 'LULUS' AND f.verified_at IS NOT NULL
    ) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: verified functional test is required before TRAINING'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.status = 'HANDOVER' AND NOT EXISTS (
      SELECT 1 FROM public.trainings t
      WHERE t.equipment_id = OLD.id AND t.status = 'LULUS'
    ) THEN
      RAISE EXCEPTION 'LIFECYCLE_GATE: successful training is required before HANDOVER'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.status = 'ACTIVE' AND OLD.status = 'HANDOVER' AND NOT EXISTS (
      SELECT 1 FROM public.handovers h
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

    IF (v_reference_type IS NULL) <> (v_reference_id_text IS NULL) THEN
      RAISE EXCEPTION 'INVALID_EQUIPMENT_REFERENCE: type and id must be supplied together'
        USING ERRCODE = '23514';
    END IF;

    IF v_reference_type IS NOT NULL THEN
      IF v_reference_type NOT IN ('DISTRIBUTION', 'FUNCTIONAL_TEST', 'TRAINING', 'HANDOVER', 'PM', 'TICKET') THEN
        RAISE EXCEPTION 'INVALID_EQUIPMENT_REFERENCE: unsupported type'
          USING ERRCODE = '23514';
      END IF;
      BEGIN
        v_reference_id := v_reference_id_text::uuid;
      EXCEPTION WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'INVALID_EQUIPMENT_REFERENCE: invalid id'
          USING ERRCODE = '23514';
      END;

      CASE v_reference_type
        WHEN 'DISTRIBUTION' THEN
          SELECT EXISTS (
            SELECT 1 FROM public.distribution_items di
            WHERE di.equipment_id = OLD.id AND di.distribution_id = v_reference_id
          ) INTO v_reference_exists;
        WHEN 'FUNCTIONAL_TEST' THEN
          SELECT EXISTS (
            SELECT 1 FROM public.functional_tests f
            WHERE f.equipment_id = OLD.id AND f.id = v_reference_id
          ) INTO v_reference_exists;
        WHEN 'TRAINING' THEN
          SELECT EXISTS (
            SELECT 1 FROM public.trainings t
            WHERE t.equipment_id = OLD.id AND t.id = v_reference_id
          ) INTO v_reference_exists;
        WHEN 'HANDOVER' THEN
          SELECT EXISTS (
            SELECT 1 FROM public.handovers h
            WHERE h.equipment_id = OLD.id AND h.id = v_reference_id
          ) INTO v_reference_exists;
        WHEN 'PM' THEN
          SELECT EXISTS (
            SELECT 1 FROM public.maintenance_schedules m
            WHERE m.equipment_id = OLD.id AND m.id = v_reference_id
          ) INTO v_reference_exists;
        WHEN 'TICKET' THEN
          SELECT EXISTS (
            SELECT 1 FROM public.fault_tickets t
            WHERE t.equipment_id = OLD.id AND t.id = v_reference_id
          ) INTO v_reference_exists;
      END CASE;

      IF NOT v_reference_exists THEN
        RAISE EXCEPTION 'INVALID_EQUIPMENT_REFERENCE: record does not belong to equipment'
          USING ERRCODE = '23514';
      END IF;
    END IF;

    INSERT INTO public.equipment_status_history (
      equipment_id, changed_by, actor_type, from_status, to_status, reason, reference_type, reference_id
    ) VALUES (
      OLD.id,
      v_actor,
      CASE WHEN v_actor IS NULL THEN 'SYSTEM'::public.actor_type ELSE 'USER'::public.actor_type END,
      OLD.status,
      NEW.status,
      v_reason,
      v_reference_type,
      v_reference_id
    );

    NEW.status_reason := NULL;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.validate_equipment_transition() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.transition_equipment(
  p_equipment_id uuid,
  p_to_status public.equipment_status,
  p_reason text,
  p_expected_updated_at timestamptz,
  p_reference_type text DEFAULT NULL,
  p_reference_id uuid DEFAULT NULL
)
RETURNS SETOF public.equipment
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'EQUIPMENT_TRANSITION_FORBIDDEN'
      USING ERRCODE = '42501';
  END IF;

  IF p_expected_updated_at IS NULL THEN
    RAISE EXCEPTION 'EQUIPMENT_ETAG_REQUIRED'
      USING ERRCODE = '22023';
  END IF;

  IF (p_reference_type IS NULL) <> (p_reference_id IS NULL) THEN
    RAISE EXCEPTION 'INVALID_EQUIPMENT_REFERENCE: type and id must be supplied together'
      USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.set_config('ihss.equipment_reference_type', COALESCE(p_reference_type, ''), true);
  PERFORM pg_catalog.set_config('ihss.equipment_reference_id', COALESCE(p_reference_id::text, ''), true);

  RETURN QUERY
  UPDATE public.equipment e
     SET status = p_to_status,
         status_reason = p_reason
   WHERE e.id = p_equipment_id
     AND e.updated_at = p_expected_updated_at
  RETURNING e.*;
END;
$$;

REVOKE ALL ON FUNCTION public.transition_equipment(uuid, public.equipment_status, text, timestamptz, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.transition_equipment(uuid, public.equipment_status, text, timestamptz, text, uuid) TO authenticated;
