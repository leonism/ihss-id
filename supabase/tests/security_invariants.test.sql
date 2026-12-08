-- IHSS security invariants.
-- Run with: supabase test db
--
-- These assertions encode the security properties the remote remediation must
-- satisfy. They pass on the canonical clean-room and skip the remote-only
-- checks when the legacy `audit.logs` partitioned table is absent.
--
-- The partition block builds a throwaway schema inside this transaction to
-- prove the PostgreSQL behaviour that makes F-06 a real risk. Everything is
-- rolled back.
--
-- Local pgTAP does NOT validate the hosted project. Remote validation requires
-- the clone probe matrix in docs/REMOTE_SECURITY_REMEDIATION_PLAN.md.

BEGIN;
SELECT plan(11);

-- ---------------------------------------------------------------------------
-- Canonical invariants
-- ---------------------------------------------------------------------------

-- 1. Every public base table has RLS enabled.
SELECT is(
  (SELECT count(*)::int
     FROM pg_class c
     JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'
      AND NOT c.relrowsecurity),
  0,
  'all public base tables have RLS enabled'
);

-- 2. anon has no table privileges in public.
SELECT is(
  (SELECT count(*)::int
     FROM information_schema.role_table_grants
    WHERE grantee = 'anon'
      AND table_schema = 'public'),
  0,
  'anon has no public table grants'
);

-- 3. Every public SECURITY DEFINER function pins search_path.
SELECT is(
  (SELECT count(*)::int
     FROM pg_proc p
     JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef
      AND (p.proconfig IS NULL
           OR NOT EXISTS (
                SELECT 1 FROM unnest(p.proconfig) cfg
                 WHERE cfg LIKE 'search_path=%'
              ))),
  0,
  'every public SECURITY DEFINER function pins search_path'
);

-- 4. anon cannot execute any public SECURITY DEFINER function.
SELECT is(
  (SELECT count(*)::int
     FROM pg_proc p
     JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef
      AND has_function_privilege('anon', p.oid, 'EXECUTE')),
  0,
  'anon cannot execute public SECURITY DEFINER functions'
);

-- 5. Remote-only: every audit table has RLS enabled (skip on canonical).
-- A set-returning function is not allowed inside CASE, so branch with WHERE.
SELECT skip('audit.logs absent; remote-only partition RLS check', 1)
 WHERE to_regclass('audit.logs') IS NULL;
SELECT is(
  (SELECT count(*)::int
     FROM pg_class c
     JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'audit'
      AND c.relkind = 'r'
      AND NOT c.relrowsecurity),
  0,
  'all audit tables have RLS enabled'
)
 WHERE to_regclass('audit.logs') IS NOT NULL;

-- 6. Remote-only: anon/authenticated have no audit table grants (skip on canonical).
SELECT skip('audit.logs absent; remote-only audit grant check', 1)
 WHERE to_regclass('audit.logs') IS NULL;
SELECT is(
  (SELECT count(*)::int
     FROM information_schema.role_table_grants
    WHERE table_schema = 'audit'
      AND grantee IN ('anon', 'authenticated')),
  0,
  'anon and authenticated have no audit table grants'
)
 WHERE to_regclass('audit.logs') IS NOT NULL;

-- ---------------------------------------------------------------------------
-- Partition authorization behaviour (synthetic, rolled back)
-- ---------------------------------------------------------------------------

DROP SCHEMA IF EXISTS sec_invariants CASCADE;
CREATE SCHEMA sec_invariants;

CREATE TABLE sec_invariants.p (
  id int,
  created_at timestamptz NOT NULL
) PARTITION BY RANGE (created_at);

CREATE TABLE sec_invariants.p_2026 PARTITION OF sec_invariants.p
  FOR VALUES FROM ('2026-01-01') TO ('2027-01-01');

INSERT INTO sec_invariants.p VALUES
  (1, '2026-05-01'),
  (2, '2026-06-01');

ALTER TABLE sec_invariants.p ENABLE ROW LEVEL SECURITY;
CREATE POLICY p_deny_anon ON sec_invariants.p FOR SELECT TO anon USING (false);

GRANT USAGE ON SCHEMA sec_invariants TO anon;
GRANT SELECT ON sec_invariants.p TO anon;
GRANT SELECT ON sec_invariants.p_2026 TO anon;

-- 7. The parent policy filters anon reads.
SET LOCAL ROLE anon;
SELECT is(
  (SELECT count(*)::int FROM sec_invariants.p),
  0,
  'parent RLS policy filters anon rows'
);

-- 8. A child with RLS disabled bypasses the parent policy (documents F-06).
SELECT is(
  (SELECT count(*)::int FROM sec_invariants.p_2026),
  2,
  'child partition without RLS bypasses the parent policy'
);
RESET ROLE;

-- 9. A child with RLS enabled and no policy denies by default.
ALTER TABLE sec_invariants.p_2026 ENABLE ROW LEVEL SECURITY;
SET LOCAL ROLE anon;
SELECT is(
  (SELECT count(*)::int FROM sec_invariants.p_2026),
  0,
  'child partition with RLS and no policy denies by default'
);
RESET ROLE;

-- 10. Revoking schema USAGE blocks direct access at the privilege layer.
REVOKE USAGE ON SCHEMA sec_invariants FROM anon;
SET LOCAL ROLE anon;
SELECT throws_ok(
  $sql$SELECT count(*) FROM sec_invariants.p$sql$,
  '42501',
  NULL,
  'revoking schema USAGE blocks direct partition access'
);
RESET ROLE;

-- ---------------------------------------------------------------------------
-- Trigger-only definer functions
-- ---------------------------------------------------------------------------

-- 11. anon cannot execute any trigger function in public.
-- Trigger functions cannot run outside trigger context, so RPC EXECUTE is
-- pure attack surface.
SELECT is(
  (SELECT count(*)::int
     FROM pg_proc p
     JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prorettype = 'trigger'::regtype
      AND has_function_privilege('anon', p.oid, 'EXECUTE')),
  0,
  'anon cannot execute any public trigger function'
);

SELECT * FROM finish();
ROLLBACK;
