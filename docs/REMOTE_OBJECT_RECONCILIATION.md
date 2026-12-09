# Remote Object Reconciliation Matrix — Phase 3.3-B

**Status:** Historical read-only inventory complete. No remote change made.

> The inventory below records the repository snapshot at the time of the original comparison (23 canonical migrations vs 52 hosted migration records). The canonical repository now has 24 migrations after Phase 3.3-E. The remote inventory figures are historical and must not be interpreted as a fresh check after that change.
**Project:** `ihss` — `uitozuuuvypkqdnslsij` (`ap-northeast-1`, PostgreSQL `17.11.0.003`)
**Date:** 2026-12-09
**Method:** Supabase project metadata, migration listing, security advisor, and SELECT-only SQL against `pg_catalog`, `information_schema`, `storage`, and `auth`. One `BEGIN; SET LOCAL ROLE anon; SELECT …; ROLLBACK;` probe was used to verify effective row visibility. No DDL, DML, Auth, Storage, or configuration change was executed.

Related: [security remediation design](PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md), [security remediation plan](REMOTE_SECURITY_REMEDIATION_PLAN.md), [backup and restore plan](REMOTE_BACKUP_RESTORE_PLAN.md).

The Phase 3.3 live audit document is on the unmerged PR #35 branch: <https://github.com/leonism/ihss-id/blob/codex/ihss-phase-3-3-remote-audit/docs/PHASE_3_3_REMOTE_SUPABASE_AUDIT.md>.

## 1. Scope and preservation rules

- The existing project is the target. Replacement or deletion is not permitted.
- Every object below is treated as owned until classification proves otherwise. Absence from the canonical migrations is **not** evidence of disposability.
- The 22 Auth users, the `ihss` Storage bucket, and all row data are preservation-sensitive.
- Canonical baseline in this branch: 23 migrations (`20261207090000`–`20261208015000`), 21 public tables, 16 enums, 11 functions, 8 triggers, 8 private buckets.

## 2. Verified inventory summary

| Metric | Live value |
|---|---|
| Remote migration records | **52** (latest `20260505144513`) |
| Canonical migrations | 23 |
| Schemas with application objects | `public`, `audit` |
| Public tables | 28 |
| Public views | 2 |
| Public enums | 12 |
| Public + audit functions | 15 (10 `SECURITY DEFINER`) |
| Public non-internal table triggers | 35 (audit: 0; event triggers: 7, separate category) |
| Foreign keys | 50 (42 without a covering index) |
| Indexes | `public` 50, `audit` 96 |
| Sequences | 2 (`public.facility_code_seq`, `audit.logs_id_seq`) |
| Extensions | 7 |
| Publications | 1 (`supabase_realtime`) |
| Auth users | 22 (all confirmed) |
| Storage buckets | 1 (`ihss`, private, 5 MiB limit) |
| Storage objects | 0 (0 bytes) |
| Database size | 28 MB |
| `audit.logs` child partitions | 24 (`2026_01`–`2027_12`) |
| `audit.logs` rows | 1427, all in `logs_2026_05` |
| Edge Functions | 0 |

Corrected from the earlier audit: the remote migration count is **52**, not 51, and the canonical baseline is **23 migrations**, not 16.

## 3. Schema-level inventory

| Schema | Tables | Views | Sequences | Notes |
|---|---|---|---|---|
| `public` | 28 | 2 | 1 | Legacy prototype; only 3 names overlap canonical |
| `audit` | 1 partitioned + 24 partitions | 0 | 1 | RLS on parent, disabled on all children |
| `auth` | 27 | 0 | 1 | Managed by Supabase; 22 users |
| `storage` | — | — | — | 1 private bucket, 0 objects |
| `realtime` | 2 + 1 partitioned | 0 | 1 | Managed; publication covers 2 public tables |
| `extensions`, `vault`, `graphql*` | — | 4 views in `extensions` | — | Managed |

## 4. Public table matrix

Classification: 1 equivalent, 2 remote-only legacy, 3 local-only, 4 partially applied, 5 conflicting effect/shape, 6 unresolved.

