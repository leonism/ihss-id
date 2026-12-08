# Remote Security Remediation Plan — Phase 3.3-B

**Status:** Proposed only. No statement in this document has been executed against `uitozuuuvypkqdnslsij`.
**Scope:** Security findings, per-object triage, remediation strategies, execution manifest, and disposable-environment tests.
**Companion:** [object reconciliation matrix](REMOTE_OBJECT_RECONCILIATION.md), [backup and restore plan](REMOTE_BACKUP_RESTORE_PLAN.md).

Severity: **Critical** = exploitable data/privilege exposure now; **High** = exposure gated by one weak control; **Medium** = defense-in-depth or integrity; **Low** = hygiene.

## 1. Findings

### F-01 — `anon` can read `public.system_settings` — High (verified)

Evidence: `BEGIN; SET LOCAL ROLE anon; SELECT count(*) FROM public.system_settings; ROLLBACK;` returned `1`. Policy `Anon read system settings` is `SELECT` for role `anon` with `USING true`. The row exposes `timezone`, session timeout, `require_2fa=false`, `auto_lock_enabled`, and `slack_webhook_url` (currently `NULL`). A future webhook URL would be world-readable.

Remediation: drop the anon policy; restrict to `thc_admin`/`administrator`. If the app needs public bootstrap settings, expose an explicit allow-listed view, not the table.

### F-02 — `anon` can read `public.products` — Medium (verified)

Evidence: anon probe returned `106` rows. Policy `Public Read Access Products` is `SELECT` for role `PUBLIC` with `USING deleted_at IS NULL`.

Remediation: decide product-catalog visibility explicitly. If public QR scanning needs it, expose only serial/name/status through a view. Otherwise revoke.

### F-03 — Catalog tables grant `ALL` to role `PUBLIC` — High (verified)

Evidence: policies `Authenticated Manage Products`, `Authenticated Manage Categories`, `Authenticated Manage Manufacturers`, `Authenticated Manage Models` are `ALL` for role `PUBLIC` with `USING auth.role() = 'authenticated'`. Any signed-in user, regardless of role, can insert, update, and delete the product catalog and category/manufacturer/model reference data.

Remediation: replace each `ALL` policy with `thc_admin`-only write policies plus read policy; keep `anon` read only where approved.

### F-04 — Any authenticated user can read all audit logs — High (verified)

Evidence: `public.audit_logs` policy `Authenticated users can view audit logs` is `SELECT` for `authenticated` with `USING true`. Permissive policies are OR-ed, so the narrower `Admin read audit logs` policy is bypassed. Canonical `audit_log` policy is scoped; this legacy policy is not.

Remediation: drop the permissive policy. Keep an explicit role-scoped read policy. Verify no view depends on the permissive grant.

### F-05 — Full DML grants to `anon` and `authenticated` on all public tables — Medium (verified)

Evidence: `information_schema.role_table_grants` shows `DELETE,INSERT,REFERENCES,SELECT,TRIGGER,TRUNCATE,UPDATE` for `anon`, `authenticated`, and `service_role` on all 28 public tables and both views. This is the Supabase default; RLS is the only gate. The canonical contract (`verify_schema_contract.sql`) requires **zero** anon table grants and no DML on append-only tables.

Remediation: after data reconciliation, revoke `ALL` from `anon`, revoke `TRUNCATE`, `TRIGGER`, `REFERENCES` from `authenticated`, and grant only the DML the policies need. This is a contract-alignment step, not an emergency fix, because RLS currently denies where no policy exists.

### F-06 — 24 `audit.logs` child partitions have RLS disabled — Critical (defense-in-depth)

Evidence: parent RLS `true`, all 24 children RLS `false`, no child policies. Direct grants: none to `anon`/`authenticated`, so current Data API access is blocked (`42501 permission denied for table logs`). The advisory is still correct: a future grant on any child bypasses the parent policy, and partition pruning can route reads to children.

Remediation: enable RLS on every child; keep default-deny; revoke schema `USAGE` from `anon`/`authenticated`. Do not add child policies. Verify inserts still work because triggers execute as the table owner (`postgres`, `BYPASSRLS`).

