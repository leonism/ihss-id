BEGIN;
SELECT plan(25);

SELECT ok(NOT has_table_privilege('authenticated','public.functional_tests','INSERT'),
  'authenticated cannot create functional test attempts directly');
SELECT ok(NOT has_table_privilege('authenticated','public.functional_tests','UPDATE'),
  'authenticated cannot mutate functional test attempts or verification stamps directly');
SELECT ok(NOT has_table_privilege('authenticated','public.trainings','INSERT'),
  'authenticated cannot create training records directly');
SELECT ok(NOT has_table_privilege('authenticated','public.trainings','UPDATE'),
  'authenticated cannot forge training outcomes or verification stamps directly');
SELECT ok(NOT has_table_privilege('authenticated','public.handovers','INSERT'),
  'authenticated cannot create handovers directly');
SELECT ok(NOT has_table_privilege('authenticated','public.handovers','UPDATE'),
  'authenticated cannot complete handovers directly');

-- Explicit legacy-shaped rows: pass status and path alone must not satisfy
-- commissioning when the required checklist/attendance and registered evidence
-- metadata are absent. Keep these fixtures isolated to this rollback-only test.
INSERT INTO public.functional_tests (
  reference_code, equipment_id, facility_id, technician_id,
  actual_installation_date, installation_result, actual_test_date,
  test_result, test_doc_object_path, verified_by, verified_at
) VALUES (
  'LEGACY-UF-NO-EVIDENCE',
  'a0000000-0000-0000-0000-000000000012',
  '20000000-0000-0000-0000-000000000006',
  'a1000000-0000-0000-0000-000000000003',
  CURRENT_DATE - 2, 'LULUS', CURRENT_DATE - 1,
  'LULUS', 'legacy/unregistered-functional-test.pdf',
  'a1000000-0000-0000-0000-000000000005', now()
);

INSERT INTO public.trainings (
  reference_code, equipment_id, facility_id, trainer_name,
  scheduled_date, actual_date, status, training_doc_object_path,
  verified_by, verified_at
) VALUES (
  'LEGACY-TRAINING-NO-EVIDENCE',
  'a0000000-0000-0000-0000-000000000012',
  '20000000-0000-0000-0000-000000000006',
  'Legacy UAT Trainer', CURRENT_DATE - 2, CURRENT_DATE - 1,
  'LULUS', 'legacy/unregistered-training.pdf',
  'a1000000-0000-0000-0000-000000000005', now()
);

SELECT ok(NOT private.latest_verified_functional_test_pass('a0000000-0000-0000-0000-000000000012'::uuid),
  'legacy functional test without checklist and registered evidence cannot satisfy commissioning');
SELECT ok(NOT private.latest_verified_training_pass('a0000000-0000-0000-0000-000000000012'::uuid),
  'legacy training without participants, attendance and registered evidence cannot satisfy commissioning');

SELECT ok(has_function_privilege('authenticated','public.record_functional_test(text,uuid,date,public.test_result,text,text,jsonb)','EXECUTE'),
  'authenticated can record a functional test through the guarded RPC');
SELECT ok(has_function_privilege('authenticated','public.verify_functional_test(uuid)','EXECUTE'),
  'authenticated can call verification RPC subject to its platform-admin guard');
SELECT ok(has_function_privilege('authenticated','public.attach_functional_test_evidence(uuid,text)','EXECUTE'),
  'authenticated can attach evidence to its exact functional test attempt');
SELECT ok(has_function_privilege('authenticated','public.create_training(text,uuid,text,date,text,jsonb)','EXECUTE'),
  'authenticated can schedule training through the guarded RPC');
SELECT ok(has_function_privilege('authenticated','public.record_training(uuid,date,public.training_status,text,text,jsonb)','EXECUTE'),
  'authenticated can record training outcome through the guarded RPC');
SELECT ok(has_function_privilege('authenticated','public.verify_training(uuid)','EXECUTE'),
  'authenticated can call training verification RPC subject to its platform-admin guard');
SELECT ok(has_function_privilege('authenticated','public.create_handover(text,uuid)','EXECUTE'),
  'authenticated can call handover creation RPC subject to its platform-admin guard');
SELECT ok(has_function_privilege('authenticated','public.complete_handover(uuid,text,text,text)','EXECUTE'),
  'authenticated can call guarded handover completion RPC');

SELECT ok(NOT has_function_privilege('anon','public.record_functional_test(text,uuid,date,public.test_result,text,text,jsonb)','EXECUTE'),
  'anonymous callers cannot record functional tests');
SELECT ok(NOT has_function_privilege('anon','public.verify_functional_test(uuid)','EXECUTE'),
  'anonymous callers cannot verify functional tests');
SELECT ok(NOT has_function_privilege('anon','public.create_training(text,uuid,text,date,text,jsonb)','EXECUTE'),
  'anonymous callers cannot create training records');
SELECT ok(NOT has_function_privilege('anon','public.create_handover(text,uuid)','EXECUTE'),
  'anonymous callers cannot create handovers');
SELECT ok(NOT has_function_privilege('anon','public.complete_handover(uuid,text,text,text)','EXECUTE'),
  'anonymous callers cannot complete handovers');

SELECT ok(EXISTS (
  SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.proname='complete_handover'
     AND p.prosecdef AND p.proconfig @> ARRAY['search_path=""']
), 'handover completion is SECURITY DEFINER with an empty pinned search_path');

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok($sql$ SELECT * FROM public.verify_functional_test('d0000000-0000-0000-0000-000000000099'::uuid) $sql$,
  '42501', NULL, 'Facility Admin cannot verify a functional test');
SELECT throws_ok($sql$ SELECT * FROM public.create_handover('HANDOVER-FORBIDDEN', 'a0000000-0000-0000-0000-000000000014'::uuid) $sql$,
  '42501', NULL, 'Facility Admin cannot create a handover');
SELECT throws_ok($sql$ SELECT * FROM public.complete_handover('d0000000-0000-0000-0000-000000000099'::uuid, 'a', 'b', 'c') $sql$,
  '42501', NULL, 'Facility Admin cannot complete a handover');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
