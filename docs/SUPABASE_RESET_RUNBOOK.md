# Supabase Reset Runbook

> **Status:** Planning document only. No remote Supabase project has been modified.
> **Target (confirmed):** Existing remote Supabase project is the approved target. App data disposable within an approved scope. Project deletion/replacement not permitted. Reconcile application-owned schema to the repository baseline while preserving Supabase-managed infrastructure.
> **Phase 3.3-B:** the recommended path is **Strategy A — in-place additive reconcile, then contract** (see [Phase 3.3-B design](PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md) §7 and [security plan](REMOTE_SECURITY_REMEDIATION_PLAN.md) §4). This runbook supplies the gates and execution order; it is not a `DROP SCHEMA public CASCADE` procedure.
> **Authority:** Repository migrations in `supabase/migrations/20261207090000`–`20261208015000` are the executable schema source. This runbook does not override SQL or ADRs.
> **Hard stop:** Do not run any destructive command until every safety gate in §6 passes.

## 1. Objective

Reconcile the divergent remote application schema to the clean IHSS baseline from this repository, while preserving the Supabase project, Supabase-managed platform schemas/services, and any data explicitly approved for retention.

This is not a "drop everything in Supabase" procedure.

## 2. Current evidence (local repo)

| Item | Evidence |
|---|---|
| Baseline migrations | **23** files: `supabase/migrations/20261207090000_enums.sql` through `20261208015000_audit_login_failure_payload_shape.sql` |
| Seed files | `supabase/seeds/001`–`006` + `supabase/seeds/seed.sql` |
| pgTAP | **5 files, 115 assertions** (`database_contracts` 26, `security_authorization` 30, `audit_security` 42, `rls_scope` 6, `security_invariants` 11) |
| CI DB job | `.github/workflows/ci.yml` runs `supabase start`, `supabase db lint`, `supabase test db` on PostgreSQL 17 |
| Local config | `supabase/config.toml`, `project_id = "ihss"`, DB major version 17, seed enabled |
| Remote project ref (verified) | `uitozuuuvypkqdnslsij` |
| Remote region (verified) | `ap-northeast-1` (Tokyo) |
| Remote migration history (verified) | **52** applied migrations, latest `20260505144513` |
| Remote schema | **Verified**: 28 public tables, 2 views, 12 enums, 15 functions, 35 triggers; `audit.logs` with 24 children; 22 Auth users; 1 private bucket with 0 objects |

Evidence: [object reconciliation](REMOTE_OBJECT_RECONCILIATION.md). The remote is inventoried and backed up on paper, but **not yet restore-verified**, so it is not yet safe to reset.

## 3. Inventory (must be captured before any reset)

Run inventory against the target project ref after approval. Record outputs as artifacts.

### 3.1 Database objects

| Class | Inventory query/action | Owner classification |
|---|---|---|
| Schemas | `select schema_name from information_schema.schemata order by 1;` | Supabase-managed: `auth`, `storage`, `realtime`, `supabase_functions`, `supabase_migrations`, `extensions`, `graphql`, `graphql_public`, `vault`, `pgbouncer` (if present), `pg_catalog`, `information_schema`. Application-owned candidate: `public`; legacy `audit`; canonical `private` (not present remotely). |
| Tables | `select table_schema, table_name from information_schema.tables where table_type='BASE TABLE' order by 1,2;` | Classify by schema; within `public` treat non-IHSS tables as remote-legacy until reviewed. |
| Views/materialized views | `information_schema.views` + `pg_matviews` | Classify by schema. |
| Columns/types/nullability | `information_schema.columns` | Evidence for divergence report. |
| Foreign keys | `pg_constraint` where `contype='f'` | Record before drop. |
| Functions/procedures | `pg_proc` join `pg_namespace` | Preserve Supabase-managed schemas; review `public`/`private`. |
| Triggers | `information_schema.triggers` | Record; app triggers live in `public`. |
| RLS policies | `pg_policies` | Record; compare with repo policies. |
| Grants | `information_schema.role_table_grants`, `role_routine_grants` | Record. |
| Enums/custom types | `pg_type` join `pg_namespace` where `typtype='e'` | App enums expected in `public`. |
| Sequences | `information_schema.sequences` | Record. |
| Extensions | `select * from pg_extension;` | Do not drop platform-managed extensions. |
| Migration history | `select * from supabase_migrations.schema_migrations order by version;` (if present) | Keep evidence; decide reset strategy in §5. |

