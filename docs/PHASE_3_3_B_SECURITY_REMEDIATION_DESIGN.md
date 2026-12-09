# Phase 3.3-B — Remote Security Remediation Design

> **Status:** Read-only remote design plus canonical-repository follow-up implementation. **No change was made to `uitozuuuvypkqdnslsij`.**

> The 23-migration count below is the historical Phase 3.3-B audit snapshot. The canonical repository now has 24 migrations after Phase 3.3-E added 20261209010000_super_admin_lifecycle_guard.sql; the hosted 52-record migration history has not changed.
> **Target:** existing project `ihss` — `uitozuuuvypkqdnslsij`, `ap-northeast-1`, PostgreSQL `17.11.0.003`, 28 MB.
> **Branch:** `codex/ihss-phase-3-3-b-security-remediation`, created from `origin/main` `4df19437675ac6644ab690070dd2bc40cbadd0e0`.
> **Evidence:** project metadata, `list_migrations`, security advisors, and SELECT-only SQL over `pg_catalog` / `information_schema` / `auth` / `storage`. Role probes ran as `BEGIN; SET LOCAL ROLE …; SELECT …; ROLLBACK;`. No DDL, DML, Auth, Storage, or configuration write was executed.

Companion detail:

- [Object reconciliation matrix](REMOTE_OBJECT_RECONCILIATION.md) — row-by-row tables, enums, triggers, partitions, 52 migrations.
- [Security remediation plan](REMOTE_SECURITY_REMEDIATION_PLAN.md) — findings F-01…F-13, full SQL, rollback, execution manifest, clone probes.
- [Backup and restore plan](REMOTE_BACKUP_RESTORE_PLAN.md) — backup set, checksums, encryption, restore rehearsal, validation.
- [Migration reconciliation manifest](MIGRATION_RECONCILIATION_MANIFEST.md) — 23-migration inventory.

The Phase 3.3 live audit document exists only on the unmerged PR #35 branch (`codex/ihss-phase-3-3-remote-audit`, `d095d431344de91b76cfcdaabacea66df99a0288`). It was read as external evidence and **not copied into this branch**.

## 1. Verified baseline

