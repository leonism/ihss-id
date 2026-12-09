# Migration Reconciliation Manifest (Read-Only)

**No remote migration applied, repaired, or reset.** This phase is investigation, documentation, and test design only.

**Branch:** `codex/ihss-phase-3-3-b-security-remediation` from `origin/main` `4df19437675ac6644ab690070dd2bc40cbadd0e0`.
**Design:** [Phase 3.3-B security remediation design](PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md).

> **Current canonical branch update (2026-12-09):** this inventory records the original 23-migration snapshot. The canonical repository now has a 24th, local-only migration, 20261209010000_super_admin_lifecycle_guard.sql (Phase 3.3-E). The previously observed hosted history remains 52 records; no remote history or object was changed.
**Object detail:** [Remote object reconciliation](REMOTE_OBJECT_RECONCILIATION.md).

## 1. Baseline

| Item | Value |
|---|---|
| Target project | `uitozuuuvypkqdnslsij` (`ihss`, `ap-northeast-1`, PG `17.11.0.003`) |
| Remote migration records | **52** (latest `20260505144513`) |
| Canonical migrations | **23** (`20261207090000`–`20261208015000`) |
| Remote public tables / views | 28 / 2 |
| Canonical public tables | 21 |
| Canonical table names present remotely | 3 (`facilities`, `roles`, `users`), all shape-incompatible |
| Remote enums / functions / triggers | 12 / 15 / 35 table triggers (7 event triggers separate) |
| Remote foreign keys | 50 (42 unindexed) |
| Auth users | 22 (all confirmed) |
| Storage | 1 private bucket `ihss`, 5 MiB, 0 objects |
| `audit.logs` | partitioned, 24 children, 1427 rows (all in `logs_2026_05`) |

## 2. Classification rules

1. Confirmed equivalent migration/object
2. Confirmed remote-only legacy migration/object
3. Confirmed local-only migration/object
4. Partially applied migration
5. Migration/object with conflicting effects or shape
6. Unresolved discrepancy

## 3. Canonical migration inventory

Every file below is class **3** (local-only). **No canonical version appears in remote history**; all 52 remote records are class **2**. "Clean apply" means: applies in order to an empty PostgreSQL 17 database with no manual step.

