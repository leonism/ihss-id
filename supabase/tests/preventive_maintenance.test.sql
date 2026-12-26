BEGIN;
SELECT plan(39);

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';

SELECT ok(NOT has_table_privilege('authenticated','public.maintenance_schedules','INSERT'),
  'authenticated cannot create PM schedules directly');
SELECT ok(NOT has_table_privilege('authenticated','public.maintenance_schedules','UPDATE'),
  'authenticated cannot update PM schedules directly');
SELECT ok(NOT has_table_privilege('authenticated','public.maintenance_schedules','DELETE'),
  'authenticated cannot delete PM schedules directly');
SELECT ok(has_function_privilege('authenticated','public.complete_maintenance_schedule(uuid,date,uuid,jsonb,text)','EXECUTE'),
  'authenticated may invoke the guarded PM completion RPC');
SELECT ok(NOT has_function_privilege('anon','public.complete_maintenance_schedule(uuid,date,uuid,jsonb,text)','EXECUTE'),
  'anonymous callers cannot invoke PM completion');
SELECT ok(EXISTS (
  SELECT 1 FROM pg_policies
  WHERE schemaname='public' AND tablename='maintenance_schedules'
    AND policyname='pm_read' AND cmd='SELECT'
), 'PM read remains protected by facility-scoped RLS');
SELECT ok(NOT EXISTS (
  SELECT 1 FROM pg_policies
  WHERE schemaname='public' AND tablename='maintenance_schedules'
    AND policyname IN ('pm_insert','pm_update','pm_delete')
), 'direct PM write policies are removed');
SELECT ok(EXISTS (
  SELECT 1 FROM pg_indexes
  WHERE schemaname='public' AND indexname='idx_pm_one_open_schedule_per_equipment'
), 'one open PM schedule per equipment is enforced');
SELECT ok(EXISTS (
  SELECT 1 FROM pg_constraint
  WHERE conrelid='public.maintenance_schedules'::regclass
    AND conname='pm_checklist_is_array' AND convalidated
), 'PM checklist is constrained to JSON arrays');

SELECT throws_ok($sql$
  SELECT public.complete_maintenance_schedule(
    'c0000000-0000-0000-0000-000000000002', CURRENT_DATE,
    'b2000000-0000-0000-0000-000000000099',
    '[]'::jsonb, NULL
  )
$sql$, '22023', 'PM_CHECKLIST_INVALID', 'empty PM checklist is rejected');

SELECT throws_ok($sql$
  SELECT public.complete_maintenance_schedule(
    'c0000000-0000-0000-0000-000000000002', CURRENT_DATE,
    'b2000000-0000-0000-0000-000000000099',
    '[{"key":"visual","label":"Visual inspection","result":"FLAGGED"}]'::jsonb, NULL
  )
$sql$, '22023', 'PM_CHECKLIST_INVALID', 'flagged checklist items require notes');

SELECT throws_ok($sql$
  SELECT public.complete_maintenance_schedule(
    'c0000000-0000-0000-0000-000000000002', (now() AT TIME ZONE 'Asia/Jakarta')::date + 1,
    'b2000000-0000-0000-0000-000000000099',
    '[{"key":"visual","label":"Visual inspection","result":"PASS"}]'::jsonb, NULL
  )
$sql$, '23514', 'PM_ACTUAL_DATE_FUTURE', 'future actual maintenance dates are rejected');

SELECT throws_ok($sql$
  SELECT public.complete_maintenance_schedule(
    'c0000000-0000-0000-0000-000000000002', CURRENT_DATE,
    'b2000000-0000-0000-0000-000000000099',
    '[{"key":"visual","label":"Visual inspection","result":"PASS"}]'::jsonb, NULL
  )
$sql$, '23514', 'PM_PROOF_FILE_INVALID', 'completion requires a registered PM proof file');

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';

SELECT throws_ok($sql$
  SELECT public.complete_maintenance_schedule(
    (SELECT id FROM public.maintenance_schedules
      WHERE equipment_id='a0000000-0000-0000-0000-000000000006' AND counter=2),
    CURRENT_DATE - 11,
    'b2000000-0000-0000-0000-000000000099',
    '[{"key":"visual","label":"Visual inspection","result":"PASS"}]'::jsonb, NULL
  )
$sql$, '23514', 'PM_ACTUAL_DATE_BEFORE_PREVIOUS', 'actual date cannot precede the previous completed PM cycle');

RESET ROLE;
INSERT INTO storage.objects (id,bucket_id,name,owner,owner_id,metadata)
VALUES (
  'b2000000-0000-0000-0000-000000000001',
  'pm-proofs',
  'PM/c0000000-0000-0000-0000-000000000005/uat-pm-proof.pdf',
  '90000000-0000-0000-0000-000000000003',
  '90000000-0000-0000-0000-000000000003',
  '{"mimetype":"application/pdf","size":2048}'::jsonb
);

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok($sql$
  SELECT public.complete_maintenance_schedule(
    'c0000000-0000-0000-0000-000000000005', CURRENT_DATE,
    'b2000000-0000-0000-0000-000000000099',
    '[{"key":"visual","label":"Visual inspection","result":"PASS"}]'::jsonb, NULL
  )
$sql$, '42501', 'PM_COMPLETION_FORBIDDEN', 'Facility Admin cannot complete PM outside their facility');

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';

