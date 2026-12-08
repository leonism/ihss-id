BEGIN;
SELECT plan(42);

-- Valid anonymous LOGIN_FAILURE (narrow, complete payload).
INSERT INTO public.audit_log (
  user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id, ip_address, user_agent
) VALUES (
  NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, NULL,
  jsonb_build_object('event', 'LOGIN_FAILURE', 'reason', 'unknown_identifier', 'identifier_fingerprint', repeat('a', 64)),
  '00000000-0000-0000-0000-000000000001', NULL, 'pgTAP'
);
SELECT ok(EXISTS (
  SELECT 1 FROM public.audit_log WHERE action='LOGIN' AND actor_type='SYSTEM' AND record_id IS NULL
    AND after_data ->> 'event' = 'LOGIN_FAILURE'
), 'anonymous LOGIN_FAILURE audit row allowed');

-- Missing request ID.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE','reason','unknown_identifier','identifier_fingerprint',repeat('a',64)),NULL)$$,'23514',NULL,'reject missing request_id');

-- Null after_data.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,NULL,'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject null after_data');

-- Non-object JSON.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,'["LOGIN_FAILURE"]'::jsonb,'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject non-object after_data');

-- Missing event.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,jsonb_build_object('reason','unknown_identifier','identifier_fingerprint',repeat('a',64)),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject missing event');

-- Wrong event.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,jsonb_build_object('event','LOGIN','reason','unknown_identifier','identifier_fingerprint',repeat('a',64)),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject wrong event');

-- Missing reason.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE','identifier_fingerprint',repeat('a',64)),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject missing reason');

-- Unknown reason.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE','reason','bad_reason','identifier_fingerprint',repeat('a',64)),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject unknown reason');

-- Missing fingerprint.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE','reason','unknown_identifier'),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject missing fingerprint');

-- Invalid fingerprint.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE','reason','unknown_identifier','identifier_fingerprint','NOTHEX'),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject invalid fingerprint');

-- Extra JSON properties.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE','reason','unknown_identifier','identifier_fingerprint',repeat('a',64),'extra','x'),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject extra properties');

-- Missing JSON properties (only event).
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE'),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject missing properties');

-- Non-null before_data.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,'{"x":1}'::jsonb,jsonb_build_object('event','LOGIN_FAILURE','reason','unknown_identifier','identifier_fingerprint',repeat('a',64)),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject non-null before_data');

-- Wrong action/table/actor.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','UPDATE','auth',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE','reason','unknown_identifier','identifier_fingerprint',repeat('a',64)),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject wrong action');
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'SYSTEM','LOGIN','users',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE','reason','unknown_identifier','identifier_fingerprint',repeat('a',64)),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject wrong table');
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES (NULL,'USER','LOGIN','auth',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE','reason','unknown_identifier','identifier_fingerprint',repeat('a',64)),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject wrong actor');

-- Non-null user or record subject.
SELECT throws_ok($$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES ('a1000000-0000-0000-0000-000000000001','SYSTEM','LOGIN','auth',NULL,NULL,jsonb_build_object('event','LOGIN_FAILURE','reason','unknown_identifier','identifier_fingerprint',repeat('a',64)),'00000000-0000-0000-0000-000000000002')$$,'23514',NULL,'reject non-null user_id');
SELECT lives_ok($sql$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES ('a1000000-0000-0000-0000-000000000001','USER','LOGIN','auth','a1000000-0000-0000-0000-000000000001',NULL,'{"event":"LOGIN"}'::jsonb,'00000000-0000-0000-0000-000000000002')$sql$,
  'valid non-null subject audit row remains permitted');

-- Ordinary authentication events without a subject must still be rejected.
SELECT throws_ok($INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
  VALUES ('a1000000-0000-0000-0000-000000000001','USER','LOGIN','auth',NULL,NULL,'{"event":"LOGIN"}'::jsonb,'00000000-0000-0000-0000-000000000003')$,
  '23514', NULL, 'reject null record_id on normal auth row');

-- Setup role fixtures using the Auth UUID, not the application profile UUID.
UPDATE public.users
SET is_super_admin = true
WHERE auth_user_id = '90000000-0000-0000-0000-000000000005';

SELECT ok(
  (SELECT count(*) = 1
   FROM public.users
   WHERE auth_user_id = '90000000-0000-0000-0000-000000000005'
     AND id = 'a1000000-0000-0000-0000-000000000005'
     AND is_super_admin = true),
  'UAT Platform Admin 1 is configured as the super-admin fixture'
);

-- tenant-specific operational audit row
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000001', 'USER', 'UPDATE', 'equipment', '00000000-0000-0000-0000-000000000099', '{"event":"EQUIPMENT_UPDATE"}'::jsonb);

-- shared reference audit row
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000005', 'USER', 'UPDATE', 'regions', '00000000-0000-0000-0000-000000000088', '{"event":"REGION_UPDATE"}'::jsonb);

