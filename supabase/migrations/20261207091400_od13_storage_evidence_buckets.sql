-- OD-13: add missing evidence buckets and harden attachment identity.

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
  ('distribution-receipts', 'distribution-receipts', false, 10485760, ARRAY['application/pdf','image/jpeg','image/png']),
  ('uji-fungsi-docs', 'uji-fungsi-docs', false, 10485760, ARRAY['application/pdf','image/jpeg','image/png'])
ON CONFLICT (id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.storage_bucket_type_ok(p_bucket text, p_entity_type text)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE p_bucket
    WHEN 'evidence' THEN p_entity_type = 'TICKET'
    WHEN 'pm-proofs' THEN p_entity_type = 'PM'
    WHEN 'handover-docs' THEN p_entity_type = 'HANDOVER'
    WHEN 'training-docs' THEN p_entity_type = 'TRAINING'
    WHEN 'service-reports' THEN p_entity_type = 'TICKET'
    WHEN 'qr-codes' THEN p_entity_type = 'EQUIPMENT'
    WHEN 'distribution-receipts' THEN p_entity_type = 'DISTRIBUTION'
    WHEN 'uji-fungsi-docs' THEN p_entity_type = 'UJI_FUNGSI'
    ELSE false
  END;
$$;

REVOKE ALL ON FUNCTION public.storage_bucket_type_ok(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.storage_bucket_type_ok(text, text) TO authenticated;

-- Prevent retargeting attachment identity after creation.
CREATE OR REPLACE FUNCTION public.guard_file_attachment_identity()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF NEW.bucket IS DISTINCT FROM OLD.bucket
    OR NEW.object_path IS DISTINCT FROM OLD.object_path
    OR NEW.entity_type IS DISTINCT FROM OLD.entity_type
    OR NEW.entity_id IS DISTINCT FROM OLD.entity_id
    OR NEW.uploaded_by IS DISTINCT FROM OLD.uploaded_by
    OR NEW.file_name IS DISTINCT FROM OLD.file_name
    OR NEW.mime_type IS DISTINCT FROM OLD.mime_type
    OR NEW.size_bytes IS DISTINCT FROM OLD.size_bytes
    OR NEW.checksum_sha256 IS DISTINCT FROM OLD.checksum_sha256
    OR NEW.created_at IS DISTINCT FROM OLD.created_at
  THEN
    RAISE EXCEPTION 'FILE_ATTACHMENT_IDENTITY_IMMUTABLE'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_file_attachment_identity_guard ON file_attachments;
CREATE TRIGGER trg_file_attachment_identity_guard
  BEFORE UPDATE ON file_attachments
  FOR EACH ROW EXECUTE FUNCTION public.guard_file_attachment_identity();

REVOKE ALL ON FUNCTION public.guard_file_attachment_identity() FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS storage_read ON storage.objects;
CREATE POLICY storage_read ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id IN ('evidence', 'pm-proofs', 'handover-docs', 'qr-codes', 'training-docs', 'service-reports', 'distribution-receipts', 'uji-fungsi-docs')
    AND public.storage_entity_id(name) IS NOT NULL
    AND public.storage_bucket_type_ok(bucket_id, public.storage_entity_type(name))
    AND private.can_access_attachment(
      public.storage_entity_type(name),
      public.storage_entity_id(name)
    )
  );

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
    AND owner = auth.uid()
  );
