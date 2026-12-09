# Phase 3.3-B Security Traceability (F-01..F-14)

Status: design/verification artifact. No production remediation applied.

| Finding | Evidence (read-only) | Proposed remediation | Fixture/test | Positive/negative regression | Rollback | Clone verification | Approval |
|---|---|---|---|---|---|---|---|
| F-01 anon read `system_settings` | `grants` PUBLIC/anon SELECT; role probe returned 1 row (2026-12-09) | Revoke anon/authenticated; deny-by-default RLS | `supabase/tests_legacy/legacy_security_regression.test.sql` (F-01) | anon read allowed before / 42501 after | re-grant only with approved policy | rerun probe matrix on clone | security + data owner |
| F-02 anon read `products` | anon SELECT; probe returned rows | Revoke anon; tighten policy | legacy fixture (F-02) | anon read allowed before / 42501 after | restore grant/policy | clone probe | security owner |
| F-03 broad catalog writes | authenticated ALL on catalog tables | preserve required INSERT ACL and enforce role-specific RLS | legacy fixture (F-03) | vendor write succeeds before; vendor write is denied by RLS while INSERT ACL remains; approved catalog admin succeeds | restore prior policy set | clone CRUD matrix on exact legacy tables | product/security |
| F-04 permissive `public.audit_logs` read | `USING (true)` SELECT policy | drop permissive policy; scoped policy | legacy fixture (F-04) | unauthorized auth read before / denied after; admin still reads | recreate policy | clone role probes | security |
| F-05 broad default table grants | table_privileges for anon/authenticated | revoke broad role grants; explicitly review PUBLIC ACLs and default privileges | dedicated INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER ACL assertions on fixture products, plus append-only audit-table write restrictions | broad grants reproduced; anon grant removed; PUBLIC ACL checked separately | re-grant reviewed set | full table/schema/function/sequence ACL export and clone privilege audit | security |
| F-06 audit child RLS disabled | 24 children `rowsecurity=false`, parent true | enable RLS on all children; no child policies; parent-only access | legacy fixture (F-06) + canonical synthetic partition invariant | child readable with direct grant before / zero rows after RLS; schema USAGE revoke blocks direct access | disable RLS / restore grants | all 24 child partitions and parent query probes on clone | security/DBA |
| F-07 SECURITY DEFINER EXECUTE | 15 functions EXECUTE to PUBLIC/anon/authenticated; `set_audit_context(text,text)` is the request-metadata trust boundary | revoke untrusted EXECUTE; retain only a verified trusted service_role boundary; do not bulk-revoke RLS helpers | legacy fixture exercises the setter and trigger path only | untrusted caller-supplied IP and user-agent reproduced in both audit paths; actor remains `auth.uid()`; untrusted EXECUTE revoked; trusted service_role metadata and both trigger writers remain operational | restore only previously approved caller grants | function-by-function EXECUTE and audit metadata probes on clone | security |
| F-08 mutable search_path | 9 identified functions without pinned `proconfig` | review each exact definition and pin a safe path per function; qualify sequence/schema references | **partial fixture only:** `get_auth_role()` sentinel; the other eight remote functions are not reproduced | sentinel mutable-before/pinned-after; no coverage claim for the other eight | restore each previous function setting | exact-definition clone review for all nine functions, dependency/RLS/trigger behavior tests | DBA |
| F-09 audit schema USAGE | anon/authenticated/service_role USAGE on `audit` | revoke USAGE from anon/authenticated; grant only required | dedicated `has_schema_privilege` assertions for both roles in legacy fixture | both roles have USAGE before and neither has it after | grant USAGE only to an approved caller | clone schema-ACL and parent/child access probes | security |
| F-10 leaked-password protection | dashboard-reported disabled (not SQL-verifiable) | enable in Supabase Auth config | **no automated test** (config) | n/a | disable setting | manual checklist | project owner |
| F-11 unindexed FKs / partition key hygiene | 42/50 FKs unindexed (advisor) | add indexes; plan bigint/partition maintenance | **no automated test** | n/a | drop index | clone EXPLAIN/load | DBA |
| F-12 duplicate audit trigger families | `audit.capture_change()` and `public.handle_audit_log()`; remote row totals differ (historical snapshot) | preserve both until row-level reconciliation and owner approval; do not drop either family | fixture attaches both triggers to one mutation target | one mutation is verified in both fixture audit tables; does not explain historical row-count divergence | preserve both trigger families | row-level event correlation, duplicate detection, and retention reconciliation on an approved clone | data owner |
| F-13 security-invoker views | views run as invoker | keep as-is | **no automated test** (low risk) | n/a | n/a | clone | none |
| F-14 permissive `audit.logs` parent SELECT | 2 permissive policies; OR behavior | drop `Authenticated users can view audit logs`; scoped policy only | legacy fixture (F-14) | unauthorized auth reads before / denied after; admin reads | recreate policy | clone role probe | security |

## Coverage notes

- Canonical clean-room CI: `supabase/tests/security_invariants.test.sql` (11 assertions) remains separate from this legacy fixture.
- Legacy fixture: `supabase/tests_legacy/legacy_security_regression.test.sql` declares and contains **50 pgTAP assertion calls**. It runs only through `scripts/test-legacy-security-fixture.sh`, which provisions a disposable PostgreSQL 17 container with no published port and destroys it on exit.
- Runner safety tests reject missing opt-in, URL arguments, caller-supplied database URL variables, remote Docker host/context overrides, a configured remote Docker endpoint, wrong database names, PostgreSQL versions other than 17, non-empty fixture databases, and an unavailable local Docker daemon. The runner requires a local Unix-socket endpoint.
- F-08 is deliberately partial: only the fixture sentinel `get_auth_role()` receives before/after search-path assertions. The remaining eight remote functions require exact-definition clone verification.
- F-10 (Auth leaked-password protection), F-11 (index/performance changes), and F-13 (view security-invoker configuration) remain manual hosted-configuration or clone-verification items. No automated coverage is claimed for them.
- F-12 proves that the synthetic fixture invokes both historical trigger families for one mutation. It does not resolve or reconcile the production row-count discrepancy.
- No test claims production state or authorizes a hosted change.


## Phase 3.3-C harness (synthetic-verified; no real clone)
- `supabase/scripts/verify_phase_3_3_b_clone.sql`: READ ONLY transaction; catalog evidence for F-01..F-09/F-11..F-14; F-10 manual.
- `scripts/render-clone-verification-report.py`: evaluates baseline/remediated statuses; emits sanitized JSON+MD.
- `scripts/run-phase-3-3-b-clone-verification.sh`: fail-closed (opt-in, alnum ref, no prod ref, direct host only, sslmode=verify-full+root CA, no URL password, pgpass 0600 temp file, no generic PG env, PG17/identity preflight, read-only SQL).
- `scripts/test-clone-verification-runner.sh`: guard negative tests pass locally.
- `scripts/test-clone-verification-fixture.sh`: disposable PG17 synthetic baseline+remediated fixture (CI).
- Real clone: NOT VERIFIED. Backup/restore: NOT VERIFIED. F-10: MANUAL_REQUIRED.