### F-07 — `SECURITY DEFINER` functions executable by `anon`/`authenticated` — High

Evidence: 10 `SECURITY DEFINER` functions; 9 are callable through PostgREST RPC by `anon` and `authenticated` (the advisor count of 9 excludes the event-trigger function). `public.set_audit_context(text,text)` lets any caller set `app.client_ip` and `app.user_agent`, which `audit.capture_change()` then records as audit metadata. The actor is still derived from `auth.uid()`, so actor spoofing is not possible, but IP/user-agent evidence is forgeable.

Remediation: revoke `EXECUTE` from `PUBLIC`, `anon`, and `authenticated` on `set_audit_context`; grant `service_role` only. Revoke `anon`/`authenticated` on the four `get_auth_*`/`get_user_*` helpers only after confirming no policy needs them — policies execute as the invoker, so revoking would break RLS. **Do not bulk-revoke.** See §3.

### F-08 — Nine mutable `search_path` functions — Medium

Evidence: advisor `function_search_path_mutable` count 9. Two `SECURITY DEFINER` helpers (`get_auth_role`, `get_auth_vendor_id`) are schema-qualified internally, so the immediate exploitability is low, but the advisor rule is valid and canonical requires a pinned path on every `public` definer.

Remediation: `ALTER FUNCTION … SET search_path = pg_catalog, public;` on each. Re-run policy tests because `get_auth_role()` is used in many policies.

### F-09 — `audit` schema `USAGE` granted to `anon` and `authenticated` — Low

Evidence: `nspacl` = `postgres=UC/postgres,authenticated=U/postgres,anon=U/postgres`. No table grants, so no read path today. Usage is not needed for the app.

Remediation: `REVOKE USAGE ON SCHEMA audit FROM anon, authenticated;`.

### F-10 — Auth leaked-password protection disabled — High

Evidence: recorded as disabled in the earlier dashboard review; not independently re-read in this session because Auth configuration is not exposed through the SQL channel. This is an Auth setting, not a database object.

Remediation: enable through the approved Auth configuration process, then verify a known-breached password is rejected at sign-up and password reset. No change made.

### F-11 — Index and partition-key hygiene — Medium (performance)

Evidence: 42 foreign keys without a covering index; 24 partitions without a primary key; 106 unused indexes reported by the advisor; 96 audit indexes and 50 public indexes. Not a security exposure. Do not drop indexes based on a single observation window.

Remediation: capture `pg_stat_user_indexes` over a representative window, add FK indexes that support real query paths, and add a partition-safe key only if uniqueness semantics are agreed. Defer until after reconciliation.

### F-12 — Duplicate audit trigger families — Medium (integrity)

Evidence: `audit_capture` (`audit.capture_change()` → `audit.logs`, 1427 rows) and `audit_trigger` (`public.handle_audit_log()` → `public.audit_logs`, 3696 rows) fire on the same nine tables. Counts disagree, so at least one path is lossy or duplicated.

Remediation: replay a controlled mutation on a clone, compare both logs, then choose one canonical audit path. Do not drop either family before the comparison.

### F-13 — Views use `security_invoker` — verified good

`public.v_audit_logs` and `public.v_dashboard_stats` both have `reloptions=security_invoker=on`. They do not bypass RLS. `anon` cannot read `v_audit_logs` because it cannot read `audit.logs`. No action.

## 2. Per-partition assessment

All 24 children share the same state: RLS disabled, no primary key, no child policy, no `anon`/`authenticated` table grant, `postgres` owner. Only `logs_2026_05` holds rows (1427); the other 23 are empty.

| Group | Partitions | Rows | Risk now | Required action |
|---|---|---|---|---|
| Populated | `logs_2026_05` | 1427 | Low now, critical on any grant | Enable RLS, revoke schema usage, verify row count unchanged |
| Empty, current year | `logs_2026_01`–`2026_04`, `2026_06`–`2026_12` | 0 | Same | Enable RLS |
| Empty, next year | `logs_2027_01`–`2027_12` | 0 | Same | Enable RLS |

Do not drop empty partitions. They are forward-looking capacity created by `audit.create_monthly_partition`, and dropping them would change partition routing.

## 3. Function triage