### 3.2 Supabase-managed data/services

| Item | Inventory | Retention decision required |
|---|---|---|
| Auth users | Supabase Dashboard/Auth API export: user count, providers, identities, MFA factors, last sign-in. No secrets copied into repo. | Keep or clear? Clearing Auth users breaks existing sign-ins and orphan references. |
| Storage buckets | `select * from storage.buckets;` | App buckets may be recreated; confirm no needed objects. |
| Storage objects | `select bucket_id, name, created_at, metadata from storage.objects;` count + sample metadata | Keep or clear? Objects are not removed by dropping public tables. |
| Project config/secrets | Dashboard review: Auth URL config, SMTP, JWT settings, API keys, Vault secrets, Edge Functions, Realtime, webhooks | Never delete project config as part of schema reset. |
| Edge Functions / Realtime / Queues | Dashboard/CLI inventory | Record; not part of SQL baseline. |

## 4. Backup and verification

No reset starts without a verified backup.

### 4.1 Backup artifacts

| Artifact | Method | Verification |
|---|---|---|
| Full DB dump (schema + data) | `pg_dump` / Supabase backup download (privileged operator only) | File exists, non-zero, checksum recorded, restore test planned. |
| Schema-only dump | `pg_dump --schema-only` | Diffable against repo baseline. |
| Data-only dump for app tables | `pg_dump --data-only --schema=public` (and `private` if present) | Row counts captured. |
| Migration history export | SQL export of `supabase_migrations.schema_migrations` | Version list matches dashboard/API. |
| Auth user inventory | Admin export/listing (no passwords) | Count recorded. |
| Storage object manifest | bucket/object list + checksums where available | Count recorded per bucket. |
| Storage object content | approved backup target (private bucket / encrypted archive) | Sample restore/download verified. |
| Config snapshot | project ref, region, Auth settings, SMTP settings, API key names (not values), bucket config | Reviewed by engineering lead. |

### 4.2 Backup verification gate

- [ ] Backup files stored in approved secure location.
- [ ] Checksums recorded.
- [ ] Restore procedure identified (separate recovery project or local Postgres).
- [ ] At least schema dump readability verified (`pg_restore --list` or SQL inspection).
- [ ] Storage manifest count matches source count.
- [ ] Auth user count recorded.

If any check fails: stop.

## 4b. Migration-history reconciliation (52 remote vs 24 repo)

Observed: remote has **52** applied migrations (latest `20260505144513`); repo now has **24** canonical migrations (`20261207090000`–`20261209010000`). No remote version matches a canonical version.

Rules:
- Do **not** run `supabase db reset --linked`.
- Do **not** delete/rewrite `supabase_migrations.schema_migrations` blindly.
- Do **not** run `supabase migration repair` without an approved, recorded plan.
- After approved app-schema reconciliation, reconcile history records explicitly so remote history reflects the canonical baseline only when safe.
- Preferred sequence: backup -> verify restore -> reconcile app-owned objects per manifest -> reconcile migration history records explicitly -> apply canonical 24 migrations -> verify.
- Record every repair command in the execution log.

Acceptance: `supabase migration list` (or equivalent) shows only the intended canonical state for the target project, and every canonical object exists with the expected shape.

## 5. Reset scope

### 5.1 May be removed/replaced (application-owned, after approval)

- `public` application tables/enums/functions/triggers/policies created by IHSS/prototype.
- `private` schema objects created by IHSS baseline.
- App storage buckets/objects only if explicitly approved (separate decision).
- Remote migration-history rows only as part of an explicitly approved repair strategy.

### 5.2 Must not be deleted

- Supabase project itself.
- `auth.*`, `storage.*` (schema objects), `realtime.*`, `supabase_functions.*`, `extensions.*`, `vault.*`, `graphql*`, `pgbouncer` schemas managed by platform.
- Supabase-managed extensions unless Supabase support/docs require it.
- Project API keys/secrets/config outside the explicit reset plan.
- Auth users unless a separate approved decision says clear them.

### 5.3 Special handling

| Resource | Rule |
|---|---|
| `supabase_migrations.schema_migrations` | Do not hand-edit blindly. If using `supabase db push` on a linked clean target, prefer a project whose migration history matches the intended baseline. For a diverged existing project, use a written repair plan (`migration repair` or clean project) approved by engineering lead. |
| Auth users | Dropping public tables does **not** remove `auth.users`. If baseline expects app `public.users` rows mapped to `auth.users`, plan provisioning/mapping. |
| Storage objects | Dropping metadata tables does **not** remove `storage.objects`. Orphans become a governance risk. |
| Existing prototype data | No silent discard. Require written decision: migrate, archive, or destroy. |

