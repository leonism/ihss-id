BEGIN;
SELECT plan(25);

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';

SELECT ok(NOT has_table_privilege('authenticated', 'public.distributions', 'INSERT'),
  'authenticated cannot insert distributions directly');
SELECT ok(NOT has_table_privilege('authenticated', 'public.distributions', 'UPDATE'),
  'authenticated cannot update distributions directly');
SELECT ok(NOT has_table_privilege('authenticated', 'public.distribution_items', 'INSERT'),
  'authenticated cannot insert distribution items directly');
SELECT ok(NOT has_table_privilege('authenticated', 'public.distribution_items', 'DELETE'),
  'authenticated cannot delete distribution items directly');
SELECT ok(has_function_privilege('authenticated', 'public.create_distribution(text,text,text,uuid,date,date,uuid[])', 'EXECUTE'),
  'authenticated may invoke the guarded distribution creation RPC');
SELECT ok(NOT has_function_privilege('anon', 'public.create_distribution(text,text,text,uuid,date,date,uuid[])', 'EXECUTE'),
  'anonymous callers cannot invoke distribution creation');

SELECT lives_ok($sql$
  SELECT * FROM public.create_distribution(
    'BATCH-P4C01-TEST-001', 'RESI-P4C01-TEST-001', 'UAT Carrier',
    '20000000-0000-0000-0000-000000000001',
    CURRENT_DATE, CURRENT_DATE + 3,
    ARRAY['a0000000-0000-0000-0000-000000000015'::uuid]
  )
$sql$, 'Platform Admin creates a dispatch batch from eligible stock');

RESET ROLE;
SELECT is((SELECT status::text FROM public.distributions WHERE batch_code = 'BATCH-P4C01-TEST-001'),
  'ON_DELIVERY', 'created batch enters ON_DELIVERY');
SELECT is((SELECT status::text FROM public.equipment WHERE serial_number = 'OXIM-UAT-004'),
  'ON_DELIVERY', 'equipment advances to ON_DELIVERY on dispatch');
SELECT is((SELECT count(*)::int FROM public.equipment_status_history
  WHERE equipment_id = (SELECT id FROM public.equipment WHERE serial_number = 'OXIM-UAT-004')
    AND to_status = 'ON_DELIVERY' AND reference_type = 'DISTRIBUTION'
    AND reference_id = (SELECT id FROM public.distributions WHERE batch_code = 'BATCH-P4C01-TEST-001')),
  1, 'dispatch records one validated distribution lifecycle reference');
SELECT is((SELECT count(*)::int FROM public.audit_log
  WHERE table_name = 'distributions'
    AND record_id = (SELECT id FROM public.distributions WHERE batch_code = 'BATCH-P4C01-TEST-001')
    AND action = 'CREATE'),
  1, 'distribution creation is audited exactly once');

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok($sql$
  SELECT * FROM public.create_distribution(
    'BATCH-P4C01-TEST-002', 'RESI-P4C01-TEST-002', NULL,
    '20000000-0000-0000-0000-000000000001', CURRENT_DATE, CURRENT_DATE + 2,
    ARRAY['a0000000-0000-0000-0000-000000000015'::uuid]
  )
$sql$, '42501', NULL, 'Facility Admin cannot create distribution batches');

SELECT throws_ok($sql$
  INSERT INTO public.file_attachments (
    uploaded_by, bucket, object_path, file_name, mime_type, size_bytes,
    entity_type, entity_id, checksum_sha256
  ) VALUES (
    'a1000000-0000-0000-0000-000000000001',
    'distribution-receipts',
    'DISTRIBUTION/d0000000-0000-0000-0000-000000000003/no-object.pdf',
    'no-object.pdf', 'application/pdf', 1024, 'DISTRIBUTION',
    'd0000000-0000-0000-0000-000000000003', repeat('a', 64)
  )
$sql$, '42501', NULL, 'receipt metadata cannot be registered without a real owned Storage object');

RESET ROLE;
INSERT INTO storage.objects (id, bucket_id, name, owner, owner_id, metadata)
VALUES
  (
    'd1000000-0000-0000-0000-000000000003',
    'distribution-receipts',
    'DISTRIBUTION/d0000000-0000-0000-0000-000000000003/uat-receipt.pdf',
    '90000000-0000-0000-0000-000000000001',
    '90000000-0000-0000-0000-000000000001',
    '{"mimetype":"application/pdf","size":1024}'::jsonb
  ),
  (
    'd1000000-0000-0000-0000-000000000004',
    'distribution-receipts',
    'DISTRIBUTION/d0000000-0000-0000-0000-000000000003/oversized-receipt.pdf',
    '90000000-0000-0000-0000-000000000001',
    '90000000-0000-0000-0000-000000000001',
    '{"mimetype":"application/pdf","size":5242881}'::jsonb
  );

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok($sql$
  SELECT * FROM public.confirm_distribution_receipt(
    'd0000000-0000-0000-0000-000000000003', CURRENT_DATE,
    'Receiver Outside Scope', 'Kepala Puskesmas', '08123456789',
    NULL, NULL, 'aa000000-0000-0000-0000-000000000099', NULL
  )
$sql$, '42501', NULL, 'Facility Admin cannot confirm another facility receipt');

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok($sql$
  INSERT INTO public.file_attachments (
    uploaded_by, bucket, object_path, file_name, mime_type, size_bytes,
    entity_type, entity_id, checksum_sha256
  ) VALUES (
    'a1000000-0000-0000-0000-000000000001',
    'distribution-receipts',
    'DISTRIBUTION/d0000000-0000-0000-0000-000000000003/uat-receipt.pdf',
    'claimed-smaller-than-object.pdf', 'application/pdf', 512, 'DISTRIBUTION',
    'd0000000-0000-0000-0000-000000000003', repeat('c', 64)
  )
$sql$, '42501', NULL, 'receipt metadata cannot claim a size different from the Storage object');