| # | Remote object | Kind | Rows | Cols | Canonical counterpart | Class | Disposition (proposed) |
|---|---|---|---|---|---|---|---|
| 1 | `audit_logs` | table | 3696 | 9 | `audit_log` (10 cols) | 5 | Preserve data; migrate into canonical `audit_log` or archive; do not drop before sign-off |
| 2 | `dashboard_metrics` | table | 180 | 4 | none | 2 | Preserve; decide archive vs drop after owner sign-off |
| 3 | `distribution_carriers` | table | 12 | 5 | `distributions.carrier` text | 2 | Preserve; map carrier names before any drop |
| 4 | `distribution_logs` | table | 181 | 20 | `distributions` + `distribution_items` | 5 | Preserve; map to canonical distributions |
| 5 | `documents` | table | 270 | 8 | `file_attachments` | 5 | Preserve metadata; reconcile Storage paths |
| 6 | `downtime_logs` | table | 20 | 10 | `downtime_records` | 5 | Preserve; map statuses |
| 7 | `event_logs` | table | 0 | 7 | none | 2 | Empty; low risk, still requires approval |
| 8 | `facilities` | table | 24 | 18 | `facilities` (11 cols) | 5 | **Preserve**; canonical table is incompatible, needs transform |
| 9 | `handover_records` | table | 113 | 11 | `handovers` | 5 | Preserve; map evidence paths |
| 10 | `incident_comments` | table | 0 | 5 | `ticket_messages` | 5 | Empty; low risk |
| 11 | `issue_reports` | table | 247 | 13 | `fault_tickets` | 5 | Preserve; map severity/status enums |
| 12 | `maintenance_logs` | table | 101 | 15 | `maintenance_schedules` | 5 | Preserve; map schedule/proof fields |
| 13 | `master_districts` | table | 7277 | 4 | `regions` | 5 | Reference data; map into `regions` |
| 14 | `master_provinces` | table | 38 | 3 | `regions` | 5 | Reference data; map into `regions` |
| 15 | `master_regencies` | table | 514 | 4 | `regions` | 5 | Reference data; map into `regions` |
| 16 | `modules` | table | 12 | 5 | none (`roles.permissions` JSONB) | 2 | Preserve; map to permission keys |
| 17 | `product_categories` | table | 7 | 5 | `equipment_categories` | 5 | Preserve; map names |
| 18 | `product_manufacturers` | table | 2 | 5 | `equipment.manufacturer` text | 2 | Preserve; map to equipment |
| 19 | `product_models` | table | 3 | 4 | none | 2 | Preserve; map to equipment model text |
| 20 | `products` | table | 109 | 16 | `equipment` | 5 | **Preserve**; map serial/status/category |
| 21 | `role_permissions` | table | 84 | 7 | `roles.permissions` JSONB | 2 | Preserve; map to permission JSONB |
| 22 | `roles` | table | 7 | 5 | `roles` (6 cols) | 5 | **Preserve**; name/columns differ |
| 23 | `sla_tracking` | table | 0 | 9 | none | 2 | Empty; low risk |
| 24 | `system_settings` | table | 1 | 12 | none | 2 | Preserve; currently anon-readable |
| 25 | `test_logs` | table | 155 | 10 | `functional_tests` | 5 | Preserve; map results |
| 26 | `training_logs` | table | 150 | 10 | `trainings` | 5 | Preserve; map trainers/certs |
| 27 | `users` | table | 22 | 15 | `users` (14 cols) | 5 | **Preserve**; linked to 22 Auth users |
| 28 | `vendors` | table | 16 | 7 | none | 2 | Preserve; canonical has no vendor table |
| 29 | `v_audit_logs` | view | — | 14 | none | 2 | Drop with `audit_logs` after approval |
| 30 | `v_dashboard_stats` | view | — | 9 | none | 2 | Drop with dependent tables after approval |

### 4.1 Canonical-only tables (class 3, local-only)

`regions`, `user_jurisdictions`, `engineer_facility_assignments`, `equipment_categories`, `equipment`, `distributions`, `distribution_items`, `functional_tests`, `trainings`, `handovers`, `fault_tickets`, `ticket_messages`, `downtime_records`, `maintenance_schedules`, `notifications`, `file_attachments`, `equipment_status_history`, `audit_log`.

