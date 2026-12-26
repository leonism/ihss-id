BEGIN;
SELECT plan(23);

SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';
SET LOCAL ROLE authenticated;

SELECT lives_ok($sql$
  SELECT * FROM public.record_functional_test(
    'UAT-COMM-FUNC-001',
    'a0000000-0000-0000-0000-000000000011',
    CURRENT_DATE,
    'LULUS',
    'Functional test passed in commissioning regression.',
    NULL,
    '[{"key":"power","label":"Power on","result":"PASS"},{"key":"display","label":"Display","result":"PASS"}]'::jsonb
  )
$sql$, 'Platform Admin can create an immutable functional-test attempt with checklist');

RESET ROLE;
SELECT lives_ok($sql$
  INSERT INTO public.file_attachments(uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id)
  SELECT 'a1000000-0000-0000-0000-000000000005',
    'uji-fungsi-docs',
    'UJI_FUNGSI/'||id::text||'/functional-test.pdf',
    'functional-test-regression.pdf','application/pdf',1024,'UJI_FUNGSI',id
  FROM public.functional_tests WHERE reference_code='UAT-COMM-FUNC-001'
$sql$, 'Functional-test evidence metadata is registered against the exact attempt');

SET LOCAL ROLE authenticated;
SELECT lives_ok($sql$
  SELECT * FROM public.attach_functional_test_evidence(
    (SELECT id FROM public.functional_tests WHERE reference_code='UAT-COMM-FUNC-001'),
    'UJI_FUNGSI/'||(SELECT id::text FROM public.functional_tests WHERE reference_code='UAT-COMM-FUNC-001')||'/functional-test.pdf'
  )
$sql$, 'Evidence can be attached only to its exact functional-test attempt');
SELECT lives_ok($sql$
  SELECT * FROM public.verify_functional_test(
    (SELECT id FROM public.functional_tests WHERE reference_code='UAT-COMM-FUNC-001')
  )
$sql$, 'Platform Admin can verify the latest passing test with evidence');
SELECT ok(private.latest_verified_functional_test_pass('a0000000-0000-0000-0000-000000000011'::uuid),
  'Verified latest functional test satisfies the commissioning gate');

SELECT lives_ok($sql$
  SELECT * FROM public.transition_equipment(
    'a0000000-0000-0000-0000-000000000011'::uuid,
    'TRAINING',
    'Functional test verified',
    (SELECT updated_at FROM public.equipment WHERE id='a0000000-0000-0000-0000-000000000011'::uuid),
    'FUNCTIONAL_TEST',
    (SELECT id FROM public.functional_tests WHERE reference_code='UAT-COMM-FUNC-001')
  )
$sql$, 'Equipment advances to TRAINING only with the verified functional-test reference');

SELECT is((SELECT status FROM public.equipment WHERE id='a0000000-0000-0000-0000-000000000011'::uuid),
  'TRAINING'::public.equipment_status, 'Equipment advances to TRAINING');

SELECT lives_ok($sql$
  SELECT * FROM public.create_training(
    'UAT-COMM-TRAIN-001',
    'a0000000-0000-0000-0000-000000000011'::uuid,
    'Commissioning Trainer',
    CURRENT_DATE,
    'Commissioning training regression.',
    '[{"name":"Operator One","role":"Nurse"},{"name":"Operator Two","role":"Technician"}]'::jsonb
  )
$sql$, 'Platform Admin can schedule training with participant roster');

RESET ROLE;
SELECT lives_ok($sql$
  INSERT INTO public.file_attachments(uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id)
  SELECT 'a1000000-0000-0000-0000-000000000005',
    'training-docs',
    'TRAINING/'||id::text||'/training.pdf',
    'training-regression.pdf','application/pdf',1024,'TRAINING',id
  FROM public.trainings WHERE reference_code='UAT-COMM-TRAIN-001'
$sql$, 'Training evidence metadata is registered against the exact session');