## 6. Safety gates (all required)

- [ ] Exact Supabase project ref confirmed in writing.
- [ ] Target region confirmed/approved (OD-02).
- [ ] Written approval for destructive reset.
- [ ] Backup completed and verified (§4.2).
- [ ] Auth/Storage retention decision recorded.
- [ ] Maintenance window approved.
- [ ] Rollback/recovery owner named.
- [ ] No production traffic depends on target during reset.
- [ ] Operator has least-privilege access and audited command log.

## 7. Execution order (after gates pass)

1. **Freeze writes.** Maintenance mode / block app writes.
2. **Capture inventory.** Save §3 outputs.
3. **Backup.** Complete §4.
4. **Verify backup.** Complete §4.2.
5. **Confirm target.** Use the existing project `uitozuuuvypkqdnslsij` in `ap-northeast-1`. Do not create a replacement project.
6. **Apply the approved reconciliation step.** Strategy A: additive create, backfill, rename legacy tables, then a separately approved contract phase. Never touch Supabase-managed schemas.
7. **Apply baseline migrations in order.** `20261207090000` → `20261209010000`.
8. **Apply seed decision.** UAT seeds only in non-production/UAT environment; do not load fake national data as production reference (OD-03).
9. **Verify schema.** Table count (21), enum count (16), FK presence, trigger presence, RLS enabled on all public tables, policies present.
10. **Verify RLS/Storage.** Run `supabase db lint` and `supabase test db`; add missing negative tests before claiming isolation.
11. **Provision initial super-admin.** Follow ADR 0009 (see §8).
12. **Smoke tests.** Auth login, profile resolve, role gate, facility scope, file upload/download authorization, audit row insert/append-only.
13. **Record evidence.** Command log, migration versions, test output, smoke checklist, sign-off.

## 8. Super-admin bootstrap (ADR 0009)

Canonical schema status: users.is_super_admin, private.current_is_super_admin() and the super-admin guard exist in 20261207091500_super_admin.sql; Phase 3.3-E extends lifecycle and role authorization in 20261209010000_super_admin_lifecycle_guard.sql. The bootstrap script is present and guarded. These migrations and the script have not been applied or executed on the hosted project.

Before production bootstrap:
- Apply the canonical migrations through the approved reconciliation path.
- Create a one-time admin procedure (SQL/script) that: creates/links the Auth user, inserts/updates `public.users` as `PLATFORM_ADMIN` with `is_super_admin=true`, and records audit evidence.
- Never expose super-admin grant in normal UI/API without the existing ADR guard.
- Verify last-super-admin protection after the column exists, including deactivation and role-change paths covered by Phase 3.3-E pgTAP.

Until then, "super-admin bootstrap" is blocked.

## 9. Rollback / recovery

| Failure point | Recovery |
|---|---|
| Before destructive step | Abort; no restore needed. |
| After drop, before migrations complete | Restore from verified backup to recovery target; do not continue partial state. |
| After migrations, before smoke pass | Fix forward in new migration only if safe; otherwise restore/recreate clean target. |
| Auth/Storage mismatch | Reconcile using inventory manifests; do not guess ownership. |

Rollback decision owner: engineering lead + product owner. Recovery evidence required before reopening traffic.

## 10. Confirmed direction (OD-01 / OD-02)

**Project-owner decisions (confirmed):** keep existing remote Supabase project; do not delete project; no replacement project; app data disposable; region approved.

**Engineering implication:** perform controlled in-place reconciliation on existing project. Because drift risk is high (**52** remote migrations, 28 prototype tables), use the object-level manifest + verified backup + clone rehearsal + explicit execution approval. No blanket drop of managed schemas.

**Still required before execution:** actual project ref/region verification (done: `uitozuuuvypkqdnslsij`, `ap-northeast-1`), verified backup and restore rehearsal, manifest review, explicit remote-execution approval, maintenance window, named rollback authority.

## 11. Evidence to attach after execution (future)

- Inventory outputs
- Backup checksums
- Migration apply log
- `supabase db lint` output
- `supabase test db` output
- Smoke test record
- Super-admin bootstrap record
- Sign-off