SELECT throws_ok($sql$
  INSERT INTO public.file_attachments (
    uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id,checksum_sha256
  ) VALUES (
    'a1000000-0000-0000-0000-000000000003',
    'pm-proofs',
    'PM/c0000000-0000-0000-0000-000000000005/no-object.pdf',
    'no-object.pdf','application/pdf',1024,'PM',
    'c0000000-0000-0000-0000-000000000005',repeat('a',64)
  )
$sql$, NULL, NULL, 'PM file metadata cannot be registered without an owned Storage object');

SELECT lives_ok($sql$
  INSERT INTO public.file_attachments (
    uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id,checksum_sha256
  ) VALUES (
    'a1000000-0000-0000-0000-000000000003',
    'pm-proofs',
    'PM/c0000000-0000-0000-0000-000000000005/uat-pm-proof.pdf',
    'uat-pm-proof.pdf','application/pdf',2048,'PM',
    'c0000000-0000-0000-0000-000000000005',repeat('b',64)
  )
$sql$, 'Field Engineer can register their own scoped PM proof');

SELECT lives_ok($sql$
  SELECT public.complete_maintenance_schedule(
    'c0000000-0000-0000-0000-000000000005', CURRENT_DATE,
    (SELECT id FROM public.file_attachments
      WHERE entity_type='PM' AND entity_id='c0000000-0000-0000-0000-000000000005'
        AND file_name='uat-pm-proof.pdf'),
    '[{"key":"visual","label":"Visual inspection","result":"PASS"},
      {"key":"power","label":"Power and safety check","result":"FLAGGED","notes":"Connector housing requires replacement."}]'::jsonb,
    'Maintenance completed; flagged connector requires follow-up.'
  )
$sql$, 'Field Engineer completes PM with proof and an evidenced checklist');

RESET ROLE;

SELECT is((SELECT status::text FROM public.maintenance_schedules
  WHERE id='c0000000-0000-0000-0000-000000000005'),
  'SELESAI', 'completed PM schedule enters SELESAI');
SELECT ok((SELECT checklist @> '[{"key":"visual","result":"PASS"},{"key":"power","result":"FLAGGED","notes":"Connector housing requires replacement."}]'::jsonb
  FROM public.maintenance_schedules WHERE id='c0000000-0000-0000-0000-000000000005'),
  'structured checklist and flagged-item notes are persisted');
SELECT is((SELECT proof_doc_object_path FROM public.maintenance_schedules
  WHERE id='c0000000-0000-0000-0000-000000000005'),
  'PM/c0000000-0000-0000-0000-000000000005/uat-pm-proof.pdf',
  'registered private proof path is persisted');
SELECT is((SELECT completed_by FROM public.maintenance_schedules
  WHERE id='c0000000-0000-0000-0000-000000000005'),
  'a1000000-0000-0000-0000-000000000003'::uuid,
  'completion records the acting Field Engineer');
SELECT is((SELECT status::text FROM public.equipment
  WHERE id='a0000000-0000-0000-0000-000000000005'),
  'ACTIVE', 'equipment under maintenance returns to ACTIVE after PM completion');
SELECT is((SELECT maintenance_counter FROM public.equipment
  WHERE id='a0000000-0000-0000-0000-000000000005'),
  1, 'equipment maintenance counter increments exactly once');
SELECT is((SELECT (last_maintenance_at AT TIME ZONE 'Asia/Jakarta')::date FROM public.equipment
  WHERE id='a0000000-0000-0000-0000-000000000005'),
  CURRENT_DATE, 'last_maintenance_at reflects the recorded actual date');
SELECT is((SELECT count(*)::int FROM public.equipment_status_history
  WHERE equipment_id='a0000000-0000-0000-0000-000000000005'
    AND from_status='UNDER_MAINTENANCE' AND to_status='ACTIVE'
    AND reference_type='PM' AND reference_id='c0000000-0000-0000-0000-000000000005'),
  1, 'equipment reactivation history references the completed PM cycle');
SELECT is((SELECT counter FROM public.maintenance_schedules
  WHERE equipment_id='a0000000-0000-0000-0000-000000000005' AND counter=2),
  2, 'successor PM cycle is generated with the next counter');
SELECT is((SELECT due_date FROM public.maintenance_schedules
  WHERE equipment_id='a0000000-0000-0000-0000-000000000005' AND counter=2),
  CURRENT_DATE + (SELECT ec.maintenance_interval_days
    FROM public.equipment e JOIN public.equipment_categories ec ON ec.id=e.category_id
    WHERE e.id='a0000000-0000-0000-0000-000000000005'),
  'successor due date uses the equipment category interval');
