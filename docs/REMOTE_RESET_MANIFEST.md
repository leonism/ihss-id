# Remote Reset Manifest (Draft)

> **Status:** Draft. No destructive remote action executed. Inventory complete (Phase 3.3-B). Still requires verified backup, clone rehearsal, and explicit project-owner execution approval. Strategy A (in-place additive reconcile, then contract) is recommended: [Phase 3.3-B design](PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md) §7.

## Target

- Existing remote Supabase project (confirmed): `uitozuuuvypkqdnslsij` (`ihss`, ACTIVE_HEALTHY, ap-northeast-1, PG 17.11.0.003).
- App data disposable (confirmed). Region approved (confirmed). No deletion/replacement.

## Observed snapshot (reconfirm before execution)

- 52 applied migrations, 28 public tables, 2 views, 12 enums, 15 functions, 35 triggers, 22 Auth users, 1 private bucket with 0 objects, 24 `audit.logs` children (1427 rows), `public.audit_logs` 3696 rows.
- Legacy objects reported: `distribution_logs`, `products`, `product_categories`, `product_manufacturers`, `product_models`, `facilities`, `users`, `maintenance_logs`, `audit_logs`, `system_settings`, `handover_records`, `issue_reports`.
- `audit` schema contains partitioned `logs` table + monthly partitions (ownership/dependency unknown).

## Preserve (must not drop/reset)

- Supabase project, project ref, API config, approved region, secrets/env config.
- Managed schemas/services: `auth`, `storage`, `realtime`, `supabase_functions`, `extensions`, `vault`, `graphql`, `graphql_public`, `supabase_migrations` (handle with repair plan, not blind drop).
- Auth provider config, JWT config, URL config.
- Storage bucket definitions (reconcile policies/config; objects disposable only per approved inventory).
- Required extensions.

## Intended destructive/reconcile scope (after approval)

| Object class | Candidate action | Precondition |
|---|---|---|
| Legacy prototype public tables (`distribution_logs`, `products`, others found by inventory) | Drop after backup | Inventory + backup verified + manifest approval |
| Conflicting app tables/types/functions/triggers/policies in `public`/`private` | Drop/recreate per canonical baseline | Same |
| Existing app data rows | Discard | Confirmed disposable |
| Auth users (app test/prototype) | Clear/recreate initial admin only per bootstrap procedure | Approved; backup/export done |
| Storage app objects | Clear after inventory/backup | Approved |
| Migration history rows | Reconcile via explicit repair plan only | Never hand-edit blindly |

## Do not do

- No `DROP SCHEMA auth/storage/realtime/vault/extensions/... CASCADE`
- No project deletion
- No secret/key exposure in logs
- No execution without verified backup

## Execution gate

Signed approval required for: manifest, backup verification, maintenance window, auth/storage clear scope, remote command execution.