| Function | Definer | RPC-callable | Decision | Rationale |
|---|---|---|---|---|
| `public.get_auth_facility_id()` | yes | yes | **Keep execute** for `authenticated`; revoke `anon` | Used by RLS policies; invoker needs it |
| `public.get_auth_role()` | yes | yes | **Keep execute** for `authenticated`; revoke `anon`; pin path | Used by most policies |
| `public.get_auth_vendor_id()` | yes | yes | **Keep execute** for `authenticated`; revoke `anon`; pin path | Used by vendor policies |
| `public.get_user_facility_id()` | yes | yes | **Keep execute** for `authenticated`; revoke `anon`; pin path | Helper duplicate of facility lookup |
| `public.set_audit_context(text,text)` | yes | yes | **Revoke** from `PUBLIC`, `anon`, `authenticated`; grant `service_role` | Caller-supplied IP/UA is forgeable audit evidence |
| `public.handle_audit_log()` | yes | no (trigger) | Keep; revoke all RPC execute | Trigger-only; no RPC path |
| `public.sync_equipment_serial()` | yes | no (trigger) | Keep; revoke all RPC execute | Trigger-only |
| `public.sync_maintenance_denormalized()` | yes | no (trigger) | Keep; revoke all RPC execute | Trigger-only |
| `audit.capture_change()` | yes | no (trigger) | Keep; revoke all RPC execute | Trigger-only |
| `public.rls_auto_enable()` | yes | no (event trigger) | Keep | Event trigger; not RPC-callable |
| `audit.create_monthly_partition(date)` | no | yes (PUBLIC default) | Revoke from `PUBLIC`, `anon`, `authenticated`; grant `service_role`; pin path | Maintenance function must not be public |
| `public.generate_facility_code()` | no | yes | Revoke `anon`; pin path | Not needed pre-auth |
| `public.set_updated_at()` | no | yes | Revoke from `PUBLIC`, `anon`, `authenticated`; pin path | Trigger helper |
| `public.update_products_updated_at()` | no | yes | Revoke from `PUBLIC`, `anon`, `authenticated`; pin path | Trigger helper |
| `public.update_updated_at_column()` | no | yes | Revoke from `PUBLIC`, `anon`, `authenticated`; pin path | Trigger helper |

### 3.1 Proposed SQL (not executed)

```sql
-- F-07 / F-09: remove untrusted execute paths
REVOKE EXECUTE ON FUNCTION public.set_audit_context(text, text) FROM PUBLIC, anon, authenticated;
GRANT  EXECUTE ON FUNCTION public.set_audit_context(text, text) TO service_role;

REVOKE EXECUTE ON FUNCTION audit.create_monthly_partition(date) FROM PUBLIC, anon, authenticated;
GRANT  EXECUTE ON FUNCTION audit.create_monthly_partition(date) TO service_role;

REVOKE EXECUTE ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.update_products_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.update_updated_at_column() FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE ON FUNCTION public.get_auth_facility_id() FROM anon;
REVOKE EXECUTE ON FUNCTION public.get_auth_role()        FROM anon;
REVOKE EXECUTE ON FUNCTION public.get_auth_vendor_id()   FROM anon;
REVOKE EXECUTE ON FUNCTION public.get_user_facility_id() FROM anon;

REVOKE USAGE ON SCHEMA audit FROM anon, authenticated;
```

ACL-only reversal (not a database restore):

Use this only if the change being reversed was limited to the ACLs listed in this subsection and the exact pre-change ACL state was independently captured. This restores grants only. It does not restore schema, table data, migrations, Auth identities, Storage objects, or application state. No tested database rollback exists at this phase. Do not execute this block against the live project without a separately approved change.

```sql
GRANT EXECUTE ON FUNCTION public.set_audit_context(text, text) TO PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION audit.create_monthly_partition(date) TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_updated_at() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_products_updated_at() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_auth_facility_id() TO anon;
GRANT EXECUTE ON FUNCTION public.get_auth_role()        TO anon;
GRANT EXECUTE ON FUNCTION public.get_auth_vendor_id()   TO anon;
GRANT EXECUTE ON FUNCTION public.get_user_facility_id() TO anon;
GRANT USAGE ON SCHEMA audit TO anon, authenticated;
```

