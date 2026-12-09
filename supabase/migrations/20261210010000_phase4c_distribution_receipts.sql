-- Phase 4C-01: secure distribution, receipt, and evidence workflow.
-- All writes remain inside explicit database RPCs. No hosted environment is touched.
BEGIN;

CREATE OR REPLACE FUNCTION private.can_access_equipment(p_equipment_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT private.is_active_app_user()
    AND EXISTS (
      SELECT 1 FROM public.equipment e
       WHERE e.id = p_equipment_id
         AND (
           private.is_national_scope()
           OR (e.facility_id IS NOT NULL AND private.can_access_facility(e.facility_id))
           OR EXISTS (
             SELECT 1 FROM public.distribution_items di
             JOIN public.distributions d ON d.id = di.distribution_id
              WHERE di.equipment_id = e.id
                AND d.status = 'ON_DELIVERY'
                AND private.can_access_facility(d.facility_id)
           )
         )
    );
$$;
REVOKE ALL ON FUNCTION private.can_access_equipment(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.can_access_equipment(uuid) TO authenticated;

REVOKE INSERT, UPDATE, DELETE ON public.distributions FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.distribution_items FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.distributions, public.distribution_items TO authenticated;

DROP POLICY IF EXISTS distributions_update ON public.distributions;
CREATE POLICY distributions_update ON public.distributions FOR UPDATE TO authenticated
  USING (private.is_active_app_user() AND private.is_platform_admin())
  WITH CHECK (private.is_active_app_user() AND private.is_platform_admin());

DROP POLICY IF EXISTS distribution_items_write ON public.distribution_items;
CREATE POLICY distribution_items_write ON public.distribution_items FOR ALL TO authenticated
  USING (private.is_active_app_user() AND private.is_platform_admin())
  WITH CHECK (private.is_active_app_user() AND private.is_platform_admin());

-- Storage ownership uses owner_id (owner is deprecated). Entity path segments
-- must match the bucket's entity type so RLS and metadata scope agree.
DROP POLICY IF EXISTS storage_insert ON storage.objects;
CREATE POLICY storage_insert ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id IN ('evidence', 'pm-proofs', 'handover-docs', 'qr-codes', 'training-docs', 'service-reports', 'distribution-receipts', 'uji-fungsi-docs')
    AND private.is_active_app_user()
    AND public.storage_entity_id(name) IS NOT NULL
    AND public.storage_bucket_type_ok(bucket_id, public.storage_entity_type(name))
    AND private.can_access_attachment(
      public.storage_entity_type(name),
      public.storage_entity_id(name)
    )
    AND owner_id = (SELECT auth.uid()::text)
    AND CASE
      WHEN (metadata ->> 'size') ~ '^[0-9]+

DROP POLICY IF EXISTS file_attachments_insert ON public.file_attachments;
CREATE POLICY file_attachments_insert ON public.file_attachments FOR INSERT TO authenticated
  WITH CHECK (
    uploaded_by = private.current_app_user_id()
    AND private.can_access_attachment(entity_type, entity_id)
    AND CASE entity_type
      WHEN 'EQUIPMENT' THEN bucket = 'qr-codes'
      WHEN 'TICKET' THEN bucket IN ('evidence', 'service-reports')
      WHEN 'PM' THEN bucket = 'pm-proofs'
      WHEN 'HANDOVER' THEN bucket = 'handover-docs'
      WHEN 'DISTRIBUTION' THEN bucket = 'distribution-receipts'
      WHEN 'TRAINING' THEN bucket = 'training-docs'
      WHEN 'UJI_FUNGSI' THEN bucket = 'uji-fungsi-docs'
      ELSE false
    END
    AND EXISTS (
      SELECT 1 FROM storage.objects so
       WHERE so.bucket_id = file_attachments.bucket
         AND so.name = file_attachments.object_path
         AND so.owner_id = (SELECT auth.uid()::text)
         AND file_attachments.size_bytes BETWEEN 1 AND 5242880
         AND so.metadata @> jsonb_build_object('size', file_attachments.size_bytes, 'mimetype', file_attachments.mime_type)
         AND public.storage_entity_type(file_attachments.object_path) = file_attachments.entity_type
         AND public.storage_entity_id(file_attachments.object_path) = file_attachments.entity_id
    )
  );

CREATE OR REPLACE FUNCTION public.guard_distribution_receipt()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    IF NEW.actual_delivery_date IS NULL
      OR NEW.receiver_name IS NULL OR btrim(NEW.receiver_name) = ''
      OR NEW.receiver_jabatan IS NULL OR btrim(NEW.receiver_jabatan) = ''
      OR NEW.receiver_phone IS NULL OR btrim(NEW.receiver_phone) = ''
      OR NEW.receipt_object_path IS NULL OR btrim(NEW.receipt_object_path) = ''
      OR NOT EXISTS (
        SELECT 1 FROM public.file_attachments fa
         WHERE fa.entity_type = 'DISTRIBUTION'
           AND fa.entity_id = NEW.id
           AND fa.bucket = 'distribution-receipts'
           AND fa.object_path = NEW.receipt_object_path
           AND fa.mime_type IN ('application/pdf', 'image/jpeg', 'image/png')
           AND fa.size_bytes BETWEEN 1 AND 5242880
      )
    THEN
      RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_INCOMPLETE' USING ERRCODE = '23514';
    END IF;
    IF NEW.receiver_email IS NOT NULL
      AND NEW.receiver_email !~* '^[A-Z0-9.!#$%&''*+/=?^_{|}~-]+@[A-Z0-9-]+(\.[A-Z0-9-]+)+$'
    THEN
      RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_EMAIL_INVALID' USING ERRCODE = '23514';
    END IF;
    IF NEW.actual_delivery_date < NEW.dispatch_date THEN
      RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_DATE_INVALID' USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.apply_distribution_receipt()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_expected integer;
  v_changed integer;
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    PERFORM pg_catalog.set_config('ihss.equipment_reference_type', 'DISTRIBUTION', true);
    PERFORM pg_catalog.set_config('ihss.equipment_reference_id', NEW.id::text, true);
    SELECT count(*)::integer INTO v_expected
      FROM public.distribution_items di WHERE di.distribution_id = NEW.id;

    UPDATE public.equipment e
       SET facility_id = NEW.facility_id,
           status = 'DELIVERED',
           status_reason = 'Delivery receipt confirmed for batch ' || NEW.batch_code
      FROM public.distribution_items di
     WHERE di.distribution_id = NEW.id
       AND e.id = di.equipment_id
       AND e.status = 'ON_DELIVERY';

    GET DIAGNOSTICS v_changed = ROW_COUNT;
    IF v_expected = 0 OR v_changed <> v_expected THEN
      RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_EQUIPMENT_STATE_MISMATCH' USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_distribution_receipt() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.apply_distribution_receipt() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.create_distribution(
  p_batch_code text,
  p_resi_number text,
  p_carrier text,
  p_facility_id uuid,
  p_dispatch_date date,
  p_estimated_delivery_date date,
  p_equipment_ids uuid[]
)
RETURNS SETOF public.distributions
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_actor uuid := private.current_app_user_id();
  v_created public.distributions%ROWTYPE;
  v_expected integer;
  v_found integer;
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'DISTRIBUTION_CREATE_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF p_batch_code IS NULL OR length(btrim(p_batch_code)) NOT BETWEEN 2 AND 50
    OR p_batch_code !~ '^[A-Za-z0-9][A-Za-z0-9._/-]*$'
    OR p_resi_number IS NULL OR length(btrim(p_resi_number)) NOT BETWEEN 1 AND 100
    OR p_facility_id IS NULL OR p_dispatch_date IS NULL
    OR p_dispatch_date > CURRENT_DATE
    OR (p_estimated_delivery_date IS NOT NULL AND p_estimated_delivery_date < p_dispatch_date)
    OR p_equipment_ids IS NULL
    OR cardinality(p_equipment_ids) NOT BETWEEN 1 AND 100
  THEN
    RAISE EXCEPTION 'DISTRIBUTION_INPUT_INVALID' USING ERRCODE = '22023';
  END IF;

  SELECT count(DISTINCT x)::integer INTO v_expected FROM unnest(p_equipment_ids) AS x;
  IF v_expected <> cardinality(p_equipment_ids) OR EXISTS (
    SELECT 1 FROM unnest(p_equipment_ids) AS x WHERE x IS NULL
  ) THEN
    RAISE EXCEPTION 'DISTRIBUTION_EQUIPMENT_IDS_INVALID' USING ERRCODE = '22023';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.facilities f WHERE f.id = p_facility_id AND f.is_active
  ) THEN
    RAISE EXCEPTION 'DISTRIBUTION_FACILITY_INVALID' USING ERRCODE = '23503';
  END IF;

  PERFORM 1 FROM public.equipment e
   WHERE e.id = ANY(p_equipment_ids) ORDER BY e.id FOR UPDATE;
  GET DIAGNOSTICS v_found = ROW_COUNT;
  IF v_found <> v_expected THEN
    RAISE EXCEPTION 'DISTRIBUTION_EQUIPMENT_NOT_FOUND' USING ERRCODE = '23503';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.equipment e
     WHERE e.id = ANY(p_equipment_ids)
       AND (e.status <> 'PENDING_DELIVERY'
         OR (e.facility_id IS NOT NULL AND e.facility_id <> p_facility_id))
  ) THEN
    RAISE EXCEPTION 'DISTRIBUTION_EQUIPMENT_NOT_ELIGIBLE' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.distributions (
    batch_code, resi_number, carrier, facility_id, dispatch_date,
    estimated_delivery_date, status, created_by
  ) VALUES (
    btrim(p_batch_code), btrim(p_resi_number),
    NULLIF(btrim(COALESCE(p_carrier, '')), ''),
    p_facility_id, p_dispatch_date, p_estimated_delivery_date, 'ON_DELIVERY', v_actor
  ) RETURNING * INTO v_created;

  INSERT INTO public.distribution_items (distribution_id, equipment_id)
  SELECT v_created.id, x FROM unnest(p_equipment_ids) AS x;

  PERFORM pg_catalog.set_config('ihss.equipment_reference_type', 'DISTRIBUTION', true);
  PERFORM pg_catalog.set_config('ihss.equipment_reference_id', v_created.id::text, true);
  UPDATE public.equipment e
     SET status = 'ON_DELIVERY',
         status_reason = 'Dispatched in batch ' || v_created.batch_code
   WHERE e.id = ANY(p_equipment_ids) AND e.status = 'PENDING_DELIVERY';
  GET DIAGNOSTICS v_found = ROW_COUNT;
  IF v_found <> v_expected THEN
    RAISE EXCEPTION 'DISTRIBUTION_EQUIPMENT_STATE_MISMATCH' USING ERRCODE = '23514';
  END IF;

  RETURN NEXT v_created;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_distribution_metadata(
  p_distribution_id uuid,
  p_expected_updated_at timestamptz,
  p_resi_number text,
  p_carrier text,
  p_estimated_delivery_date date
)
RETURNS SETOF public.distributions
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_row public.distributions%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'DISTRIBUTION_UPDATE_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF p_distribution_id IS NULL OR p_expected_updated_at IS NULL
    OR p_resi_number IS NULL OR length(btrim(p_resi_number)) NOT BETWEEN 1 AND 100
    OR (p_carrier IS NOT NULL AND length(btrim(p_carrier)) > 100)
  THEN
    RAISE EXCEPTION 'DISTRIBUTION_UPDATE_INVALID' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM public.distributions d
   WHERE d.id = p_distribution_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'DISTRIBUTION_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF v_row.status <> 'ON_DELIVERY' THEN
    RAISE EXCEPTION 'DISTRIBUTION_NOT_EDITABLE' USING ERRCODE = '23514';
  END IF;
  IF v_row.updated_at <> p_expected_updated_at THEN
    RAISE EXCEPTION 'DISTRIBUTION_STALE' USING ERRCODE = '40001';
  END IF;
  IF p_estimated_delivery_date IS NOT NULL AND p_estimated_delivery_date < v_row.dispatch_date THEN
    RAISE EXCEPTION 'DISTRIBUTION_ESTIMATED_DATE_INVALID' USING ERRCODE = '23514';
  END IF;
  UPDATE public.distributions d
     SET resi_number = btrim(p_resi_number),
         carrier = NULLIF(btrim(COALESCE(p_carrier, '')), ''),
         estimated_delivery_date = p_estimated_delivery_date
   WHERE d.id = p_distribution_id
  RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.confirm_distribution_receipt(
  p_distribution_id uuid,
  p_actual_delivery_date date,
  p_receiver_name text,
  p_receiver_jabatan text,
  p_receiver_phone text,
  p_receiver_email text,
  p_receiver_notes text,
  p_receipt_file_id uuid,
  p_expected_updated_at timestamptz DEFAULT NULL
)
RETURNS SETOF public.distributions
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_actor uuid := private.current_app_user_id();
  v_role text := private.current_role_name();
  v_row public.distributions%ROWTYPE;
  v_file public.file_attachments%ROWTYPE;
  v_auth_user uuid;
