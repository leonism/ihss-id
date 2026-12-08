# Phase 3.3-B Security Traceability (F-01..F-14)

Status: design/verification artifact. No production remediation applied.

| Finding | Evidence (read-only) | Proposed remediation | Fixture/test | Positive/negative regression | Rollback | Clone verification | Approval |
|---|---|---|---|---|---|---|---|
| F-01 anon read `system_settings` | `grants` PUBLIC/anon SELECT; role probe returned 1 row (2026-12-09) | Revoke anon/authenticated; deny-by-default RLS | `supabase/tests_legacy/legacy_security_regression.test.sql` (F-01) | anon read allowed before / 42501 after | re-grant only with approved policy | rerun probe matrix on clone | security + data owner |
| F-02 anon read `products` | anon SELECT; probe returned rows | Revoke anon; tighten policy | legacy fixture (F-02) | anon read allowed before / 42501 after | restore grant/policy | clone probe | security owner |
| F-03 broad catalog writes | authenticated ALL on catalog tables | revoke broad grants; role-scoped policies | legacy fixture (F-03) | authenticated write before / 42501 after | restore policy | clone CRUD matrix | product/security |
| F-04 permissive `public.audit_logs` read | `USING (true)` SELECT policy | drop permissive policy; scoped policy | legacy fixture (F-04) | unauthorized auth read before / denied after; admin still reads | recreate policy | clone role probes | security |
| F-05 broad default table grants | table_privileges for anon/authenticated | revoke default/public grants; least privilege | covered by F-01/F-02/F-03 + design SQL | grant-present/absent checks | re-grant reviewed set | clone privilege audit | security |
| F-06 audit child RLS disabled | 24 children `rowsecurity=false`, parent true | enable RLS on all children; no child policies; parent-only access | legacy fixture (F-06) + `security_invariants.test.sql` synthetic partition | child readable with grant before / denied after RLS; USAGE revoke blocks | disable RLS / restore grants | clone direct-child probes | security/DBA |
| F-07 SECURITY DEFINER EXECUTE | 15 functions EXECUTE to PUBLIC/anon/authenticated | revoke PUBLIC/anon/authenticated; keep only required callers; trigger funcs no RPC | legacy fixture (F-07) | anon execute before / denied after | grant reviewed caller | clone RPC/SQL probes | security |
| F-08 mutable search_path | 9 functions no `proconfig` | `ALTER FUNCTION ... SET search_path=pg_catalog,public` | legacy fixture (F-08) + clean-room invariant | mutable before / pinned after | reset search_path | clone behavior test | DBA |
| F-09 audit schema USAGE | anon/authenticated/service_role USAGE on `audit` | revoke USAGE from anon/authenticated; grant only required | legacy fixture (F-06 schema revoke) | access blocked after revoke | grant USAGE | clone | security |
| F-10 leaked-password protection | dashboard-reported disabled (not SQL-verifiable) | enable in Supabase Auth config | **no automated test** (config) | n/a | disable setting | manual checklist | project owner |
| F-11 unindexed FKs / partition key hygiene | 42/50 FKs unindexed (advisor) | add indexes; plan bigint/partition maintenance | **no automated test** | n/a | drop index | clone EXPLAIN/load | DBA |
| F-12 duplicate audit trigger families | two trigger families; 1427 vs 3696 rows | reconcile after row-level comparison; no drop now | **no automated test** (needs clone data) | n/a | keep both | clone row-diff | data owner |
| F-13 security-invoker views | views run as invoker | keep as-is | **no automated test** (low risk) | n/a | n/a | clone | none |
| F-14 permissive `audit.logs` parent SELECT | 2 permissive policies; OR behavior | drop `Authenticated users can view audit logs`; scoped policy only | legacy fixture (F-14) | unauthorized auth reads before / denied after; admin reads | recreate policy | clone role probe | security |

## Coverage notes
- Clean-room CI: `supabase/tests/security_invariants.test.sql` (11 assertions) runs with canonical schema.
- Legacy fixture: `supabase/tests_legacy/legacy_security_regression.test.sql` (18 assertions) runs only on disposable local DB via `scripts/test-legacy-security-fixture.sh`.
- No test claims production state.
