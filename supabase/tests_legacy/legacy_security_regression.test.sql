-- Legacy remote security regression (isolated fixture only).
-- Run with: psql ... -f supabase/tests_legacy/legacy_security_regression.test.sql
-- or via scripts/test-legacy-security-fixture.sh against a disposable local DB.
-- DO NOT run against canonical clean-room or hosted Supabase.

\ir legacy_remote_security_fixture.sql

BEGIN;
SELECT plan(50);

-- F-01 anon can read system_settings (legacy exposure) / remediation removes it.
GRANT SELECT ON public.system_settings TO anon; -- ensure legacy state
SET LOCAL ROLE anon;
SELECT ok((SELECT count(*) = 1 FROM public.system_settings), 'F-01 legacy: anon can read system_settings (exposure reproduced)');
RESET ROLE;
REVOKE SELECT ON public.system_settings FROM anon;
SET LOCAL ROLE anon;
SELECT throws_ok($sql$SELECT count(*) FROM public.system_settings$sql$, '42501', NULL, 'F-01 fixed: anon denied system_settings');
RESET ROLE;

-- F-02 anon can read products / remediation denies.
GRANT SELECT ON public.products TO anon;
DROP POLICY IF EXISTS products_public_read ON public.products;
CREATE POLICY products_public_read ON public.products FOR SELECT TO PUBLIC USING (true);
SET LOCAL ROLE anon;
SELECT ok((SELECT count(*) = 1 FROM public.products), 'F-02 legacy: anon can read products (exposure reproduced)');
RESET ROLE;
REVOKE SELECT ON public.products FROM anon;
DROP POLICY IF EXISTS products_public_read ON public.products;
SET LOCAL ROLE anon;
SELECT throws_ok($sql$SELECT count(*) FROM public.products$sql$, '42501', NULL, 'F-02 fixed: anon denied products');
RESET ROLE;

-- F-05: dedicated table-ACL regression, separate from row-policy checks.
SELECT ok(has_table_privilege('anon', 'public.products', 'INSERT'), 'F-05 legacy: anon has INSERT on products');
SELECT ok(has_table_privilege('anon', 'public.products', 'TRUNCATE'), 'F-05 legacy: anon has TRUNCATE on products');
SELECT ok(has_table_privilege('authenticated', 'public.products', 'DELETE'), 'F-05 legacy: authenticated has DELETE on products');
SELECT ok(has_table_privilege('authenticated', 'public.products', 'TRIGGER'), 'F-05 legacy: authenticated has TRIGGER on products');
SELECT ok(has_table_privilege('anon', 'public.products', 'REFERENCES'), 'F-05 legacy: anon has REFERENCES on products');
SELECT ok(has_table_privilege('authenticated', 'public.products', 'UPDATE'), 'F-05 legacy: authenticated has UPDATE on products');
SELECT ok(NOT has_table_privilege('anon', 'public.audit_logs', 'UPDATE'), 'F-05 fixture: anon cannot UPDATE append-only audit evidence');
SELECT ok(NOT has_table_privilege('authenticated', 'public.audit_logs', 'DELETE'), 'F-05 fixture: authenticated cannot DELETE append-only audit evidence');
SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    CROSS JOIN LATERAL aclexplode(COALESCE(c.relacl, acldefault('r', c.relowner))) a
    WHERE n.nspname = 'public' AND c.relname = 'products' AND a.grantee = 0
  ),
  'F-05 fixture: products has no explicit PUBLIC ACL'
);
REVOKE ALL ON public.products FROM anon;
SELECT ok(NOT has_table_privilege('anon', 'public.products', 'INSERT'), 'F-05 fixed: anon no longer has product INSERT');

-- F-03: prove the write succeeds under the legacy policy, then fails because of RLS
-- while the INSERT ACL remains present. An approved catalog admin remains able to write.
SELECT ok(has_table_privilege('authenticated', 'public.products', 'INSERT'), 'F-03 setup: authenticated has INSERT ACL');
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT lives_ok($sql$INSERT INTO public.products(id,name) VALUES (98,'legacy vendor write')$sql$, 'F-03 legacy: authenticated vendor can write products');
RESET ROLE;
DROP POLICY IF EXISTS products_authenticated_all ON public.products;
CREATE POLICY products_read_authenticated ON public.products FOR SELECT TO authenticated USING (true);
CREATE POLICY products_insert_admin_only ON public.products FOR INSERT TO authenticated
  WITH CHECK (public.get_auth_role() = 'thc_admin');
SELECT ok(has_table_privilege('authenticated', 'public.products', 'INSERT'), 'F-03 fixed: INSERT ACL remains, so the next denial tests RLS');
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok($sql$INSERT INTO public.products(id,name) VALUES (99,'unauthorized vendor write')$sql$, '42501', NULL, 'F-03 fixed: vendor write denied by RLS');
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT lives_ok($sql$INSERT INTO public.products(id,name) VALUES (100,'approved admin write')$sql$, 'F-03 fixed: approved catalog administrator can write');
RESET ROLE;