None may be created remotely until the reconciliation strategy and backup gates in the security plan are approved.

## 5. Enum matrix

| Remote enum | Values | Canonical | Class |
|---|---|---|---|
| `distribution_status` | 4: `processing,shipped,delivered,verified` | 2: `ON_DELIVERY,SELESAI` | 5 |
| `equipment_status` | 8: `operational,down,breakdown,maintenance,under_maintenance,functional_testing,training,retired` | 11: `PENDING_DELIVERY…DECOMMISSIONED` | 5 |
| `facility_type` | 9 mixed-case values | 5 uppercase values | 5 |
| `test_result` | 3: `pass,fail,pending` | 3: `LULUS,GAGAL,PENDING` | 5 |
| `distribution_status_v2` | 4 | none | 2 |
| `distribution_status_v3` | 4 | none | 2 |
| `equipment_category` | 7 | none | 2 |
| `incident_severity` | 4 | none | 2 |
| `incident_status` | 4 | none | 2 |
| `maintenance_status` | 4 | none | 2 |
| `product_status` | 4 | none | 2 |
| `user_role` | 11 | none | 2 |

Canonical-only enums (class 3): `actor_type`, `audit_action`, `downtime_status`, `followup_action`, `handover_status`, `jurisdiction_level`, `notif_type`, `pm_status`, `ticket_fault`, `ticket_status`, `training_status`, `trigger_type`.

**No enum name is equivalent.** The four shared names have different label sets and casing. A direct `CREATE TYPE` will fail or silently mismatch; a cast/backfill map is mandatory.

## 6. Function matrix

| Function | SECURITY DEFINER | `search_path` | Callable via RPC | Class | Triage |
|---|---|---|---|---|---|
| `audit.capture_change()` | yes | pinned `public,audit` | no (trigger) | 2 | Keep; review double-write |
| `audit.create_monthly_partition(date)` | no | mutable | yes (PUBLIC default) | 2 | Revoke from `anon`/`authenticated`; pin path |
| `public.generate_facility_code()` | no | mutable | yes | 2 | Pin path |
| `public.get_auth_facility_id()` | yes | pinned `public` | yes | 2 | Keep; revoke anon |
| `public.get_auth_role()` | yes | mutable | yes | 2 | Pin path; revoke anon |
| `public.get_auth_vendor_id()` | yes | mutable | yes | 2 | Pin path; revoke anon |
| `public.get_user_facility_id()` | yes | mutable | yes | 2 | Pin path; revoke anon |
| `public.handle_audit_log()` | yes | pinned `public` | no (trigger) | 2 | Keep; review double-write |
| `public.rls_auto_enable()` | yes | pinned `pg_catalog` | no (event trigger) | 2 | Keep |
| `public.set_audit_context(text,text)` | yes | mutable | yes | 2 | Revoke untrusted EXECUTE; values are caller-supplied |
| `public.set_updated_at()` | no | mutable | yes | 2 | Pin path |
| `public.sync_equipment_serial()` | yes | pinned `public` | no (trigger) | 2 | Keep |
| `public.sync_maintenance_denormalized()` | yes | pinned `public` | no (trigger) | 2 | Keep |
| `public.update_products_updated_at()` | no | mutable | yes | 2 | Pin path |
| `public.update_updated_at_column()` | no | mutable | yes | 2 | Pin path |

Canonical functions (class 3, local-only): `private.current_app_user_id`, `private.current_role_name`, `private.current_is_super_admin`, `private.can_access_facility`, `private.can_access_equipment`, `private.can_access_attachment`, `private.guard_super_admin_flag`, `public.validate_equipment_transition`, `public.write_audit_log`, `public.storage_bucket_type_ok`, `public.guard_file_attachment_identity`.

## 7. Trigger matrix

35 user triggers across 16 tables. Two independent audit trigger families exist:

- `audit_capture` → `audit.capture_change()` → writes `audit.logs`
- `audit_trigger` → `public.handle_audit_log()` → writes `public.audit_logs`