### 3.2 Proposed SQL — search_path (not executed)

```sql
ALTER FUNCTION public.get_auth_role()            SET search_path = pg_catalog, public;
ALTER FUNCTION public.get_auth_vendor_id()       SET search_path = pg_catalog, public;
ALTER FUNCTION public.get_user_facility_id()     SET search_path = pg_catalog, public;
ALTER FUNCTION public.set_audit_context(text, text) SET search_path = pg_catalog, public;
ALTER FUNCTION public.generate_facility_code()   SET search_path = pg_catalog, public;
ALTER FUNCTION public.set_updated_at()           SET search_path = pg_catalog, public;
ALTER FUNCTION public.update_products_updated_at() SET search_path = pg_catalog, public;
ALTER FUNCTION public.update_updated_at_column() SET search_path = pg_catalog, public;
ALTER FUNCTION audit.create_monthly_partition(date) SET search_path = pg_catalog, public, audit;
```

Rollback:

```sql
ALTER FUNCTION public.get_auth_role()            RESET search_path;
ALTER FUNCTION public.get_auth_vendor_id()       RESET search_path;
ALTER FUNCTION public.get_user_facility_id()     RESET search_path;
ALTER FUNCTION public.set_audit_context(text, text) RESET search_path;
ALTER FUNCTION public.generate_facility_code()   RESET search_path;
ALTER FUNCTION public.set_updated_at()           RESET search_path;
ALTER FUNCTION public.update_products_updated_at() RESET search_path;
ALTER FUNCTION public.update_updated_at_column() RESET search_path;
ALTER FUNCTION audit.create_monthly_partition(date) RESET search_path;
```

### 3.3 Proposed SQL — partition RLS (not executed)

```sql
ALTER TABLE audit.logs_2026_01 ENABLE ROW LEVEL SECURITY;
-- … repeat for all 24 children …
ALTER TABLE audit.logs_2027_12 ENABLE ROW LEVEL SECURITY;
```

Rollback: `ALTER TABLE audit.logs_YYYY_MM DISABLE ROW LEVEL SECURITY;` per child.

Verification before/after: `SELECT count(*) FROM audit.logs;` must remain `1427`; insert a test row on a clone and confirm it lands in `logs_2026_05` (or the correct month).

### 3.4 Proposed SQL — policy remediation (not executed)

```sql
DROP POLICY "Anon read system settings" ON public.system_settings;
DROP POLICY "Authenticated users can view audit logs" ON public.audit_logs;
DROP POLICY "Authenticated Manage Products"      ON public.products;
DROP POLICY "Authenticated Manage Categories"    ON public.product_categories;
DROP POLICY "Authenticated Manage Manufacturers" ON public.product_manufacturers;
DROP POLICY "Authenticated Manage Models"        ON public.product_models;
```

Replacement write policies (example for products; repeat per table):

```sql
CREATE POLICY "thc_admin manage products" ON public.products
  FOR ALL TO authenticated
  USING ((get_auth_role())::text = ANY (ARRAY['thc_admin','administrator']))
  WITH CHECK ((get_auth_role())::text = ANY (ARRAY['thc_admin','administrator']));
```

Rollback: recreate each dropped policy from the definitions recorded in [the reconciliation matrix](REMOTE_OBJECT_RECONCILIATION.md) and the audit document. Exact `pg_get_expr` text must be captured before the drop; do not rely on this summary.

## 3.3 F-14 Permissive parent audit policy

Parent `audit.logs` has two `SELECT` policies for `authenticated`: `Authenticated users can view audit logs` (`USING (true)`) and `Authorized roles read audit logs` (role allow-list). PostgreSQL combines permissive policies with OR, so the `true` policy makes the narrower policy ineffective whenever a `SELECT` grant exists.

