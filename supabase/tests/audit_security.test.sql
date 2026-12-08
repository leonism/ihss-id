BEGIN;
SELECT plan(19);

-- The one permitted NULL-subject event has a complete, privacy-preserving shape.
INSERT INTO public.audit_log (
  user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id, ip_address, user_agent
) VALUES (
  NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, NULL,
  jsonb_build_object(
    'event', 'LOGIN_FAILURE',
    'reason', 'unknown_identifier',
    'identifier_fingerprint', repeat('a', 64)
  ),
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

-- PostgreSQL CHECK constraints accept UNKNOWN, so each nullable predicate is tested explicitly.
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data, request_id)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, NULL, '00000000-0000-0000-0000-000000000002')$$,
  '23514'
);
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data, request_id)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{"reason":"unknown_identifier","identifier_fingerprint":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'::jsonb, '00000000-0000-0000-0000-000000000003')$$,
  '23514'
);
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data, request_id)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{"event":"LOGIN_FAILURE","reason":"unknown_identifier"}'::jsonb, '00000000-0000-0000-0000-000000000004')$$,
  '23514'
);
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data, request_id)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{"event":"LOGIN_FAILURE","reason":"unknown_identifier","identifier_fingerprint":"not-a-digest"}'::jsonb, '00000000-0000-0000-0000-000000000005')$$,
  '23514'
);
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data, request_id)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{"event":"LOGIN_FAILURE","reason":"arbitrary","identifier_fingerprint":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'::jsonb, '00000000-0000-0000-0000-000000000006')$$,
  '23514'
);
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data, request_id)
    VALUES (NULL, 'USER', 'LOGIN', 'auth', NULL, '{"event":"LOGIN_FAILURE","reason":"unknown_identifier","identifier_fingerprint":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'::jsonb, '00000000-0000-0000-0000-000000000007')$$,
  '23514'
);
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data, request_id)
    VALUES (NULL, 'SYSTEM', 'UPDATE', 'auth', NULL, '{"event":"LOGIN_FAILURE","reason":"unknown_identifier","identifier_fingerprint":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'::jsonb, '00000000-0000-0000-0000-000000000008')$$,
  '23514'
);
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data, request_id)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'equipment', NULL, '{"event":"LOGIN_FAILURE","reason":"unknown_identifier","identifier_fingerprint":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'::jsonb, '00000000-0000-0000-0000-000000000009')$$,
  '23514'
);
SELECT throws_ok(
  $INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data, request_id)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{"event":"LOGIN_FAILURE","reason":"unknown_identifier","identifier_fingerprint":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'::jsonb, NULL)$,
  '23514'
);
SELECT throws_ok(
  $INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, before_data, after_data, request_id)
    VALUES (NULL, 'SYSTEM', 'LOGIN', 'auth', NULL, '{"unexpected":"before"}'::jsonb, '{"event":"LOGIN_FAILURE","reason":"unknown_identifier","identifier_fingerprint":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'::jsonb, '00000000-0000-0000-0000-000000000010')$,
  '23514'
);

-- Prepare audit rows with application-profile IDs (audit_log.user_id references public.users.id).
UPDATE public.users SET is_super_admin = true
WHERE auth_user_id = '90000000-0000-0000-0000-000000000005';

INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000001', 'USER', 'UPDATE', 'equipment', '00000000-0000-0000-0000-000000000099', '{"event":"EQUIPMENT_UPDATE"}'::jsonb);

INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000005', 'USER', 'UPDATE', 'regions', '10000000-0000-0000-0000-000000000001', '{"event":"REGION_UPDATE"}'::jsonb);

INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000009', 'USER', 'LOGIN', 'auth', 'a1000000-0000-0000-0000-000000000009', '{"event":"LOGIN"}'::jsonb);

INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
VALUES ('a1000000-0000-0000-0000-000000000001', 'USER', 'LOGIN', 'auth', 'a1000000-0000-0000-0000-000000000001', '{"event":"LOGIN"}'::jsonb);

-- Super-admin can read all audit rows.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok((SELECT count(*) >= 5 FROM public.audit_log), 'super-admin can read all audit log rows');

-- Kemenkes can read shared reference events and its own auth events, but not other users' operational/auth events.
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000009';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'equipment'), 0, 'Kemenkes cannot read tenant-specific equipment audit rows');
SELECT is((SELECT count(*)::int FROM public.audit_log WHERE table_name = 'auth' AND user_id <> 'a1000000-0000-0000-0000-000000000009'), 0, 'Kemenkes cannot read another user auth event');
SELECT ok((SELECT count(*) >= 1 FROM public.audit_log WHERE table_name = 'auth' AND user_id = 'a1000000-0000-0000-0000-000000000009'), 'Kemenkes can read its own auth events');
SELECT ok((SELECT count(*) >= 1 FROM public.audit_log WHERE table_name = 'regions'), 'Kemenkes can read shared reference-data events');

-- Ordinary Platform Admin does not get full or direct audit access.
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000006';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log), 0, 'ordinary Platform Admin cannot read audit log');

-- Facility Admin has no direct audit access.
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_log), 0, 'Facility Admin cannot read audit log');

-- Kemenkes remains read-only; app roles cannot insert audit rows directly.
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000009';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok(
  $$INSERT INTO public.audit_log (user_id, actor_type, action, table_name, record_id, after_data)
    VALUES (NULL,'SYSTEM','LOGIN','auth',NULL,'{"event":"LOGIN_FAILURE","reason":"unknown_identifier","identifier_fingerprint":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'::jsonb)$$,
  '42501'
);

SELECT * FROM finish();
ROLLBACK;