SELECT is((SELECT count(*)::int FROM public.audit_log
  WHERE table_name='maintenance_schedules'
    AND record_id='c0000000-0000-0000-0000-000000000005'
    AND action='STATUS_CHANGE'),
  1, 'PM completion status change is audited exactly once');
SELECT is((SELECT count(*)::int FROM public.audit_log
  WHERE table_name='maintenance_schedules'
    AND record_id=(SELECT id FROM public.maintenance_schedules
      WHERE equipment_id='a0000000-0000-0000-0000-000000000005' AND counter=2)
    AND action='CREATE'),
  1, 'successor schedule creation is audited exactly once');
SELECT is((SELECT count(*)::int FROM public.audit_log
  WHERE table_name='equipment'
    AND record_id='a0000000-0000-0000-0000-000000000005'
    AND action='STATUS_CHANGE'),
  1, 'equipment reactivation is audited exactly once');

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok($sql$
  SELECT public.complete_maintenance_schedule(
    'c0000000-0000-0000-0000-000000000005', CURRENT_DATE,
    (SELECT id FROM public.file_attachments
      WHERE entity_type='PM' AND entity_id='c0000000-0000-0000-0000-000000000005'
        AND file_name='uat-pm-proof.pdf'),
    '[{"key":"visual","label":"Visual inspection","result":"PASS"}]'::jsonb, NULL
  )
$sql$, '23514', 'PM_ALREADY_COMPLETED', 'a completed PM cycle cannot be completed a second time');

RESET ROLE;
INSERT INTO storage.objects (id,bucket_id,name,owner,owner_id,metadata)
VALUES (
  'b2000000-0000-0000-0000-000000000002',
  'pm-proofs',
  'PM/c0000000-0000-0000-0000-000000000002/uat-pm-rollback-proof.pdf',
  '90000000-0000-0000-0000-000000000003',
  '90000000-0000-0000-0000-000000000003',
  '{"mimetype":"application/pdf","size":2048}'::jsonb
);

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';
INSERT INTO public.file_attachments (
  uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id,checksum_sha256
) VALUES (
  'a1000000-0000-0000-0000-000000000003',
  'pm-proofs',
  'PM/c0000000-0000-0000-0000-000000000002/uat-pm-rollback-proof.pdf',
  'uat-pm-rollback-proof.pdf','application/pdf',2048,'PM',
  'c0000000-0000-0000-0000-000000000002',repeat('c',64)
);

RESET ROLE;
CREATE TEMP TABLE pm_test_temp_marker(id integer);
CREATE OR REPLACE FUNCTION pg_temp.fail_pm_successor()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.equipment_id='a0000000-0000-0000-0000-000000000002' AND NEW.counter=2 THEN
    RAISE EXCEPTION 'PM_TEST_SUCCESSOR_FAILURE' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER pm_test_fail_successor
BEFORE INSERT ON public.maintenance_schedules
FOR EACH ROW EXECUTE FUNCTION pg_temp.fail_pm_successor();

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok($sql$
  SELECT public.complete_maintenance_schedule(
    'c0000000-0000-0000-0000-000000000002', CURRENT_DATE,
    (SELECT id FROM public.file_attachments
      WHERE entity_type='PM' AND entity_id='c0000000-0000-0000-0000-000000000002'
        AND file_name='uat-pm-rollback-proof.pdf'),
    '[{"key":"visual","label":"Visual inspection","result":"PASS"}]'::jsonb,
    'Atomic rollback test.'
  )
$sql$, '23514', 'PM_TEST_SUCCESSOR_FAILURE', 'successor insertion failure aborts PM completion atomically');

RESET ROLE;
SELECT is((SELECT status::text FROM public.maintenance_schedules
  WHERE id='c0000000-0000-0000-0000-000000000002'),
  'BELUM_SELESAI', 'failed successor creation rolls back the schedule completion');
SELECT is((SELECT maintenance_counter FROM public.equipment
  WHERE id='a0000000-0000-0000-0000-000000000002'),
  0, 'failed successor creation rolls back the equipment counter');
SELECT is((SELECT last_maintenance_at FROM public.equipment
  WHERE id='a0000000-0000-0000-0000-000000000002'),
  NULL::timestamptz, 'failed successor creation rolls back the last maintenance date');
SELECT is((SELECT status::text FROM public.equipment
  WHERE id='a0000000-0000-0000-0000-000000000002'),
  'ACTIVE', 'failed successor creation leaves equipment status unchanged');
SELECT is((SELECT count(*)::int FROM public.maintenance_schedules
  WHERE equipment_id='a0000000-0000-0000-0000-000000000002' AND counter=2),
  0, 'failed successor creation leaves no partial next cycle');
SELECT is((SELECT count(*)::int FROM public.audit_log
  WHERE table_name='maintenance_schedules'
    AND record_id='c0000000-0000-0000-0000-000000000002'
    AND action='STATUS_CHANGE'),
  0, 'failed PM transaction leaves no completion audit row');

DROP TRIGGER pm_test_fail_successor ON public.maintenance_schedules;
DROP FUNCTION pg_temp.fail_pm_successor();

SELECT * FROM finish();
ROLLBACK;