Both fire on `INSERT`, `UPDATE`, and `DELETE` for `distribution_logs`, `downtime_logs`, `handover_records`, `issue_reports`, `maintenance_logs`, `products`, `test_logs`, `training_logs`, `users`. The two logs disagree in count (1427 vs 3696), so the families are not equivalent and one is likely partial or duplicated. Treat as class 5 (conflicting effect) and resolve during reconciliation; do not drop either family before a row-level audit comparison.

Other triggers: `set_*_updated_at` (7), `trigger_sync_*_serial` (3), `trigger_sync_maintenance_denormalized` (1), `audit_capture` on `role_permissions` and `roles` (2), `set_incident_reports_updated_at` and `set_issue_reports_updated_at` (duplicate pair on `issue_reports`).

## 8. Partition matrix — `audit.logs`

Parent: RLS **enabled**, no primary key, no child policies. All 24 children: RLS **disabled**, no primary key, no direct `anon`/`authenticated` table grants.

| Partition | Rows | RLS | PK | Grants to anon/authenticated |
|---|---|---|---|---|
| `logs_2026_01` | 0 | off | none | none |
| `logs_2026_02` | 0 | off | none | none |
| `logs_2026_03` | 0 | off | none | none |
| `logs_2026_04` | 0 | off | none | none |
| `logs_2026_05` | **1427** | off | none | none |
| `logs_2026_06` | 0 | off | none | none |
| `logs_2026_07` | 0 | off | none | none |
| `logs_2026_08` | 0 | off | none | none |
| `logs_2026_09` | 0 | off | none | none |
| `logs_2026_10` | 0 | off | none | none |
| `logs_2026_11` | 0 | off | none | none |
| `logs_2026_12` | 0 | off | none | none |
| `logs_2027_01` | 0 | off | none | none |
| `logs_2027_02` | 0 | off | none | none |
| `logs_2027_03` | 0 | off | none | none |
| `logs_2027_04` | 0 | off | none | none |
| `logs_2027_05` | 0 | off | none | none |
| `logs_2027_06` | 0 | off | none | none |
| `logs_2027_07` | 0 | off | none | none |
| `logs_2027_08` | 0 | off | none | none |
| `logs_2027_09` | 0 | off | none | none |
| `logs_2027_10` | 0 | off | none | none |
| `logs_2027_11` | 0 | off | none | none |
| `logs_2027_12` | 0 | off | none | none |

Effective access probe: `anon` cannot `SELECT audit.logs` (`42501 permission denied for table logs`). `anon` has `USAGE` on schema `audit` but no table privilege. The advisory remains valid as defense-in-depth: any future grant on a child partition would bypass the parent policy.

## 9. Migration history matrix

All 52 remote records are class **2** (remote-only legacy): no version matches the canonical `20261207…`/`20261208…` sequence. They are preserved as history evidence and must not be repaired or rewritten.