- Evidence: `pg_policies` rows for `audit.logs` (read-only, 2026-12-09).
- Exploitability now: not directly exploitable (no table grant; `authenticated` has no SELECT/USAGE). Becomes exploitable on any future grant.
- Fix: drop the permissive policy; keep only the role-scoped policy; grant SELECT on parent only to approved roles when needed.
- SQL:
```sql
DROP POLICY IF EXISTS "Authenticated users can view audit logs" ON audit.logs;
```
- Rollback:
```sql
CREATE POLICY "Authenticated users can view audit logs" ON audit.logs
  FOR SELECT TO authenticated USING (true);
```
- Verification: with a granted authenticated role outside allow-list, `SELECT count(*) FROM audit.logs` returns 0/denied per policy; allow-listed role reads through parent only.

## 4. Migration strategies

### Strategy A — In-place additive reconcile, then contract (recommended)

Add canonical tables/columns/enums alongside legacy objects, backfill legacy data through mapping views, verify counts and checksums, then rename legacy tables to `legacy_*` and align grants/policies. Remote migration history is left intact; canonical migrations are applied as a new sequence after an explicit history decision.

- **Pros:** preserves the existing project, Auth users, and Storage bucket; avoids creating a second exposed schema or replacing the project; smallest configuration surface. A database rollback is not yet available because backup/restore has not been rehearsed.
- **Cons:** `public` temporarily contains both schemas; name collisions (`users`, `roles`, `facilities`) force rename-before-create; requires a migration-history decision (`supabase migration repair` is a remote change and needs approval).
- **Rollback:** no verified rollback path exists yet. Before production execution, create the approved backup, restore it to a disposable clone, validate Auth/Storage/application integrity, and obtain explicit authorization for any subsequent live restore. The ACL-only reversal block above is not a full rollback.
- **Stop conditions:** any count mismatch, any Auth user count change, any partition row change, any policy test failure.

### Strategy B — Parallel schema build and cutover

Build canonical objects in a new schema (`ihss_v2`), migrate data, then switch PostgREST exposed schema and the app `search_path`, leaving `public` legacy read-only for a rollback window.

- **Pros:** legacy stays untouched during build; cutover is a config switch.
- **Cons:** canonical migrations hardcode `public.` and must be parameterized or replayed with `search_path`; two schemas to secure; PostgREST exposure change is a project-config change; higher lifecycle cost for a 28 MB prototype.
- **Rollback:** switch the exposed schema back.
- **Verdict:** viable but more moving parts than the risk justifies.

### Strategy C — Clean rebuild in the existing project

Full verified backup, drop application-owned `public` objects and the `audit` schema, replay the 23 canonical migrations, restore mapped data from the backup.

- **Pros:** fastest path to a canonical schema; no legacy residue.
- **Cons:** highest blast radius; a restore failure could lose the prototype; requires dropping objects that are not proven disposable; `audit` data and both audit log families must be preserved first. This strategy is not executable until a full supported backup and restore rehearsal are verified.
- **Rollback:** no in-place undo. A verified backup/restore procedure is a prerequisite, not an artifact that currently exists.
- **Verdict:** only acceptable if Strategy A fails and the restore rehearsal is proven on a clone.

### Recommendation

**Strategy A is the preferred design direction, not an approval to execute.** The recorded database snapshot is 28 MB, with 22 Auth users and no Storage objects at the audit time. That suggests a relatively small application database backup, but no backup has been created and no restore has been tested. Therefore Strategy A is not yet a reversible or count-verified execution path. Strategy C remains unacceptable unless a disposable clone proves the required database, Auth, Storage, and application recovery properties.

## 5. Execution manifest

| Step | Action | Gate / evidence | Stop condition |
|---|---|---|---|
| 0 | Freeze writes; record counts, ACLs, policy text, function defs | Snapshot manifest in [backup plan](REMOTE_BACKUP_RESTORE_PLAN.md) | Any unrecorded object |
| 1 | Produce encrypted logical backup + checksums | SHA-256 manifest verified | Checksum mismatch |
| 2 | Restore to disposable project/schema | Row counts and Auth counts match source | Any mismatch |
| 3 | Apply F-01…F-09 security SQL on the clone | pgTAP + probe matrix green | Any probe leak |
| 4 | Replay audit triggers on clone | Both log counts explained | Unexplained gap |
| 5 | Apply data mapping and backfill on clone | Per-table count + checksum match | Any row loss |
| 6 | Rehearse Strategy A contract steps on clone | Full app smoke on clone | Any failure |
| 7 | Obtain written approval for target, SQL, window, rollback | Signed checklist | Missing approval |
| 8 | Execute on `uitozuuuvypkqdnslsij` | Live verification queries | Any stop condition |
| 9 | Post-change verification and 24 h watch | Probe matrix + app smoke | Any regression |
| 10 | Contract: revoke broad grants, drop legacy after retention window | Owner sign-off | Any dependency |