| # | Version | File | Purpose | Objects created or modified | Depends on | Remote history | Legacy conflict | Clean apply |
|---|---|---|---|---|---|---|---|---|
| 1 | 20261207090000 | `20261207090000_enums.sql` | Enum types, one per concern | 16 enums: `equipment_status`, `distribution_status`, `handover_status`, `facility_type`, `ticket_status`, `ticket_fault`, `followup_action`, `test_result`, `training_status`, `pm_status`, `downtime_status`, `trigger_type`, `notif_type`, `audit_action`, `actor_type`, `jurisdiction_level` | — | absent | 4 shared names with different labels (`distribution_status`, `equipment_status`, `facility_type`, `test_result`) | yes |
| 2 | 20261207090100 | `20261207090100_regions_facilities.sql` | Geography and facilities | `regions`, `facilities`, 5 indexes | 1 | absent | `facilities` (18 cols, divergent), `master_provinces`, `master_regencies`, `master_districts` | yes |
| 3 | 20261207090200 | `20261207090200_roles_users_jurisdictions.sql` | Roles, profiles, Dinas jurisdictions | `roles`, `users`, `user_jurisdictions`, 5 indexes | 1, 2 | absent | `roles` (5 cols), `users` (15 cols), `role_permissions`, `modules` | yes |
| 4 | 20261207090300 | `20261207090300_equipment.sql` | Equipment registry | `equipment_categories`, `equipment`, 6 indexes + FTS | 1, 2, 3 | absent | `product_categories`, `products`, `product_models`, `product_manufacturers`, `equipment_category` enum | yes |
| 5 | 20261207090400 | `20261207090400_distributions.sql` | Distribution batches and items | `distributions`, `distribution_items`, 3 indexes | 1, 2, 4 | absent | `distribution_logs` (20 cols), `distribution_carriers` | yes |
| 6 | 20261207090500 | `20261207090500_testing_training_handover.sql` | Tests, trainings, handovers | `functional_tests`, `trainings`, `handovers`, 6 indexes | 1, 2, 4 | absent | `test_logs`, `training_logs`, `handover_records` | yes |
| 7 | 20261207090600 | `20261207090600_tickets_downtime_pm_notifications.sql` | Tickets, downtime, PM, notifications | `fault_tickets`, `ticket_messages`, `downtime_records`, `maintenance_schedules`, `notifications`, 12 indexes | 1, 2, 4 | absent | `issue_reports`, `incident_comments`, `downtime_logs`, `maintenance_logs`, `sla_tracking` | yes |
| 8 | 20261207090700 | `20261207090700_files_history_assignments.sql` | File metadata, lifecycle history, assignments | `file_attachments`, `equipment_status_history`, `engineer_facility_assignments`, 5 indexes | 2, 3 | absent | `documents` (270 rows, storage paths) | yes |
| 9 | 20261207090800 | `20261207090800_audit_log.sql` | Immutable audit log | `audit_log`, 4 indexes | 3 | absent | `audit_logs` (3696 rows), `v_audit_logs`, `audit.logs` (1427 rows) | yes |
| 10 | 20261207090900 | `20261207090900_rls_helpers.sql` | RLS identity helpers (ADR 0005) | 12 `private` functions, `private` schema, grants | 1–9 | absent | none | yes |
| 11 | 20261207091000 | `20261207091000_rls_policies.sql` | Full RLS matrix and table grants | `private.can_view_ticket`, 44 policies, 21 `ENABLE ROW LEVEL SECURITY`, grants/revokes | 2–10 | absent | 89 legacy policies, broad DML grants to `anon`/`authenticated` | yes |
| 12 | 20261207091100 | `20261207091100_triggers.sql` | Integrity, lifecycle, audit capture | 14 functions, 14 triggers, execute revokes | 3–9 | absent | duplicate `audit_trigger`/`audit_capture` families, `set_*_updated_at`, `sync_*` | yes |
| 13 | 20261207091200 | `20261207091200_storage_buckets.sql` | Private buckets and object policies | `storage_entity_type`, `storage_entity_id`, `storage_bucket_type_ok`, 3 storage policies, 8 buckets | 1, 8, 10 | absent | bucket `ihss` (private, 5 MiB) | yes |
| 14 | 20261207091300 | `20261207091300_security_hardening.sql` | Append-only guarantees, role guard | `deny_row_mutation`, `guard_user_role`, 3 triggers, `file_attachments_update` policy | 7, 8, 11, 12 | absent | legacy permissive update policies | yes |
| 15 | 20261207091400 | `20261207091400_od13_storage_evidence_buckets.sql` | Evidence buckets, attachment identity guard | replaces `storage_bucket_type_ok`, `guard_file_attachment_identity`, storage policies, 2 buckets | 8, 13 | absent | none | yes |
| 16 | 20261207091500 | `20261207091500_super_admin.sql` | Super-admin subset (ADR 0009) | `users.is_super_admin`, `private.current_is_super_admin`, `private.guard_super_admin_flag`, trigger | 3, 10, 11 | absent | `users` has no equivalent flag; legacy `user_role` enum | yes |
| 17 | 20261207091600 | `20261207091600_active_user_identity_guard.sql` | Inactive profile must not resolve | replaces 4 `private` helpers | 10 | absent | none | yes |
| 18 | 20261208010000 | `20261208010000_auth_login_failure_audit.sql` | Anonymous login-failure audit rows | `audit_log` check constraint | 9 | absent | `audit.logs` has no equivalent constraint | yes |
| 19 | 20261208011000 | `20261208011000_audit_read_scope_hardening.sql` | Super-admin full audit only | replaces `audit_log_read` policy | 11, 16 | absent | permissive legacy `audit_logs` read policy | yes |
| 20 | 20261208012000 | `20261208012000_audit_login_failure_constraint_fix.sql` | Boolean-safe constraint | replaces login-failure constraint | 18 | absent | none | yes |
| 21 | 20261208013000 | `20261208013000_audit_read_scope_tighten.sql` | Remove tenant facility rows from shared read | replaces `audit_log_read` | 19 | absent | none | yes |
| 22 | 20261208014000 | `20261208014000_audit_read_scope_auth_only_personal.sql` | Own auth rows only | replaces `audit_log_read` | 21 | absent | none | yes |
| 23 | 20261208015000 | `20261208015000_audit_login_failure_payload_shape.sql` | Full anonymous payload shape | replaces login-failure constraint | 18, 20 | absent | none | yes |