| Item | Value | State |
|---|---|---|
| `origin/main` | `4df19437675ac6644ab690070dd2bc40cbadd0e0` | merged PR #31 |
| main CI | run [48091256797](https://github.com/leonism/ihss-id/actions/runs/48091256797) at `4df1943` | success |
| PR #35 head | `d095d431344de91b76cfcdaabacea66df99a0288` | **merged** (historical; later reconciled by Phase 3.3-B closure) |
| PR #35 CI | run [48171912458](https://github.com/leonism/ihss-id/actions/runs/48171912458) at `d095d43` | success |
| PR #32 head | `c0b9f6bbe3e8c11b7ba195a89912068fc5ac6731` | **merged** (historical) |
| PR #32 CI | run [48170606059](https://github.com/leonism/ihss-id/actions/runs/48170606059) at `c0b9f6b` | success |
| Working branch | `codex/ihss-phase-3-3-b-security-remediation` | from `4df1943` |
| Canonical migrations | **23** (`20261207090000`–`20261208015000`) | authored |
| Canonical pgTAP | 104 assertions in 4 files (+11 new = 115) | authored |

Historical note (at time of writing): PR #32/#35 were unmerged; both are now merged on main.

### 1.1 Count corrections

| Claim | Document | Correct value |
|---|---|---|
| 14 canonical migrations | `OPEN_DECISIONS.md` OD-01, `SUPABASE_RESET_RUNBOOK.md` | **23** |
| 16 canonical migrations | `PHASE_3_3_REMOTE_SUPABASE_AUDIT.md`, `IMPLEMENTATION_READINESS.md` | **23** |
| 51 remote migration records | audit doc, reset runbook | **52** (latest `20260505144513`) |
| 55 remote migrations | older divergence reports | 52 |

The repository is authoritative for canonical counts: 23 migration files, 21 public tables, 16 enums, 11 functions, 8 triggers, 8 private buckets.

## 2. Migration inventory

Full row-by-row inventory (version, purpose, objects, dependencies, remote representation, conflicts, clean-apply verdict) is in [MIGRATION_RECONCILIATION_MANIFEST.md](MIGRATION_RECONCILIATION_MANIFEST.md) §3.

Summary:

- 23 canonical migrations: 16 baseline (`20261207090000`–`20261207091500`), 1 identity guard (`20261207091600`), 6 audit hardening (`20261208010000`–`20261208015000`).
- **0 of 23** are represented in remote history. All 52 remote records are legacy (class 2).
- All 23 apply cleanly in order to an empty database; each depends only on earlier files.
- Remote migration records are history evidence, not object proof: 28 public tables exist, only 3 canonical names (`facilities`, `roles`, `users`), all shape-incompatible.

## 3. Audit partition security

### 3.1 Verified state

| Property | Parent `audit.logs` | 24 children |
|---|---|---|
| RLS | **enabled** | **disabled** |
| `FORCE ROW LEVEL SECURITY` | off | off |
| Policies | 2 `SELECT` for `authenticated` | none |
| Table ACL | `NULL` (owner `postgres` only) | `NULL` (owner `postgres` only) |
| `anon` / `authenticated` SELECT | no | no |
| `service_role` SELECT/INSERT | **no** | **no** |
| `service_role` schema `USAGE` | **no** | — |
| Rows | 1427 (all `logs_2026_05`) | 1427 in `logs_2026_05`, 0 elsewhere |
| Primary key | none | none |

Parent policies:

1. `Authenticated users can view audit logs` — `SELECT TO authenticated USING (true)`.
2. `Authorized roles read audit logs` — `SELECT TO authenticated USING (get_auth_role() IN ('thc_admin','administrator','dinas_kesehatan','kemenkes'))`.

Both are inert today because no role holds `SELECT` on the table. They become an exposure the moment a grant is added: the permissive `true` policy ORs over the narrower one (finding **F-14**).

Effective access: `SET LOCAL ROLE anon; SELECT count(*) FROM audit.logs` → `42501 permission denied for table logs`. Same for `authenticated` (`has_table_privilege` false). `service_role` also has no privilege and no schema `USAGE`.

Writes happen only through `SECURITY DEFINER` triggers owned by `postgres` (`BYPASSRLS`). No role needs direct child access for the current write path.

### 3.2 PostgreSQL partition semantics

- RLS is **not inherited** by partitions. A policy on the parent applies only when the query targets the parent.
- A query that names a child directly applies only the child's RLS and ACL.
- Partition pruning does not change policy evaluation: pruning through the parent still evaluates the parent's policies.
- Therefore: child RLS disabled + any child grant = full row read for that grantee, regardless of the parent policy.
- Today the second condition is absent, so the finding is **defense-in-depth, not a live read path**.

### 3.3 Strategies

#### Strategy A — RLS on every child with explicit child policies

Enable RLS on all 24 children and recreate the parent's read policy on each.

- Security: direct child reads are filtered identically to the parent.
- Operational: 24 policies to keep in sync; every new monthly partition needs the policy before it can be read. A missed partition silently becomes either open (no RLS) or unreadable (RLS with no policy).
- PostgreSQL fit: works, but duplicates policy logic and drifts.
- Verdict: **not recommended**. It creates a maintenance burden for no benefit, because no role should read children directly.

#### Strategy B — Deny direct child access, allow reads only through the parent

Keep no grants on children, revoke schema `USAGE`, and route all reads through `audit.logs`.

- Security: direct child access fails at the privilege layer; parent policy remains the only read path.
- Operational: no per-partition policy. New partitions inherit the parent policy and remain inaccessible directly.
- PostgreSQL fit: native. Partition routing through the parent still works.
- Gap: RLS stays off on children, so a future accidental grant reopens the exposure. Privilege-only control has no second layer.

#### Strategy C — Parent-only access plus RLS default-deny on children (recommended)

Combine B with RLS enabled and **no policies** on every child.

- Security: two independent layers. Privilege denies direct access; RLS default-denies if a grant is ever added. The permissive parent policy cannot leak through a child.
- Operational: new partitions must be created with RLS enabled. `audit.create_monthly_partition` should include `ALTER TABLE … ENABLE ROW LEVEL SECURITY` and must be updated before the next partition is created.
- PostgreSQL fit: native. RLS with zero policies denies all non-owner access; owner/`BYPASSRLS` writes and reads still work.
- Compatibility: trigger inserts unaffected (definer, owner, `BYPASSRLS`). Parent reads unaffected for grantees that are later added.
- Verdict: **recommended**.

Also drop the permissive parent policy `Authenticated users can view audit logs`; keep only the role-scoped policy. No grant exists today, so this is hygiene for the future.

### 3.4 Proposed SQL (not executed)

```sql
-- Strategy C: default-deny children, parent-only access.
ALTER TABLE audit.logs_2026_01 ENABLE ROW LEVEL SECURITY;
-- … repeat for all 24 children …

REVOKE USAGE ON SCHEMA audit FROM anon, authenticated;

DROP POLICY "Authenticated users can view audit logs" ON audit.logs;

-- Only if a server-side maintenance path genuinely needs it:
-- GRANT USAGE ON SCHEMA audit TO service_role;
-- GRANT SELECT ON audit.logs TO service_role;
```

Update the partition factory in the same change:

```sql
CREATE OR REPLACE FUNCTION audit.create_monthly_partition(target_month date)
RETURNS void
LANGUAGE plpgsql
SET search_path = pg_catalog, public, audit
AS $$
DECLARE
  part_name text := format('logs_%s', to_char(target_month, 'YYYY_MM'));
  start_ts  date := date_trunc('month', target_month)::date;
  end_ts    date := (date_trunc('month', target_month) + interval '1 month')::date;
BEGIN
  EXECUTE format(
    'CREATE TABLE IF NOT EXISTS audit.%I PARTITION OF audit.logs FOR VALUES FROM (%L) TO (%L)',
    part_name, start_ts, end_ts);
  EXECUTE format('ALTER TABLE audit.%I ENABLE ROW LEVEL SECURITY', part_name);
END;
$$;
```

Rollback:

```sql
ALTER TABLE audit.logs_2026_01 DISABLE ROW LEVEL SECURITY;
-- … repeat for all 24 children …
GRANT USAGE ON SCHEMA audit TO anon, authenticated;
CREATE POLICY "Authenticated users can view audit logs" ON audit.logs
  FOR SELECT TO authenticated USING (true);
```

Verification: `SELECT count(*) FROM audit.logs` must stay `1427`; `anon` must still receive `42501`; a clone insert must land in the correct child.

### 3.5 Service-role requirement

No service-role access is required today. Trigger writes run as the table owner. If an admin/reporting path later needs direct access, grant `USAGE` on `audit` plus `SELECT` on the **parent** only, and keep children deny-by-default. Do not grant child tables.

### 3.6 Tests

`supabase/tests/security_invariants.test.sql` adds a self-contained partition check inside the test transaction:

1. Parent RLS with a deny policy returns 0 rows to `anon`.
2. The same child with RLS disabled returns all rows to `anon` — proves the F-06 bypass mechanism.
3. After `ENABLE ROW LEVEL SECURITY` with no policy, the child returns 0 rows.
4. After `REVOKE USAGE ON SCHEMA`, direct access raises `42501`.

These run on the canonical clean-room and do not touch the hosted project.

## 4. SECURITY DEFINER review

15 functions exist in `public` + `audit`. 10 are `SECURITY DEFINER`; 5 are invoker. All 15 have `EXECUTE` to `PUBLIC` (default), so `anon` and `authenticated` pass `has_function_privilege` on every one. Only 9 are flagged by the advisor because the event-trigger function is excluded.

| Function | Mode | Owner | Purpose | RPC-reachable | Exposes privileged data | Decision |
|---|---|---|---|---|---|---|
| `audit.capture_change()` | definer | postgres | Trigger → writes `audit.logs` | no (trigger-only; schema `audit` not exposed — unverified) | writes only | Keep; revoke `PUBLIC`/`anon`/`authenticated` |
| `audit.create_monthly_partition(date)` | invoker | postgres | DDL maintenance | yes if `audit` exposed | DDL | Revoke all but `service_role`; pin path |
| `public.generate_facility_code()` | invoker | postgres | `RS-` code from sequence | yes | none | Revoke `anon`; pin path |
| `public.get_auth_facility_id()` | definer | postgres | `users.facility_id` for `auth.uid()` | yes | own facility id | Keep for `authenticated`; revoke `anon` |
| `public.get_auth_role()` | definer | postgres | `users.role` for `auth.uid()` | yes | own role | Keep for `authenticated`; revoke `anon`; pin path |
| `public.get_auth_vendor_id()` | definer | postgres | `users.vendor_id` for `auth.uid()` | yes | own vendor id | Keep for `authenticated`; revoke `anon`; pin path |
| `public.get_user_facility_id()` | definer | postgres | duplicate facility lookup | yes | own facility id | Keep for `authenticated`; revoke `anon`; pin path |
| `public.handle_audit_log()` | definer | postgres | Trigger → writes `public.audit_logs` | no (trigger-only) | writes only | Keep; revoke all RPC execute |
| `public.rls_auto_enable()` | definer | postgres | Event trigger → enables RLS | no (event trigger) | none | Keep; revoke all RPC execute |
| `public.set_audit_context(text,text)` | definer | postgres | sets `app.client_ip` / `app.user_agent` | yes | writes session GUC | **Revoke**; `service_role` only |
| `public.set_updated_at()` | invoker | postgres | trigger helper | no | none | Revoke all; pin path |
| `public.sync_equipment_serial()` | definer | postgres | trigger helper | no | writes only | Keep; revoke all RPC execute |
| `public.sync_maintenance_denormalized()` | definer | postgres | trigger helper | no | writes only | Keep; revoke all RPC execute |
| `public.update_products_updated_at()` | invoker | postgres | trigger helper | no | none | Revoke all; pin path |
| `public.update_updated_at_column()` | invoker | postgres | trigger helper | no | none | Revoke all; pin path |

**Do not bulk-revoke.** The four `get_auth_*` / `get_user_*` helpers are referenced by RLS policies. Policies execute with the invoker's privileges, so revoking `authenticated` breaks every policy that calls them. Revoke only `anon`, and only after a clone test confirms anonymous paths do not need them.

Trigger functions cannot be invoked usefully through RPC (`RETURNS trigger` raises an error outside trigger context), but `EXECUTE` to `PUBLIC` is still unnecessary surface. Revoke it.

### 4.1 `set_audit_context(text, text)` — audit evidence integrity

Current body:

```sql
IF p_client_ip IS NOT NULL THEN
  PERFORM set_config('app.client_ip', p_client_ip, true);
END IF;
IF p_user_agent IS NOT NULL THEN
  PERFORM set_config('app.user_agent', p_user_agent, true);
END IF;
```

`audit.capture_change()` copies `app.client_ip` and `app.user_agent` into `audit.logs.client_ip` / `user_agent`. Any caller with `EXECUTE` can set arbitrary values. The actor is still derived from `auth.uid()`, so **actor spoofing is not possible**, but IP and user-agent evidence is forgeable.

Safer design:

1. Revoke `EXECUTE` from `PUBLIC`, `anon`, `authenticated`. Grant `service_role` only.
2. Set the values from the **Worker** (trusted boundary), not the browser. Read `CF-Connecting-IP` server-side, ignore client-supplied `X-Forwarded-For`.
3. Write the values in the same transaction as the audited mutation, using the service-role connection.
4. Validate: cast IP with `p_client_ip::inet` (reject invalid), truncate user agent to a fixed maximum, reject control characters.
5. Mark provenance: store `metadata_source = 'worker'` so a future reader can tell trusted from legacy rows.
6. Never read HTTP headers inside a database trigger (canonical rule, [AUDIT.md](AUDIT.md) §2.1).

Migration-ready SQL and rollback are in [REMOTE_SECURITY_REMEDIATION_PLAN.md](REMOTE_SECURITY_REMEDIATION_PLAN.md) §3.1.

Residual risk: `service_role` can still forge values. That is acceptable because it is a server-only credential; the control is secret custody, not the database.

## 5. Mutable `search_path` review

Nine functions have no `proconfig`:

| Function | Definer | Referenced objects | Unqualified resolution | Risk | Recommended path |
|---|---|---|---|---|---|
| `public.get_auth_role()` | yes | `public.users`, `auth.uid()` | none | low | `pg_catalog, public` |
| `public.get_auth_vendor_id()` | yes | `public.users`, `auth.uid()` | none | low | `pg_catalog, public` |
| `public.get_user_facility_id()` | yes | `public.users`, `auth.uid()` | none | low | `pg_catalog, public` |
| `public.set_audit_context(text,text)` | yes | `set_config` | **`set_config` unqualified** | medium | `pg_catalog, public` |
| `public.generate_facility_code()` | no | `nextval('facility_code_seq')` | **sequence name unqualified** | medium | `pg_catalog, public`; qualify `public.facility_code_seq` |
| `public.set_updated_at()` | no | none | none | low | `pg_catalog, public` |
| `public.update_products_updated_at()` | no | none | none | low | `pg_catalog, public` |
| `public.update_updated_at_column()` | no | none | none | low | `pg_catalog, public` |
| `audit.create_monthly_partition(date)` | no | `audit.logs`, dynamic DDL | table names in dynamic SQL | medium | `pg_catalog, public, audit` |

Object-shadowing feasibility today: **none**. `anon`, `authenticated`, and `service_role` all lack `CREATE` on `public` and `audit` (verified with `has_schema_privilege`). A shadow object would require an owner-level mistake. Pinning is still required because the canonical contract pins every definer, and because the risk becomes live the moment a grant changes.

Recommended change: `ALTER FUNCTION … SET search_path = …` only. Do not replace function bodies except the `nextval` qualification, which is a one-line body edit.

```sql
ALTER FUNCTION public.get_auth_role()               SET search_path = pg_catalog, public;
ALTER FUNCTION public.get_auth_vendor_id()          SET search_path = pg_catalog, public;
ALTER FUNCTION public.get_user_facility_id()        SET search_path = pg_catalog, public;
ALTER FUNCTION public.set_audit_context(text, text) SET search_path = pg_catalog, public;
ALTER FUNCTION public.generate_facility_code()      SET search_path = pg_catalog, public;
ALTER FUNCTION public.set_updated_at()              SET search_path = pg_catalog, public;
ALTER FUNCTION public.update_products_updated_at()  SET search_path = pg_catalog, public;
ALTER FUNCTION public.update_updated_at_column()    SET search_path = pg_catalog, public;
ALTER FUNCTION audit.create_monthly_partition(date) SET search_path = pg_catalog, public, audit;
```

Rollback: `ALTER FUNCTION … RESET search_path;` per function. `pg_get_functiondef` snapshots in the backup set are the authoritative restore source.

Regression requirement: `get_auth_role()` is used by most policies. Run the full RLS suite on the clone after the change.

## 6. Auth leaked-password protection

Current state: reported **disabled** in the earlier dashboard review. Not independently re-read in this pass; Auth configuration is not exposed over the SQL channel. Treat as unverified.

Available control: Supabase Auth "Prevent use of leaked passwords" (HaveIBeenPwned k-anonymity check). It applies when a password is **set**: sign-up, password change, password reset, admin update. It does not revalidate existing sessions or force a reset of existing passwords.

Compatibility with this app:

- Email/password sign-in and reset are the only flows that set passwords.
- No OAuth-only accounts are affected.
- Service-role admin user creation must also pass the check; test it.

Expected UX: rejected password returns a clear "choose a different password" error at set-time. Do not reveal breach details. No effect on users who never change their password.

Impact on the 22 existing accounts: none at enablement. A compromised existing password stays valid until changed. If the owner wants retroactive coverage, that is a separate forced-reset decision, not part of this setting.

Enablement plan (not executed):

1. Record current Auth settings (providers, password policy, JWT expiry, SMTP presence) in the backup set.
2. Enable the setting through the approved Auth configuration channel (dashboard or Management API), not SQL.
3. Verify: sign-up with a known-breached password is rejected; a strong unique password succeeds; password reset rejects the breached password; existing user sign-in still works.
4. Record the setting value and the verification transcript.
5. Rollback: disable the setting; no data migration is involved.

Verification checklist:

| Check | Expected |
|---|---|
| Sign-up with `Password123!` (known-breached pattern) | rejected |
| Sign-up with a random 20-character password | accepted |
| Reset to a breached password | rejected |
| Reset to a strong password | accepted |
| Existing user sign-in | unaffected |
| Admin-created user with breached password | rejected |
| Error message | generic, no breach details |

## 7. Reconciliation strategy

The project is preserved. Application data is disposable only inside an approved scope. Auth users and Storage assets are **not** disposable without separate approval.

| # | Category | Owner | Preserve | Recreate | Remove | Dependencies | Backup | Verification |
|---|---|---|---|---|---|---|---|---|
| 1 | Supabase-managed schemas (`auth`, `storage`, `realtime`, `extensions`, `vault`, `graphql*`, `supabase_migrations`) | Supabase | yes | platform | never | platform | supported project-clone path for DB/Auth where eligible; Auth settings checklist; separate Storage bucket/object export | counts, versions, supported login/recovery checks |
| 2 | Canonical IHSS objects (21 tables, 16 enums, 11 functions, 8 triggers, 8 buckets) | IHSS | after cutover | yes, from migrations | n/a | migrations 1–23 | schema + data | clean-room replay |
| 3 | Legacy prototype objects (25 tables, 2 views, 8 enums, 15 functions, 35 triggers) | IHSS legacy | until mapping signed off | no | after retention window | FKs to `users`/`facilities` | application-schema/data dump for approved `public`/`audit` objects + catalog inventory; no managed-schema dump | row counts, object hashes, ACL/policy/trigger comparisons |
| 4 | Shared/ambiguous (`users`, `roles`, `facilities`, 4 enum names, `audit_logs`↔`audit_log`) | IHSS | data | canonical shape | rename to `legacy_*` | Auth `users.id` | application data dump + mapping inventory; Auth identity handled separately by supported platform recovery | id/count match and FK integrity |
| 5 | Auth users + identities (22, all confirmed) | Supabase + IHSS | yes | never | never without separate approval | `public.users.id` | supported project-clone recovery where eligible; minimal restricted CSV inventory is reference-only, not a restore artifact; no raw `auth.*` SQL restore | 22 / 22 plus supported sign-in/identity checks |
| 6 | Storage bucket `ihss` (private, 5 MiB, 0 objects at audit snapshot) | IHSS | yes | definition yes | no | storage policies | supported bucket metadata inventory + object manifest and object bytes via Storage API/S3/validated CLI when non-empty; no raw `storage.*` SQL restore | definition and per-object checksum equal |
| 7 | Custom `audit` schema (1 parent + 24 partitions, 1427 rows) | IHSS legacy | until reconciled | canonical `audit_log` | after sign-off | `set_audit_context`, `capture_change` | application-schema/data dump for `audit` plus catalog/partition inventory | 1,427-row count and row-level reconciliation |
| 8 | Extensions, sequences, publications | mixed | yes | `uuid-ossp`, `pgcrypto` only if needed | unused extensions only | platform | CSV export | versions equal |

Strategies A (in-place additive then contract), B (parallel schema), C (clean rebuild) are compared in [REMOTE_SECURITY_REMEDIATION_PLAN.md](REMOTE_SECURITY_REMEDIATION_PLAN.md) §4. **Strategy A is the preferred design direction, not approved for execution.** It preserves the project, the 22 Auth identities, and the bucket. It does not yet have a tested rollback: the backup plan is designed only, and no backup or clone restore exists. Strategy C remains unacceptable until a clone proves database, Auth, Storage, and application recovery.

## 8. Backup and restore readiness

The backup design is complete and **not executed**. Full detail: [REMOTE_BACKUP_RESTORE_PLAN.md](REMOTE_BACKUP_RESTORE_PLAN.md).

Distinction this phase enforces:

| State | Meaning | Evidence |
|---|---|---|
| **Designed** | Steps written, not run | this document + plan |
| **Created** | Files exist, checksums recorded | `00-manifest.sha256` |
| **Restored** | Restore ran on a disposable target | `20-restore-log.txt` |
| **Verified** | Restore passed every count, hash, Auth, Storage, and smoke check | signed restore log |

Only **Verified** satisfies the execution gate. A created backup with no restore rehearsal is not a rollback path.

Minimum evidence before approval: per-table row counts, `auth.users` = 22, `audit.logs` = 1427, `public.audit_logs` = 3696, 52 migration rows, function-definition hashes, enum labels, bucket definition, and a successful application smoke test on the clone.

## 9. Local security test suite

`supabase/tests/security_invariants.test.sql` (new, 11 assertions) covers:

1. All public base tables have RLS enabled.
2. `anon` holds no public table grants.
3. Every public `SECURITY DEFINER` function pins `search_path`.
4. `anon` cannot execute any public `SECURITY DEFINER` function.
5. Audit tables have RLS enabled (skips when `audit.logs` is absent).
6. `anon`/`authenticated` hold no audit table grants (same skip).
7. Parent partition policy filters `anon` rows.
8. A child with RLS disabled bypasses the parent policy (characterization of F-06).
9. A child with RLS enabled and no policy denies by default.
10. Revoking schema `USAGE` blocks direct child access (`42501`).
11. `anon` cannot execute the trigger-only definer functions (`write_audit_log`, `validate_equipment_transition`, `apply_distribution_receipt`, `open_ticket_downtime`, `close_ticket_downtime`, `complete_pm_cycle`, `apply_handover_completion`).

Existing suites remain unchanged: `database_contracts` (26), `security_authorization` (30), `audit_security` (42), `rls_scope` (6). Total after this change: **115** assertions.

**What local tests prove:** the canonical schema and the remediation invariants hold on a clean PostgreSQL 17 database.

**What they do not prove:** remote RLS, remote grants, partition state, Auth configuration, Storage behavior, or that the remediation SQL was applied. Those require the clone probe matrix and live post-change verification.

## 10. Approvals required

| # | Approval | Owner | Evidence |
|---|---|---|---|
| 1 | Existing project remains the target; Strategy A approved | Project owner | written |
| 2 | F-01…F-14 SQL and per-function execute decisions | Security owner | signed SQL review |
| 3 | Table/column mapping and legacy retention window | Data owner | mapping sheet |
| 4 | Migration-history decision and maintenance window | Engineering lead | change ticket |
| 5 | Backup encryption key custody | Security owner | named holders |
| 6 | Clone restore rehearsal green | Engineering lead | `20-restore-log.txt` |
| 7 | Rollback authority | named person | written |

## 11. Stop conditions

Any one triggers rollback:

- Auth user count ≠ 22, or any user removed/disabled.
- `audit.logs` ≠ 1427 rows, or `public.audit_logs` ≠ 3696 rows.
- Storage bucket `ihss` missing or made public.
- Any per-table count differs from the clone rehearsal.
- Any `anon` probe returns rows outside the approved allow-list.
- Any non-`thc_admin` role can write catalog/reference data.
- Any RLS policy error or 500 on the app smoke path.
- Backup checksum or restore validation fails.

## 12. No remote change

Confirmed: no DDL, DML, `db push`, `db reset`, `migration repair`, RLS/policy/grant change, function replacement, Auth/Storage change, Cloudflare deploy, secret, or DNS change was executed against `uitozuuuvypkqdnslsij`. Every statement in this document and its companions is a proposal. Role probes ran inside `BEGIN … ROLLBACK`. No production backup was taken.


## 13. Canonical follow-up after the original remote audit

The original audit inventory is retained as historical evidence. Subsequent canonical work added the OD-13 distribution/uji-fungsi private buckets and attachment identity guard (20261207091400), signed clone/recovery evidence tooling, and the Phase 3.3-E super-admin lifecycle/role authorization migration (20261209010000). These changes are exercised in disposable clean-room CI only.

Phase 3.3-E rejects direct role assignment by a non-super-admin, self-role changes, creation of a PLATFORM_ADMIN profile by an ordinary Platform Admin, invalid is_super_admin role combinations, and removal of the final active super-admin through flag, deactivation or role changes. The hosted project remains untouched; Strategy A remains an owner/security decision under OD-14.