-- F-04 public.audit_logs permissive read.
INSERT INTO public.audit_logs(actor_id, action, table_name, record_id)
VALUES ('90000000-0000-0000-0000-000000000001','UPDATE','products','1');
GRANT SELECT ON public.audit_logs TO authenticated;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok((SELECT count(*) > 0 FROM public.audit_logs), 'F-04 legacy: unauthorized authenticated can read public.audit_logs');
RESET ROLE;
DROP POLICY IF EXISTS audit_logs_read_all ON public.audit_logs;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.audit_logs), 0, 'F-04 fixed: unauthorized authenticated cannot read public.audit_logs');
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok((SELECT count(*) > 0 FROM public.audit_logs), 'F-04 fixed: approved admin can read public.audit_logs');
RESET ROLE;

-- F-14 audit.logs permissive parent policy.
INSERT INTO audit.logs(actor_id, action, target_table, created_at)
VALUES ('90000000-0000-0000-0000-000000000001','INSERT','distribution_logs','2026-05-01T00:00:00Z');
GRANT USAGE ON SCHEMA audit TO authenticated;
GRANT SELECT ON audit.logs TO authenticated;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok((SELECT count(*) > 0 FROM audit.logs), 'F-14 legacy: permissive parent policy exposes audit.logs to unauthorized authenticated');
RESET ROLE;
DROP POLICY IF EXISTS "Authenticated users can view audit logs" ON audit.logs;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM audit.logs), 0, 'F-14 fixed: unauthorized authenticated cannot read audit.logs');
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok((SELECT count(*) > 0 FROM audit.logs), 'F-14 fixed: approved admin can read audit.logs via parent');
RESET ROLE;

-- F-09 schema ACLs are distinct from table ACLs.
SELECT ok(has_schema_privilege('anon', 'audit', 'USAGE'), 'F-09 legacy: anon has audit schema USAGE');
SELECT ok(has_schema_privilege('authenticated', 'audit', 'USAGE'), 'F-09 legacy: authenticated has audit schema USAGE');

-- F-06 child partition direct access.
REVOKE ALL ON audit.logs FROM anon, authenticated;
REVOKE USAGE ON SCHEMA audit FROM anon, authenticated;
GRANT USAGE ON SCHEMA audit TO anon;
GRANT SELECT ON audit.logs_2026_05 TO anon; -- accidental grant simulation
SET LOCAL ROLE anon;
SELECT ok((SELECT count(*) > 0 FROM audit.logs_2026_05), 'F-06 legacy: child readable when RLS disabled and granted');
RESET ROLE;
ALTER TABLE audit.logs_2026_05 ENABLE ROW LEVEL SECURITY;
SET LOCAL ROLE anon;
SELECT is((SELECT count(*)::int FROM audit.logs_2026_05), 0, 'F-06 fixed: child denies when RLS enabled without policies');
RESET ROLE;
REVOKE USAGE ON SCHEMA audit FROM anon;
SELECT ok(NOT has_schema_privilege('anon', 'audit', 'USAGE'), 'F-09 fixed: anon audit schema USAGE revoked');
SELECT ok(NOT has_schema_privilege('authenticated', 'audit', 'USAGE'), 'F-09 fixed: authenticated audit schema USAGE revoked');
SET LOCAL ROLE anon;
SELECT throws_ok($sql$SELECT count(*) FROM audit.logs_2026_05$sql$, '42501', NULL, 'F-06 fixed: schema USAGE revoke blocks direct child access');
RESET ROLE;

-- F-07: execute the exposed SECURITY DEFINER metadata setter, mutate a row,
-- and inspect what both audit trigger families actually persist.
SELECT ok(has_function_privilege('anon', 'public.set_audit_context(text,text)', 'EXECUTE'), 'F-07 legacy: anon can execute set_audit_context');
SELECT ok(has_function_privilege('authenticated', 'public.set_audit_context(text,text)', 'EXECUTE'), 'F-07 legacy: authenticated can execute set_audit_context');

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT public.set_audit_context('203.0.113.77', 'f07-spoofed-agent');
INSERT INTO public.distribution_logs(note) VALUES ('f07-spoof-attempt');
RESET ROLE;