### 3.1 Migration-history rule

Remote history is **evidence, not proof of object state**. 52 records exist; none matches a canonical version. Do not:

- run `supabase db push`
- run `supabase db reset --linked`
- run `supabase migration repair`
- delete or rewrite `supabase_migrations.schema_migrations`

Any history decision is a remote change requiring approval and a recorded command log.

## 4. Object-level summary

| Class | Count | Objects |
|---|---|---|
| 1 equivalent | 0 | no remote object matches canonical |
| 2 remote-only legacy | 52 migrations, 10 tables, 2 views, 8 enums, 15 functions, 35 triggers, 1 bucket, 1 publication | legacy prototype |
| 3 local-only (historical inventory) | 23-migration snapshot, 18 legacy-only tables, 12 enums, 11 functions, 8 triggers, 7 buckets | historical classification; current canonical migration count is 24 after Phase 3.3-E |
| 4 partially applied | 0 confirmed | needs per-migration replay diff |
| 5 conflicting | 18 tables, 4 enums, 2 audit trigger families, 1 bucket | shared names, incompatible shape |
| 6 unresolved | — | API exposed schemas, Auth config, value-level data maps |

### 4.1 Shared-name conflicts

| Canonical | Remote | Difference |
|---|---|---|
| `users` (14 cols) | `users` (15 cols) | remote carries `vendor_id`, different role model |
| `roles` (6 cols) | `roles` (5 cols) | remote uses `role_permissions` join table |
| `facilities` (11 cols) | `facilities` (18 cols) | remote carries address/contact/location fields |
| `audit_log` | `audit_logs` + `audit.logs` | two remote audit stores, neither canonical |
| `equipment_status` | `equipment_status` | 11 uppercase vs 8 lowercase labels |
| `distribution_status` | `distribution_status` | 2 vs 4 labels |
| `facility_type` | `facility_type` | 5 uppercase vs 9 mixed-case labels |
| `test_result` | `test_result` | 3 uppercase vs 3 lowercase labels |

Rename-before-create or explicit column mapping is required. A direct `CREATE TABLE` fails on the name; a direct enum `CREATE TYPE` fails on the name.

## 5. Prohibited until approved

- `supabase db push`
- `supabase db reset --linked`
- `supabase migration repair`
- remote DDL/DML, data cleanup, policy/grant changes
- function replacement
- Auth/user/MFA/password-policy changes
- Storage bucket/object changes
- Cloudflare deploy, binding, secret, or DNS changes

## 6. Recommended next action

1. Complete value-level data mapping per table (owner input required).
2. Produce and verify the encrypted backup set per [REMOTE_BACKUP_RESTORE_PLAN.md](REMOTE_BACKUP_RESTORE_PLAN.md).
3. Rehearse Strategy A and the security SQL on a disposable clone.
4. Record the clone restore log and probe matrix.
5. Obtain Gate A approval for the exact SQL, target, window, and rollback.
6. Execute only after the clone rehearsal is green.