BEGIN
  IF NOT private.is_active_app_user()
    OR v_role NOT IN ('FACILITY_ADMIN', 'PLATFORM_ADMIN')
  THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF p_distribution_id IS NULL OR p_actual_delivery_date IS NULL
    OR p_receiver_name IS NULL OR length(btrim(p_receiver_name)) NOT BETWEEN 2 AND 200
    OR p_receiver_jabatan IS NULL OR length(btrim(p_receiver_jabatan)) NOT BETWEEN 2 AND 100
    OR p_receiver_phone IS NULL OR length(btrim(p_receiver_phone)) NOT BETWEEN 6 AND 20
    OR p_receipt_file_id IS NULL
    OR (p_receiver_email IS NOT NULL AND length(btrim(p_receiver_email)) > 200)
    OR (p_receiver_notes IS NOT NULL AND length(p_receiver_notes) > 2000)
  THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_INPUT_INVALID' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_row FROM public.distributions d
   WHERE d.id = p_distribution_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'DISTRIBUTION_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_role = 'FACILITY_ADMIN' AND v_row.facility_id <> private.current_facility_id() THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF v_row.status <> 'ON_DELIVERY' THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_ALREADY_CONFIRMED' USING ERRCODE = '23514';
  END IF;
  IF p_expected_updated_at IS NOT NULL AND v_row.updated_at <> p_expected_updated_at THEN
    RAISE EXCEPTION 'DISTRIBUTION_STALE' USING ERRCODE = '40001';
  END IF;
  IF p_actual_delivery_date < v_row.dispatch_date THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_DATE_INVALID' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO v_file FROM public.file_attachments fa
   WHERE fa.id = p_receipt_file_id
     AND fa.entity_type = 'DISTRIBUTION'
     AND fa.entity_id = p_distribution_id
     AND fa.bucket = 'distribution-receipts'
     AND fa.uploaded_by = v_actor
     AND fa.mime_type IN ('application/pdf', 'image/jpeg', 'image/png')
     AND fa.size_bytes BETWEEN 1 AND 5242880;
  SELECT u.auth_user_id INTO v_auth_user FROM public.users u WHERE u.id = v_actor;
  IF NOT FOUND OR NOT EXISTS (
    SELECT 1 FROM storage.objects so
     WHERE so.bucket_id = 'distribution-receipts'
       AND so.name = v_file.object_path
       AND so.owner_id = v_auth_user::text
       AND so.metadata @> jsonb_build_object('size', v_file.size_bytes, 'mimetype', v_file.mime_type)
       AND public.storage_entity_type(v_file.object_path) = 'DISTRIBUTION'
       AND public.storage_entity_id(v_file.object_path) = p_distribution_id
  ) THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_FILE_INVALID' USING ERRCODE = '23514';
  END IF;

  UPDATE public.distributions d
     SET actual_delivery_date = p_actual_delivery_date,
         receiver_name = btrim(p_receiver_name),
         receiver_jabatan = btrim(p_receiver_jabatan),
         receiver_phone = btrim(p_receiver_phone),
         receiver_email = NULLIF(btrim(COALESCE(p_receiver_email, '')), ''),
         receiver_notes = NULLIF(btrim(COALESCE(p_receiver_notes, '')), ''),
         receipt_object_path = v_file.object_path,
         status = 'SELESAI'
   WHERE d.id = p_distribution_id
  RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