| Version | Name | Class |
|---|---|---|
| 20260327114459 | initial_schema | 2 |
| 20260329064452 | fix_infinite_recursion | 2 |
| 20260329065900 | seed_large_dataset | 2 |
| 20260329073000 | seed_management_data | 2 |
| 20260329085800 | seed_management_v2 | 2 |
| 20260330114300 | comprehensive_schema_update | 2 |
| 20260330144000 | seed_demo_users | 2 |
| 20260330145000 | add_diagnostic_equipment_category | 2 |
| 20260330150000 | seed_demo_data | 2 |
| 20260330150500 | add_missing_equipment_statuses | 2 |
| 20260330152000 | documents_policy | 2 |
| 20260330153000 | unlock_rls_for_demo | 2 |
| 20260330155000 | consolidated_demo_fix | 2 |
| 20260401091500 | fix_dummy_data_localized | 2 |
| 20260424074000 | denormalize_equipment_serial | 2 |
| 20260424075600 | create_system_settings | 2 |
| 20260424081100 | add_equipment_missing_fields | 2 |
| 20260424081200 | seed_equipment_data | 2 |
| 20260424081300 | update_operational_date_type | 2 |
| 20260425080000 | realistic_medical_incidents | 2 |
| 20260425090000 | healthcare_professional_titles | 2 |
| 20260425100000 | maintenance_denormalization | 2 |
| 20260426231200 | live_dashboard_support | 2 |
| 20260429130000 | rbac_roles_migration | 2 |
| 20260429130001 | rbac_roles_data | 2 |
| 20260429130002 | fix_system_settings_policy | 2 |
| 20260429130100 | seed_rbac_demo_users | 2 |
| 20260430090000 | dynamic_rbac_schema | 2 |
| 20260430090001 | dynamic_rbac_seed | 2 |
| 20260430100000 | audit_schema | 2 |
| 20260430200000 | refactor_distributions_and_facilities | 2 |
| 20260430211500 | seed_50_distribution_batches | 2 |
| 20260501163200 | update_facilities_indonesia_locations | 2 |
| 20260501170000 | populate_indonesia_locations | 2 |
| 20260501180000 | backfill_facility_locations | 2 |
| 20260501190000 | add_facility_contacts_and_user_phone | 2 |
| 20260501201200 | facility_notes_and_location_uuid | 2 |
| 20260502111500 | backfill_facilities_metadata | 2 |
| 20260502123000 | robust_facilities_metadata_backfill | 2 |
| 20260502124500 | update_facility_type_enum | 2 |
| 20260502124600 | migrate_facility_type_data | 2 |
| 20260502193500 | add_facilities_updated_at | 2 |
| 20260502211500 | refactor_equipment_to_products | 2 |
| 20260502212000 | fix_remaining_logs_normalization | 2 |
| 20260504084500 | add_products_notes | 2 |
| 20260505064911 | update_distribution_logs_v2_retry | 2 |
| 20260505071112 | update_distribution_status_and_origin_v4 | 2 |
| 20260505100000 | simplify_distribution_logs | 2 |
| 20260505110000 | add_distribution_carriers | 2 |
| 20260505142544 | fix_sync_equipment_serial_function | 2 |
| 20260505143002 | fix_maintenance_denormalized_trigger | 2 |
| 20260505144513 | deep_clean_trigger_metadata | 2 |

## 10. Classification summary

| Class | Count | Objects |
|---|---|---|
| 1 equivalent | 0 | — |
| 2 remote-only legacy | 52 migrations, 10 tables, 2 views, 8 enums, 15 functions, 35 triggers, 1 bucket, 1 publication | Listed above |
| 3 local-only | 23 migrations, 18 tables, 12 enums, 11 functions, 8 triggers, 7 buckets | Listed above |
| 4 partially applied | 0 confirmed | Not proven; needs migration-by-migration object diff |
| 5 conflicting | 18 tables, 4 enums, 2 audit trigger families, 1 bucket | Name overlap with incompatible shape/values |
| 6 unresolved | — | API exposed schemas; Auth leaked-password config; object-level data maps |

## 11. Preservation-sensitive assets

| Asset | Count | Evidence | Required treatment |
|---|---|---|---|
| Auth users | 22 (all confirmed) | `auth.users` | Export and verify; never recreate project |
| `public.users` rows | 22 | table count | Map to canonical `users`; preserve `id` = `auth.users.id` |
| Storage bucket `ihss` | 1, private, 5 MiB | `storage.buckets` | Export definition; 0 objects |
| Storage objects | 0 | `storage.objects` | No content backup needed, definition only |
| Row data | 13 241 rows across 28 public tables + 1 427 `audit.logs` rows | exact counts | Full logical dump before any change |
| Audit rows | 1427 (`audit.logs`) + 3696 (`public.audit_logs`) | counts | Preserve both until reconciled |

## 12. Gaps not verified in this session

1. **API exposed schemas.** PostgREST schema list is project configuration, not queryable from SQL. `audit` schema `USAGE` is granted to `anon`/`authenticated`; whether `audit` is exposed through the Data API is unconfirmed.
2. **Auth leaked-password protection.** Recorded as disabled in the earlier dashboard review; not independently re-read here.
3. **Column-level data mapping.** Table-level counts and column names are verified; value-level transform rules (status maps, facility codes, evidence paths) require owner input.
4. **Migration object effects.** Class 4/5 splits per migration need a clean-room replay comparison.
5. **Duplicate audit trigger semantics.** Both families fire, but the row-count gap is unexplained. Needs a controlled replay on a clone.