SELECT throws_ok($sql$
  INSERT INTO public.file_attachments (
    uploaded_by, bucket, object_path, file_name, mime_type, size_bytes,
    entity_type, entity_id, checksum_sha256
  ) VALUES (
    'a1000000-0000-0000-0000-000000000001',
    'distribution-receipts',
    'DISTRIBUTION/d0000000-0000-0000-0000-000000000003/oversized-receipt.pdf',
    'oversized-receipt.pdf', 'application/pdf', 5242881, 'DISTRIBUTION',
    'd0000000-0000-0000-0000-000000000003', repeat('d', 64)
  )
$sql$, '42501', NULL, 'receipt metadata cannot exceed the 5 MiB application limit');

SELECT lives_ok($sql$
  INSERT INTO public.file_attachments (
    uploaded_by, bucket, object_path, file_name, mime_type, size_bytes,
    entity_type, entity_id, checksum_sha256
  ) VALUES (
    'a1000000-0000-0000-0000-000000000001',
    'distribution-receipts',
    'DISTRIBUTION/d0000000-0000-0000-0000-000000000003/uat-receipt.pdf',
    'uat-receipt.pdf', 'application/pdf', 1024, 'DISTRIBUTION',
    'd0000000-0000-0000-0000-000000000003', repeat('b', 64)
  )
$sql$, 'destination Facility Admin can register an uploaded receipt object');

RESET ROLE;
SELECT is((SELECT count(*)::int FROM public.file_attachments
  WHERE entity_type = 'DISTRIBUTION'
    AND entity_id = 'd0000000-0000-0000-0000-000000000003'
    AND bucket = 'distribution-receipts'),
  1, 'receipt evidence is registered once against its batch');

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT lives_ok($sql$
  SELECT * FROM public.confirm_distribution_receipt(
    'd0000000-0000-0000-0000-000000000003', CURRENT_DATE,
    'UAT Receiver', 'Kepala Puskesmas', '08123456789',
    'receiver@ihss.test', 'Diterima dalam kondisi baik.',
    (SELECT id FROM public.file_attachments
      WHERE entity_type = 'DISTRIBUTION'
        AND entity_id = 'd0000000-0000-0000-0000-000000000003'),
    NULL
  )
$sql$, 'destination Facility Admin confirms receipt through one guarded RPC');

RESET ROLE;
SELECT is((SELECT status::text FROM public.distributions WHERE id = 'd0000000-0000-0000-0000-000000000003'),
  'SELESAI', 'confirmed batch enters SELESAI');
SELECT is((SELECT status::text FROM public.equipment WHERE id = 'a0000000-0000-0000-0000-000000000014'),
  'DELIVERED', 'receipt advances equipment to DELIVERED');
SELECT is((SELECT facility_id FROM public.equipment WHERE id = 'a0000000-0000-0000-0000-000000000014'),
  '20000000-0000-0000-0000-000000000001', 'receipt assigns the destination facility atomically');
SELECT is((SELECT count(*)::int FROM public.equipment_status_history
  WHERE equipment_id = 'a0000000-0000-0000-0000-000000000014'
    AND from_status = 'ON_DELIVERY' AND to_status = 'DELIVERED'
    AND reference_type = 'DISTRIBUTION'
    AND reference_id = 'd0000000-0000-0000-0000-000000000003'),
  1, 'receipt writes one validated DELIVERED history reference');
SELECT is((SELECT count(*)::int FROM public.audit_log
  WHERE table_name = 'distributions'
    AND record_id = 'd0000000-0000-0000-0000-000000000003'
    AND action = 'STATUS_CHANGE'),
  1, 'receipt confirmation emits one distribution audit status change');
SELECT is((SELECT receipt_object_path FROM public.distributions WHERE id = 'd0000000-0000-0000-0000-000000000003'),
  'DISTRIBUTION/d0000000-0000-0000-0000-000000000003/uat-receipt.pdf',
  'distribution stores the path from registered file metadata only');

SELECT * FROM finish();
ROLLBACK;
