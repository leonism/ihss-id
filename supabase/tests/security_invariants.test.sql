-- IHSS security invariants.
-- Run with: supabase test db
--
-- These assertions encode the security properties the remote remediation must
-- satisfy. They pass on the canonical clean-room and skip the remote-only
-- checks when the legacy `audit.logs` partitioned table is absent.
--
-- Local pgTAP does NOT validate the hosted project. Remote validation requires
-- the clone probe matrix in docs/REMOTE_SECURITY_REMEDIATION_PLAN.md.

BEGIN;
SELECT plan(6);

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
SELECT CASE
  WHEN to_regclass('audit.logs') IS NULL
    THEN skip('audit.logs absent; remote-only partition RLS check', 1)
  ELSE is(
    (SELECT count(*)::int
       FROM pg_class c
       JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'audit'
        AND c.relkind = 'r'
        AND NOT c.relrowsecurity),
    0,
    'all audit tables have RLS enabled'
  )
END;

-- 6. Remote-only: anon/authenticated have no audit table grants (skip on canonical).
SELECT CASE
  WHEN to_regclass('audit.logs') IS NULL
    THEN skip('audit.logs absent; remote-only audit grant check', 1)
  ELSE is(
    (SELECT count(*)::int
       FROM information_schema.role_table_grants
      WHERE table_schema = 'audit'
        AND grantee IN ('anon', 'authenticated')),
    0,
    'anon and authenticated have no audit table grants'
  )
END;

SELECT * FROM finish();
ROLLBACK;