REVOKE ALL ON FUNCTION public.create_distribution(text, text, text, uuid, date, date, uuid[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_distribution_metadata(uuid, timestamptz, text, text, date) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.confirm_distribution_receipt(uuid, date, text, text, text, text, text, uuid, timestamptz) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_distribution(text, text, text, uuid, date, date, uuid[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_distribution_metadata(uuid, timestamptz, text, text, date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_distribution_receipt(uuid, date, text, text, text, text, text, uuid, timestamptz) TO authenticated;

COMMENT ON FUNCTION public.create_distribution(text, text, text, uuid, date, date, uuid[]) IS
  'Active Platform Admin only. Creates a dispatch batch, links eligible equipment and advances PENDING_DELIVERY to ON_DELIVERY with distribution references atomically.';
COMMENT ON FUNCTION public.confirm_distribution_receipt(uuid, date, text, text, text, text, text, uuid, timestamptz) IS
  'Active destination Facility Admin or Platform Admin only. Requires an actor-owned registered receipt object and atomically confirms delivery and advances every item to DELIVERED.';

COMMIT;
 THEN (metadata ->> 'size')::bigint BETWEEN 1 AND 5242880
      ELSE false
    END
  );

DROP POLICY IF EXISTS file_attachments_insert ON public.file_attachments;
CREATE POLICY file_attachments_insert ON public.file_attachments FOR INSERT TO authenticated
  WITH CHECK (
    uploaded_by = private.current_app_user_id()
    AND private.can_access_attachment(entity_type, entity_id)
    AND CASE entity_type
      WHEN 'EQUIPMENT' THEN bucket = 'qr-codes'
      WHEN 'TICKET' THEN bucket IN ('evidence', 'service-reports')
      WHEN 'PM' THEN bucket = 'pm-proofs'
      WHEN 'HANDOVER' THEN bucket = 'handover-docs'
      WHEN 'DISTRIBUTION' THEN bucket = 'distribution-receipts'
      WHEN 'TRAINING' THEN bucket = 'training-docs'
      WHEN 'UJI_FUNGSI' THEN bucket = 'uji-fungsi-docs'
      ELSE false
    END
    AND EXISTS (
      SELECT 1 FROM storage.objects so
       WHERE so.bucket_id = file_attachments.bucket
         AND so.name = file_attachments.object_path
         AND so.owner_id = (SELECT auth.uid()::text)
         AND public.storage_entity_type(file_attachments.object_path) = file_attachments.entity_type
         AND public.storage_entity_id(file_attachments.object_path) = file_attachments.entity_id
    )
  );

CREATE OR REPLACE FUNCTION public.guard_distribution_receipt()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    IF NEW.actual_delivery_date IS NULL
      OR NEW.receiver_name IS NULL OR btrim(NEW.receiver_name) = ''
      OR NEW.receiver_jabatan IS NULL OR btrim(NEW.receiver_jabatan) = ''
      OR NEW.receiver_phone IS NULL OR btrim(NEW.receiver_phone) = ''
      OR NEW.receipt_object_path IS NULL OR btrim(NEW.receipt_object_path) = ''
      OR NOT EXISTS (
        SELECT 1 FROM public.file_attachments fa
         WHERE fa.entity_type = 'DISTRIBUTION'
           AND fa.entity_id = NEW.id
           AND fa.bucket = 'distribution-receipts'
           AND fa.object_path = NEW.receipt_object_path
           AND fa.mime_type IN ('application/pdf', 'image/jpeg', 'image/png')
           AND fa.size_bytes BETWEEN 1 AND 5242880
      )
    THEN
      RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_INCOMPLETE' USING ERRCODE = '23514';
    END IF;
    IF NEW.receiver_email IS NOT NULL
      AND NEW.receiver_email !~* '^[A-Z0-9.!#$%&''*+/=?^_{|}~-]+@[A-Z0-9-]+(\.[A-Z0-9-]+)+$'
    THEN
      RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_EMAIL_INVALID' USING ERRCODE = '23514';
    END IF;
    IF NEW.actual_delivery_date < NEW.dispatch_date THEN
      RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_DATE_INVALID' USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.apply_distribution_receipt()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_expected integer;
  v_changed integer;
BEGIN
  IF NEW.status = 'SELESAI' AND OLD.status IS DISTINCT FROM 'SELESAI' THEN
    PERFORM pg_catalog.set_config('ihss.equipment_reference_type', 'DISTRIBUTION', true);
    PERFORM pg_catalog.set_config('ihss.equipment_reference_id', NEW.id::text, true);
    SELECT count(*)::integer INTO v_expected
      FROM public.distribution_items di WHERE di.distribution_id = NEW.id;

    UPDATE public.equipment e
       SET facility_id = NEW.facility_id,
           status = 'DELIVERED',
           status_reason = 'Delivery receipt confirmed for batch ' || NEW.batch_code
      FROM public.distribution_items di
     WHERE di.distribution_id = NEW.id
       AND e.id = di.equipment_id
       AND e.status = 'ON_DELIVERY';

    GET DIAGNOSTICS v_changed = ROW_COUNT;
    IF v_expected = 0 OR v_changed <> v_expected THEN
      RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_EQUIPMENT_STATE_MISMATCH' USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_distribution_receipt() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.apply_distribution_receipt() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.create_distribution(
  p_batch_code text,
  p_resi_number text,
  p_carrier text,
  p_facility_id uuid,
  p_dispatch_date date,
  p_estimated_delivery_date date,
  p_equipment_ids uuid[]
)
RETURNS SETOF public.distributions
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_actor uuid := private.current_app_user_id();
  v_created public.distributions%ROWTYPE;
  v_expected integer;
  v_found integer;
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'DISTRIBUTION_CREATE_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF p_batch_code IS NULL OR length(btrim(p_batch_code)) NOT BETWEEN 2 AND 50
    OR p_batch_code !~ '^[A-Za-z0-9][A-Za-z0-9._/-]*$'
    OR p_resi_number IS NULL OR length(btrim(p_resi_number)) NOT BETWEEN 1 AND 100
    OR p_facility_id IS NULL OR p_dispatch_date IS NULL
    OR p_dispatch_date > CURRENT_DATE
    OR (p_estimated_delivery_date IS NOT NULL AND p_estimated_delivery_date < p_dispatch_date)
    OR p_equipment_ids IS NULL
    OR cardinality(p_equipment_ids) NOT BETWEEN 1 AND 100
  THEN
    RAISE EXCEPTION 'DISTRIBUTION_INPUT_INVALID' USING ERRCODE = '22023';
  END IF;

  SELECT count(DISTINCT x)::integer INTO v_expected FROM unnest(p_equipment_ids) AS x;
  IF v_expected <> cardinality(p_equipment_ids) OR EXISTS (
    SELECT 1 FROM unnest(p_equipment_ids) AS x WHERE x IS NULL
  ) THEN
    RAISE EXCEPTION 'DISTRIBUTION_EQUIPMENT_IDS_INVALID' USING ERRCODE = '22023';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.facilities f WHERE f.id = p_facility_id AND f.is_active
  ) THEN
    RAISE EXCEPTION 'DISTRIBUTION_FACILITY_INVALID' USING ERRCODE = '23503';
  END IF;

  PERFORM 1 FROM public.equipment e
   WHERE e.id = ANY(p_equipment_ids) ORDER BY e.id FOR UPDATE;
  GET DIAGNOSTICS v_found = ROW_COUNT;
  IF v_found <> v_expected THEN
    RAISE EXCEPTION 'DISTRIBUTION_EQUIPMENT_NOT_FOUND' USING ERRCODE = '23503';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.equipment e
     WHERE e.id = ANY(p_equipment_ids)
       AND (e.status <> 'PENDING_DELIVERY'
         OR (e.facility_id IS NOT NULL AND e.facility_id <> p_facility_id))
  ) THEN
    RAISE EXCEPTION 'DISTRIBUTION_EQUIPMENT_NOT_ELIGIBLE' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.distributions (
    batch_code, resi_number, carrier, facility_id, dispatch_date,
    estimated_delivery_date, status, created_by
  ) VALUES (
    btrim(p_batch_code), btrim(p_resi_number),
    NULLIF(btrim(COALESCE(p_carrier, '')), ''),
    p_facility_id, p_dispatch_date, p_estimated_delivery_date, 'ON_DELIVERY', v_actor
  ) RETURNING * INTO v_created;

  INSERT INTO public.distribution_items (distribution_id, equipment_id)
  SELECT v_created.id, x FROM unnest(p_equipment_ids) AS x;

  PERFORM pg_catalog.set_config('ihss.equipment_reference_type', 'DISTRIBUTION', true);
  PERFORM pg_catalog.set_config('ihss.equipment_reference_id', v_created.id::text, true);
  UPDATE public.equipment e
     SET status = 'ON_DELIVERY',
         status_reason = 'Dispatched in batch ' || v_created.batch_code
   WHERE e.id = ANY(p_equipment_ids) AND e.status = 'PENDING_DELIVERY';
  GET DIAGNOSTICS v_found = ROW_COUNT;
  IF v_found <> v_expected THEN
    RAISE EXCEPTION 'DISTRIBUTION_EQUIPMENT_STATE_MISMATCH' USING ERRCODE = '23514';
  END IF;

  RETURN NEXT v_created;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_distribution_metadata(
  p_distribution_id uuid,
  p_expected_updated_at timestamptz,
  p_resi_number text,
  p_carrier text,
  p_estimated_delivery_date date
)
RETURNS SETOF public.distributions
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_row public.distributions%ROWTYPE;
BEGIN
  IF NOT private.is_active_app_user() OR NOT private.is_platform_admin() THEN
    RAISE EXCEPTION 'DISTRIBUTION_UPDATE_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF p_distribution_id IS NULL OR p_expected_updated_at IS NULL
    OR p_resi_number IS NULL OR length(btrim(p_resi_number)) NOT BETWEEN 1 AND 100
    OR (p_carrier IS NOT NULL AND length(btrim(p_carrier)) > 100)
  THEN
    RAISE EXCEPTION 'DISTRIBUTION_UPDATE_INVALID' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_row FROM public.distributions d
   WHERE d.id = p_distribution_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'DISTRIBUTION_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF v_row.status <> 'ON_DELIVERY' THEN
    RAISE EXCEPTION 'DISTRIBUTION_NOT_EDITABLE' USING ERRCODE = '23514';
  END IF;
  IF v_row.updated_at <> p_expected_updated_at THEN
    RAISE EXCEPTION 'DISTRIBUTION_STALE' USING ERRCODE = '40001';
  END IF;
  IF p_estimated_delivery_date IS NOT NULL AND p_estimated_delivery_date < v_row.dispatch_date THEN
    RAISE EXCEPTION 'DISTRIBUTION_ESTIMATED_DATE_INVALID' USING ERRCODE = '23514';
  END IF;
  UPDATE public.distributions d
     SET resi_number = btrim(p_resi_number),
         carrier = NULLIF(btrim(COALESCE(p_carrier, '')), ''),
         estimated_delivery_date = p_estimated_delivery_date
   WHERE d.id = p_distribution_id
  RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.confirm_distribution_receipt(
  p_distribution_id uuid,
  p_actual_delivery_date date,
  p_receiver_name text,
  p_receiver_jabatan text,
  p_receiver_phone text,
  p_receiver_email text,
  p_receiver_notes text,
  p_receipt_file_id uuid,
  p_expected_updated_at timestamptz DEFAULT NULL
)
RETURNS SETOF public.distributions
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_actor uuid := private.current_app_user_id();
  v_role text := private.current_role_name();
  v_row public.distributions%ROWTYPE;
  v_file public.file_attachments%ROWTYPE;
  v_auth_user uuid;
BEGIN
  IF NOT private.is_active_app_user()
    OR v_role NOT IN ('FACILITY_ADMIN', 'PLATFORM_ADMIN')
  THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF p_distribution_id IS NULL OR p_actual_delivery_date IS NULL
    OR p_receiver_name IS NULL OR length(btrim(p_receiver_name)) NOT BETWEEN 2 AND 200
    OR p_receiver_jabatan IS NULL OR length(btrim(p_receiver_jabatan)) NOT BETWEEN 2 AND 100
    OR p_receiver_phone IS NULL OR length(btrim(p_receiver_phone)) NOT BETWEEN 6 AND 20
    OR p_receipt_file_id IS NULL
    OR (p_receiver_email IS NOT NULL AND length(btrim(p_receiver_email)) > 200)
    OR (p_receiver_notes IS NOT NULL AND length(p_receiver_notes) > 2000)
  THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_INPUT_INVALID' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_row FROM public.distributions d
   WHERE d.id = p_distribution_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'DISTRIBUTION_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_role = 'FACILITY_ADMIN' AND v_row.facility_id <> private.current_facility_id() THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_FORBIDDEN' USING ERRCODE = '42501';
  END IF;
  IF v_row.status <> 'ON_DELIVERY' THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_ALREADY_CONFIRMED' USING ERRCODE = '23514';
  END IF;
  IF p_expected_updated_at IS NOT NULL AND v_row.updated_at <> p_expected_updated_at THEN
    RAISE EXCEPTION 'DISTRIBUTION_STALE' USING ERRCODE = '40001';
  END IF;
  IF p_actual_delivery_date < v_row.dispatch_date THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_DATE_INVALID' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO v_file FROM public.file_attachments fa
   WHERE fa.id = p_receipt_file_id
     AND fa.entity_type = 'DISTRIBUTION'
     AND fa.entity_id = p_distribution_id
     AND fa.bucket = 'distribution-receipts'
     AND fa.uploaded_by = v_actor
     AND fa.mime_type IN ('application/pdf', 'image/jpeg', 'image/png')
     AND fa.size_bytes BETWEEN 1 AND 5242880;
  SELECT u.auth_user_id INTO v_auth_user FROM public.users u WHERE u.id = v_actor;
  IF NOT FOUND OR NOT EXISTS (
    SELECT 1 FROM storage.objects so
     WHERE so.bucket_id = 'distribution-receipts'
       AND so.name = v_file.object_path
       AND so.owner_id = v_auth_user::text
       AND public.storage_entity_type(v_file.object_path) = 'DISTRIBUTION'
       AND public.storage_entity_id(v_file.object_path) = p_distribution_id
  ) THEN
    RAISE EXCEPTION 'DISTRIBUTION_RECEIPT_FILE_INVALID' USING ERRCODE = '23514';
  END IF;

  UPDATE public.distributions d
     SET actual_delivery_date = p_actual_delivery_date,
         receiver_name = btrim(p_receiver_name),
         receiver_jabatan = btrim(p_receiver_jabatan),
         receiver_phone = btrim(p_receiver_phone),
         receiver_email = NULLIF(btrim(COALESCE(p_receiver_email, '')), ''),
         receiver_notes = NULLIF(btrim(COALESCE(p_receiver_notes, '')), ''),
         receipt_object_path = v_file.object_path,
         status = 'SELESAI'
   WHERE d.id = p_distribution_id
  RETURNING * INTO v_row;
  RETURN NEXT v_row;
END;
$$;

REVOKE ALL ON FUNCTION public.create_distribution(text, text, text, uuid, date, date, uuid[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_distribution_metadata(uuid, timestamptz, text, text, date) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.confirm_distribution_receipt(uuid, date, text, text, text, text, text, uuid, timestamptz) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_distribution(text, text, text, uuid, date, date, uuid[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_distribution_metadata(uuid, timestamptz, text, text, date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_distribution_receipt(uuid, date, text, text, text, text, text, uuid, timestamptz) TO authenticated;

COMMENT ON FUNCTION public.create_distribution(text, text, text, uuid, date, date, uuid[]) IS
  'Active Platform Admin only. Creates a dispatch batch, links eligible equipment and advances PENDING_DELIVERY to ON_DELIVERY with distribution references atomically.';
COMMENT ON FUNCTION public.confirm_distribution_receipt(uuid, date, text, text, text, text, text, uuid, timestamptz) IS
  'Active destination Facility Admin or Platform Admin only. Requires an actor-owned registered receipt object and atomically confirms delivery and advances every item to DELIVERED.';

COMMIT;
