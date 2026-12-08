BEGIN;
SELECT plan(28);

-- 10) Valid anonymous LOGIN_FAILURE is allowed by narrow constraint.
INSERT INTO public.audit_log (
  user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id, ip_address, user_agent
) VALUES (
  NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, NULL,
  jsonb_build_object('event', 'LOGIN_FAILURE', 'reason', 'unknown_identifier'),
  '00000000-0000-0000-0000-000000000001', NULL, 'pgTAP'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM public.audit_log
    WHERE action = 'LOGIN' AND actor_type = 'SYSTEM' AND record_id IS NULL
      AND after_data ->> 'event' = 'LOGIN_FAILURE'
  ),
  'anonymous LOGIN_FAILURE audit row allowed'
);

-- 1) Null record_id with null after_data.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, NULL)$$,
  '23514',
  NULL,
  'reject null after_data for anonymous null record_id'
);

-- 2) Null record_id with empty JSON.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{}'::jsonb)$$,
  '23514',
  NULL,
  'reject empty JSON after_data'
);

-- 3) Missing event key.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{"reason":"x"}'::jsonb)$$,
  '23514',
  NULL,
  'reject missing event key'
);

-- 4) Null event value.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{"event":null}'::jsonb)$$,
  '23514',
  NULL,
  'reject null event value'
);

-- 5) Event other than LOGIN_FAILURE.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{"event":"LOGIN"}'::jsonb)$$,
  '23514',
  NULL,
  'reject non-LOGIN_FAILURE event'
);

-- 6) Incorrect table_name.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'users', NULL, '{"event":"LOGIN_FAILURE"}'::jsonb)$$,
  '23514',
  NULL,
  'reject wrong table_name'
);

-- 7) Incorrect action.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL, 'SYSTEM', 'UPDATE', 'auth', NULL, '{"event":"LOGIN_FAILURE"}'::jsonb)$$,
  '23514',
  NULL,
  'reject wrong action'
);

-- 8) Incorrect actor_type.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL, 'USER', 'LOGIN', 'auth', NULL, '{"event":"LOGIN_FAILURE"}'::jsonb)$$,
  '23514',
  NULL,
  'reject wrong actor_type'
);

-- 9) Non-null user_id.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES ('90000000-0000-0000-0000-000000000001', 'SYSTEM', 'LOGIN', 'auth', NULL, '{"event":"LOGIN_FAILURE"}'::jsonb)$$,
  '23514',
  NULL,
  'reject non-null user_id on anonymous exception'
);

-- Setup role fixtures.
UPDATE public.users SET is_super_admin = true WHERE auth_user_id = '90000000-0000-0000-0000-000000000005';

-- tenant-specific operational audit row
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('90000000-0000-0000-0000-000000000001', 'USER', 'UPDATE', 'equipment', '00000000-0000-0000-0000-000000000099', '{"event":"EQUIPMENT_UPDATE"}'::jsonb);

-- shared reference audit row
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('90000000-0000-0000-0000-000000000005', 'USER', 'UPDATE', 'regions', '00000000-0000-0000-0000-000000000088', '{"event":"REGION_UPDATE"}'::jsonb);

-- facility audit row (must NOT be readable as shared reference by scoped roles)
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('90000000-0000-0000-0000-000000000005', 'USER', 'UPDATE', 'facilities', '00000000-0000-0000-0000-000000000077', '{"event":"FACILITY_UPDATE"}'::jsonb);

-- own auth event for PLATFORM_ADMIN (0005) and KEMENKES (0009)
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('90000000-0000-0000-0000-000000000005', 'USER', 'LOGIN', 'auth', '90000000-0000-0000-0000-000000000005', '{"event":"LOGIN"}'::jsonb);
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('90000000-0000-0000-0000-000000000009', 'USER', 'LOGIN', 'auth', '90000000-0000-0000-0000-000000000009', '{"event":"LOGIN"}'::jsonb);

INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('90000000-0000-0000-0000-000000000006', 'USER', 'LOGIN', 'auth', '90000000-0000-0000-0000-000000000006', '{"event":"LOGIN"}'::jsonb);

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
SELECT ok((SELECT count(*) >= 1 FROM public.audit_log WHERE table_name = 'regions'), 'kemenkes can read shared reference audit rows');
SELECT ok((SELECT count(*) >= 1 FROM public.audit_log WHERE table_name = 'auth' AND user_id = '90000000-0000-0000-0000-000000000009'), 'kemenkes can read own auth event');
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'auth' AND user_id = '90000000-0000-0000-0000-000000000005'), 0, 'kemenkes cannot read other user auth event');

-- DINAS/Facility/Field engineer/inactive/anonymous denied.
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log), 0, 'facility admin cannot read audit log');

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log), 0, 'dinas cannot read audit log');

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
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'auth' AND user_id = '90000000-0000-0000-0000-000000000009'), 0, 'platform admin (non-super) cannot read other user auth event');
SELECT ok((SELECT count(*) >= 1 FROM public.audit_log WHERE table_name = 'auth' AND user_id = '90000000-0000-0000-0000-000000000006'), 'platform admin (non-super) can read own auth event');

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