### 5.1 Stop conditions (any one stops execution)

If a verified rollback has not been rehearsed, a stop condition means halt and preserve evidence. Do not improvise a live restore or continue destructive steps. Invoke rollback only through the separately approved and rehearsed recovery procedure.

- Auth user count ≠ 22, or any user deleted/disabled.
- `audit.logs` count ≠ 1427, or `public.audit_logs` count ≠ 3696.
- Storage bucket `ihss` missing or made public.
- Any canonical table count differs from the clone rehearsal.
- Any `anon` probe returns rows outside the approved allow-list.
- Any `authenticated` role can write catalog/reference data outside `thc_admin`.
- Any RLS policy error or 500 on the app smoke path.
- Backup checksum or restore verification fails.

## 6. Disposable-environment test plan

Local CI (`supabase test db`) validates the canonical clean-room only. It cannot prove anything about the remote project. Remote-specific validation must run on a restored clone.

### 6.1 pgTAP (runs in canonical CI, skips remote-only checks)

Added: `supabase/tests/security_invariants.test.sql` (11 assertions). It asserts canonical invariants that the remediation must also satisfy, uses `skip()` when `audit.logs` is absent, and builds a throwaway partitioned table to prove partition authorization behaviour:

1. Every public table has RLS enabled.
2. `anon` has zero public table grants.
3. No `public` `SECURITY DEFINER` function lacks a pinned `search_path`.
4. `anon` cannot execute any `public` `SECURITY DEFINER` function.
5. When `audit.logs` exists, every `audit` table has RLS enabled.
6. When `audit.logs` exists, `anon`/`authenticated` have zero `audit` table grants.
7. A parent partition policy filters `anon` rows.
8. A child with RLS disabled bypasses the parent policy.
9. A child with RLS enabled and no policy denies by default.
10. Revoking schema `USAGE` blocks direct child access (`42501`).
11. `anon` cannot execute the trigger-only definer functions.

### 6.2 Clone probe matrix (manual or scripted on the restore target)

| Probe | Expected after remediation |
|---|---|
| `SET ROLE anon; SELECT count(*) FROM public.system_settings` | `42501` |
| `SET ROLE anon; SELECT count(*) FROM public.products` | `42501` or approved view only |
| `SET ROLE anon; SELECT count(*) FROM audit.logs` | `42501` |
| `SET ROLE authenticated; SELECT count(*) FROM public.audit_logs` (facility user) | `0` |
| `SET ROLE authenticated; INSERT INTO public.products …` (facility user) | denied |
| `SET ROLE authenticated; INSERT INTO public.products …` (`thc_admin`) | allowed |
| `SELECT public.set_audit_context('1.1.1.1','x')` as `authenticated` | `42501` |
| `SELECT public.get_auth_role()` as `authenticated` | returns role |
| `SELECT proname, proconfig FROM pg_proc …` | every public definer has `search_path` |
| `SELECT count(*) FROM audit.logs` | `1427` |
| `INSERT` a row via trigger path | appears in chosen audit table |

### 6.3 What local tests do not prove

Local pgTAP cannot prove remote RLS, remote grants, remote partition state, Auth configuration, or Storage behavior. Those require the clone probes in §6.2 and a live post-change verification. No claim of remote validation is made from local CI.

## 7. Approvals required before execution

1. **Project owner:** confirm the existing project remains the target and approve the strategy.
2. **Security owner:** approve F-01…F-09 SQL and the per-function execute decisions.
3. **Data owner:** approve table/column mapping and retention of legacy objects.
4. **Engineering lead:** approve the migration-history decision and the maintenance window.
5. **Rollback authority:** named person who can authorize a restore.

No statement in this plan may be executed on `uitozuuuvypkqdnslsij` without items 1–5 recorded in the change ticket.