SET LOCAL ROLE authenticated;
SELECT lives_ok($sql$
  SELECT * FROM public.record_training(
    (SELECT id FROM public.trainings WHERE reference_code='UAT-COMM-TRAIN-001'),
    CURRENT_DATE,
    'LULUS',
    'TRAINING/'||(SELECT id::text FROM public.trainings WHERE reference_code='UAT-COMM-TRAIN-001')||'/training.pdf',
    'All participants completed the session.',
    '[{"name":"Operator One","attended":true},{"name":"Operator Two","attended":true}]'::jsonb
  )
$sql$, 'Training outcome requires a complete participant attendance record');
SELECT lives_ok($sql$
  SELECT * FROM public.verify_training(
    (SELECT id FROM public.trainings WHERE reference_code='UAT-COMM-TRAIN-001')
  )
$sql$, 'Platform Admin can verify training after evidence and full attendance');
SELECT ok(private.latest_verified_training_pass('a0000000-0000-0000-0000-000000000011'::uuid),
  'Verified latest training satisfies the handover gate');

SELECT lives_ok($sql$
  SELECT * FROM public.create_handover(
    'UAT-COMM-HANDOVER-001',
    'a0000000-0000-0000-0000-000000000011'::uuid
  )
$sql$, 'Handover can be opened only after verified test and training');

RESET ROLE;
SELECT lives_ok($sql$
  INSERT INTO public.file_attachments(uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id)
  SELECT 'a1000000-0000-0000-0000-000000000005','handover-docs',
    'HANDOVER/'||id::text||'/sttb.pdf','STTB__regression__sttb.pdf','application/pdf',1024,'HANDOVER',id
  FROM public.handovers WHERE reference_code='UAT-COMM-HANDOVER-001'
$sql$, 'STTB evidence is registered');
SELECT lives_ok($sql$
  INSERT INTO public.file_attachments(uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id)
  SELECT 'a1000000-0000-0000-0000-000000000005','handover-docs',
    'HANDOVER/'||id::text||'/basto.pdf','BASTO__regression__basto.pdf','application/pdf',1024,'HANDOVER',id
  FROM public.handovers WHERE reference_code='UAT-COMM-HANDOVER-001'
$sql$, 'BASTO evidence is registered');
SELECT lives_ok($sql$
  INSERT INTO public.file_attachments(uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id)
  SELECT 'a1000000-0000-0000-0000-000000000005','handover-docs',
    'HANDOVER/'||id::text||'/ba-aspak.pdf','BA_ASPAK__regression__ba-aspak.pdf','application/pdf',1024,'HANDOVER',id
  FROM public.handovers WHERE reference_code='UAT-COMM-HANDOVER-001'
$sql$, 'BA ASPAK evidence is registered');

SET LOCAL ROLE authenticated;
SELECT throws_ok($sql$
  SELECT * FROM public.complete_handover(
    (SELECT id FROM public.handovers WHERE reference_code='UAT-COMM-HANDOVER-001'),
    NULL,NULL,NULL
  )
$sql$, '23514', NULL, 'Handover completion rejects missing mandatory documents');
SELECT is((SELECT status FROM public.handovers WHERE reference_code='UAT-COMM-HANDOVER-001'),
  'PENDING'::public.handover_status, 'Failed completion leaves handover pending');
SELECT is((SELECT status FROM public.equipment WHERE id='a0000000-0000-0000-0000-000000000011'::uuid),
  'HANDOVER'::public.equipment_status, 'Failed completion leaves equipment in HANDOVER');

SELECT lives_ok($sql$
  SELECT * FROM public.complete_handover(
    (SELECT id FROM public.handovers WHERE reference_code='UAT-COMM-HANDOVER-001'),
    'HANDOVER/'||(SELECT id::text FROM public.handovers WHERE reference_code='UAT-COMM-HANDOVER-001')||'/sttb.pdf',
    'HANDOVER/'||(SELECT id::text FROM public.handovers WHERE reference_code='UAT-COMM-HANDOVER-001')||'/basto.pdf',
    'HANDOVER/'||(SELECT id::text FROM public.handovers WHERE reference_code='UAT-COMM-HANDOVER-001')||'/ba-aspak.pdf'
  )
$sql$, 'Handover completes atomically when all required evidence is registered');
SELECT is((SELECT status FROM public.handovers WHERE reference_code='UAT-COMM-HANDOVER-001'),
  'SELESAI'::public.handover_status, 'Handover is marked complete');
SELECT is((SELECT status FROM public.equipment WHERE id='a0000000-0000-0000-0000-000000000011'::uuid),
  'ACTIVE'::public.equipment_status, 'Equipment becomes ACTIVE in the handover transaction');
SELECT ok((SELECT aspak_registered FROM public.equipment WHERE id='a0000000-0000-0000-0000-000000000011'::uuid),
  'ASPAK registration flag is set only after successful handover');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