SELECT is(
  (SELECT host(client_ip) FROM audit.logs WHERE post_state->>'note' = 'f07-spoof-attempt' ORDER BY created_at DESC LIMIT 1),
  '203.0.113.77',
  'F-07 legacy: caller-controlled IP is written to audit metadata'
);
SELECT is(
  (SELECT user_agent FROM audit.logs WHERE post_state->>'note' = 'f07-spoof-attempt' ORDER BY created_at DESC LIMIT 1),
  'f07-spoofed-agent',
  'F-07 legacy: caller-controlled user agent is written to audit metadata'
);
SELECT is(
  (SELECT actor_id::text FROM audit.logs WHERE post_state->>'note' = 'f07-spoof-attempt' ORDER BY created_at DESC LIMIT 1),
  '90000000-0000-0000-0000-000000000002',
  'F-07: actor remains derived from auth.uid rather than supplied request metadata'
);
SELECT ok(
  EXISTS (SELECT 1 FROM public.audit_logs WHERE table_name = 'distribution_logs' AND new_data->>'note' = 'f07-spoof-attempt'),
  'F-12 fixture: second audit trigger family writes public.audit_logs'
);
SELECT ok(
  EXISTS (SELECT 1 FROM audit.logs WHERE target_table = 'distribution_logs' AND post_state->>'note' = 'f07-spoof-attempt'),
  'F-12 fixture: first audit trigger family writes audit.logs'
);

REVOKE ALL ON FUNCTION public.set_audit_context(text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_audit_context(text,text) TO service_role;
SELECT ok(NOT has_function_privilege('anon', 'public.set_audit_context(text,text)', 'EXECUTE'), 'F-07 fixed: anon cannot execute set_audit_context');
SELECT ok(NOT has_function_privilege('authenticated', 'public.set_audit_context(text,text)', 'EXECUTE'), 'F-07 fixed: authenticated cannot execute set_audit_context');
SELECT ok(has_function_privilege('service_role', 'public.set_audit_context(text,text)', 'EXECUTE'), 'F-07 fixed: trusted service_role retains execution');

-- Trigger writes still work after the untrusted metadata RPC grant is revoked.
SET LOCAL app.client_ip = '';
SET LOCAL app.user_agent = '';
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
INSERT INTO public.distribution_logs(note) VALUES ('f07-trigger-still-writes');
RESET ROLE;
SELECT ok(
  EXISTS (SELECT 1 FROM audit.logs WHERE post_state->>'note' = 'f07-trigger-still-writes'),
  'F-07 fixed: audit.logs trigger still writes after RPC revoke'
);
SELECT ok(
  EXISTS (SELECT 1 FROM public.audit_logs WHERE new_data->>'note' = 'f07-trigger-still-writes'),
  'F-07 fixed: public.audit_logs trigger still writes after RPC revoke'
);
SELECT ok(
  (SELECT client_ip IS NULL AND user_agent IS NULL FROM audit.logs WHERE post_state->>'note' = 'f07-trigger-still-writes' ORDER BY created_at DESC LIMIT 1),
  'F-07 fixed: request metadata is absent when no trusted context was supplied'
);

-- Trusted server-side path remains able to set request metadata and write audit evidence.
SET LOCAL ROLE service_role;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'service_role';
SELECT public.set_audit_context('198.51.100.44', 'trusted-server-agent');
INSERT INTO public.distribution_logs(note) VALUES ('f07-trusted-context');
RESET ROLE;
SELECT is(
  (SELECT client_ip::text FROM audit.logs WHERE post_state->>'note' = 'f07-trusted-context' ORDER BY created_at DESC LIMIT 1),
  '198.51.100.44/32',
  'F-07 fixed: trusted service_role context records server-supplied IP'
);
SELECT is(
  (SELECT user_agent FROM audit.logs WHERE post_state->>'note' = 'f07-trusted-context' ORDER BY created_at DESC LIMIT 1),
  'trusted-server-agent',
  'F-07 fixed: trusted service_role context records server-supplied user agent'
);
SELECT is(
  (SELECT actor_id::text FROM audit.logs WHERE post_state->>'note' = 'f07-trusted-context' ORDER BY created_at DESC LIMIT 1),
  '90000000-0000-0000-0000-000000000001',
  'F-07 fixed: trusted-context actor remains auth.uid'
);

-- F-08 fixture coverage is intentionally partial: get_auth_role() is the
-- sentinel. The other eight remote functions require exact-definition clone verification.
SELECT ok((SELECT proconfig IS NULL FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='get_auth_role' AND pg_get_function_identity_arguments(p.oid)=''), 'F-08 legacy: get_auth_role has mutable search_path');
ALTER FUNCTION public.get_auth_role() SET search_path = pg_catalog, public;
SELECT ok((SELECT EXISTS (SELECT 1 FROM unnest(proconfig) c WHERE c LIKE 'search_path=%') FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='get_auth_role' AND pg_get_function_identity_arguments(p.oid)=''), 'F-08 fixed: get_auth_role search_path pinned');

SELECT * FROM finish();
ROLLBACK;