-- facility audit row (must NOT be readable as shared reference by scoped roles)
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000005', 'USER', 'UPDATE', 'facilities', '00000000-0000-0000-0000-000000000077', '{"event":"FACILITY_UPDATE"}'::jsonb);

-- own operational rows for scoped roles (must remain unreadable)
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000009', 'USER', 'UPDATE', 'equipment', '00000000-0000-0000-0000-000000000098', '{"event":"EQUIPMENT_UPDATE"}'::jsonb);
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000009', 'USER', 'UPDATE', 'facilities', '00000000-0000-0000-0000-000000000076', '{"event":"FACILITY_UPDATE"}'::jsonb);
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000006', 'USER', 'UPDATE', 'equipment', '00000000-0000-0000-0000-000000000097', '{"event":"EQUIPMENT_UPDATE"}'::jsonb);

-- own auth event for PLATFORM_ADMIN (0005) and KEMENKES (0009)
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000005', 'USER', 'LOGIN', 'auth', 'a1000000-0000-0000-0000-000000000005', '{"event":"LOGIN"}'::jsonb);
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000009', 'USER', 'LOGIN', 'auth', 'a1000000-0000-0000-0000-000000000009', '{"event":"LOGIN"}'::jsonb);

INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000006', 'USER', 'LOGIN', 'auth', 'a1000000-0000-0000-0000-000000000006', '{"event":"LOGIN"}'::jsonb);

-- Super-admin (0005) full read.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok((SELECT count(*) >= 4 FROM public.audit_log), 'super-admin can read audit log rows including operational');

-- PLATFORM_ADMIN non-super-admin own auth + shared reference only (use 0009? no, 0009 is KEMENKES; need PLATFORM_ADMIN non-superadmin)
-- 0005 is super-admin now. Use a different PLATFORM_ADMIN? Check seed. Fallback: use KEMENKES as non-superadmin scoped role.
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000009';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'equipment'), 0, 'kemenkes cannot read tenant-specific equipment audit rows');
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'facilities'), 0, 'kemenkes cannot read facility audit rows');
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'equipment' AND user_id = 'a1000000-0000-0000-0000-000000000009'), 0, 'kemenkes cannot read own equipment audit row');
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'facilities' AND user_id = 'a1000000-0000-0000-0000-000000000009'), 0, 'kemenkes cannot read own facility audit row');
SELECT ok((SELECT count(*) >= 1 FROM public.audit_log WHERE table_name = 'regions'), 'kemenkes can read shared reference audit rows');
SELECT ok((SELECT count(*) >= 1 FROM public.audit_log WHERE table_name = 'auth' AND user_id = 'a1000000-0000-0000-0000-000000000009'), 'kemenkes can read own auth event');
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'auth' AND user_id = 'a1000000-0000-0000-0000-000000000005'), 0, 'kemenkes cannot read other user auth event');

-- Facility Admin and Dinas Kesehatan are separate seeded identities and both denied.
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log), 0, 'facility admin cannot read audit log');

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000007';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log), 0, 'Dinas Kesehatan cannot read audit log');

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log), 0, 'field engineer cannot read audit log');

RESET ROLE;
SET LOCAL ROLE anon;
SELECT is((SELECT count(*)::int FROM public.audit_log), 0, 'anonymous cannot read audit log');

-- PLATFORM_ADMIN non-super-admin (0006) cannot read other users' auth events / operational rows.
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000006';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'equipment'), 0, 'platform admin (non-super) cannot read operational audit rows');
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'facilities'), 0, 'platform admin (non-super) cannot read facility audit rows');
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'equipment' AND user_id = 'a1000000-0000-0000-0000-000000000006'), 0, 'platform admin (non-super) cannot read own operational audit row');
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'auth' AND user_id = 'a1000000-0000-0000-0000-000000000009'), 0, 'platform admin (non-super) cannot read other user auth event');
SELECT ok((SELECT count(*) >= 1 FROM public.audit_log WHERE table_name = 'auth' AND user_id = 'a1000000-0000-0000-0000-000000000006'), 'platform admin (non-super) can read own auth event');
SELECT ok((SELECT count(*) >= 1 FROM public.audit_log WHERE table_name = 'regions'), 'platform admin (non-super) can read shared reference audit rows');

-- Inactive user denied (make 0004 inactive explicitly).
RESET ROLE;
UPDATE public.users SET is_active = false WHERE auth_user_id = '90000000-0000-0000-0000-000000000004';
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000004';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log), 0, 'inactive user cannot read audit log');

-- Authenticated direct INSERT/UPDATE/DELETE denied (RLS/append-only).
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000009';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,'{"event":"LOGIN_FAILURE"}'::jsonb)$$,
  '42501',
  NULL,
  'authenticated direct insert denied'
);
SELECT throws_ok(
  $$UPDATE public.audit_log SET action = 'DELETE' WHERE table_name = 'regions'$$,
  '42501',
  NULL,
  'authenticated direct update denied'
);
SELECT throws_ok(
  $$DELETE FROM public.audit_log WHERE table_name = 'regions'$$,
  '42501',
  NULL,
  'authenticated direct delete denied'
);

SELECT * FROM finish();
ROLLBACK;
