BEGIN;
SELECT plan(8);

-- Anonymous LOGIN_FAILURE is allowed by narrow constraint.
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

-- Non-exception null record_id must fail.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{"event":"LOGIN"}'::jsonb)$$,
  '23514'
);

SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL, 'USER', 'LOGIN', 'auth', NULL, '{"event":"LOGIN_FAILURE"}'::jsonb)$$,
  '23514'
);

-- Make UAT-ADMIN-001 a super-admin in trusted bootstrap context (no JWT claim).
UPDATE public.users SET is_super_admin = true WHERE auth_user_id = '90000000-0000-0000-0000-000000000005';

-- seed a tenant-specific operational audit row
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('90000000-0000-0000-0000-000000000001', 'USER', 'UPDATE', 'equipment', '00000000-0000-0000-0000-000000000099', '{"event":"EQUIPMENT_UPDATE"}'::jsonb);

-- seed a shared reference audit row
INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('90000000-0000-0000-0000-000000000005', 'USER', 'UPDATE', 'regions', '00000000-0000-0000-0000-000000000088', '{"event":"REGION_UPDATE"}'::jsonb);

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok((SELECT count(*) >= 3 FROM public.audit_log), 'super-admin can read audit log rows');

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000009';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is(
  (SELECT count(*)::int FROM public.audit_log WHERE table_name = 'equipment'),
  0,
  'kemenkes cannot read tenant-specific equipment audit rows'
);
SELECT ok(
  (SELECT count(*) >= 1 FROM public.audit_log WHERE table_name = 'regions'),
  'kemenkes can read shared reference audit rows'
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log), 0, 'facility admin cannot read audit log');

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000009';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,'{"event":"LOGIN_FAILURE"}'::jsonb)$$,
  '42501'
);

SELECT * FROM finish();
ROLLBACK;
