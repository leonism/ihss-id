-- Legacy remote security regression (isolated fixture only).
-- Run with: psql ... -f supabase/tests_legacy/legacy_security_regression.test.sql
-- or via scripts/test-legacy-security-fixture.sh against a disposable local DB.
-- DO NOT run against canonical clean-room or hosted Supabase.

\ir legacy_remote_security_fixture.sql

BEGIN;
SELECT plan(18);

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

-- F-03 authenticated catalog write denied after policy/grant hardening.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok((SELECT count(*) >= 0 FROM public.products), 'F-03 setup: authenticated can read products under legacy grant');
RESET ROLE;
REVOKE ALL ON public.products FROM authenticated;
DROP POLICY IF EXISTS products_authenticated_all ON public.products;
CREATE POLICY products_read_authenticated ON public.products FOR SELECT TO authenticated USING (true);
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok($sql$INSERT INTO public.products(id,name) VALUES (99,'x')$sql$, '42501', NULL, 'F-03 fixed: authenticated cannot write products');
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
SET LOCAL ROLE anon;
SELECT throws_ok($sql$SELECT count(*) FROM audit.logs_2026_05$sql$, '42501', NULL, 'F-06 fixed: schema USAGE revoke blocks direct child access');
RESET ROLE;

-- F-07 set_audit_context callable by untrusted role in legacy / revoked after fix.
SELECT ok(has_function_privilege('anon', 'public.set_audit_context(text,text)', 'EXECUTE'), 'F-07 legacy: anon can execute set_audit_context');
REVOKE ALL ON FUNCTION public.set_audit_context(text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_audit_context(text,text) TO service_role;
SELECT ok(NOT has_function_privilege('anon', 'public.set_audit_context(text,text)', 'EXECUTE'), 'F-07 fixed: anon cannot execute set_audit_context');
SELECT ok(NOT has_function_privilege('authenticated', 'public.set_audit_context(text,text)', 'EXECUTE'), 'F-07 fixed: authenticated cannot execute set_audit_context');

-- F-08 mutable search_path fixed.
SELECT ok((SELECT proconfig IS NULL FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='get_auth_role' AND pg_get_function_identity_arguments(p.oid)=''), 'F-08 legacy: get_auth_role has mutable search_path');
ALTER FUNCTION public.get_auth_role() SET search_path = pg_catalog, public;
SELECT ok((SELECT EXISTS (SELECT 1 FROM unnest(proconfig) c WHERE c LIKE 'search_path=%') FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='get_auth_role' AND pg_get_function_identity_arguments(p.oid)=''), 'F-08 fixed: get_auth_role search_path pinned');

SELECT * FROM finish();
ROLLBACK;
