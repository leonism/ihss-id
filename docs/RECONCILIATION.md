# Schema and Documentation Reconciliation

> **Status:** static reconciliation only. No migration has been executed. Every claim below comes from reading `supabase/migrations/*.sql` and the documentation, not from a running database.
> **Canonical schema:** SQL. **Canonical data model:** [`ERD.md`](ERD.md). **Readiness:** [`IMPLEMENTATION_READINESS.md`](IMPLEMENTATION_READINESS.md).

## 1. Method

1. Enumerate every `CREATE TABLE` and `CREATE TYPE` in `supabase/migrations/`.
2. Compare table names, columns, constraints, and enums with the entity sections in `ERD.md`.
3. Compare documented behaviour with trigger and policy SQL.
4. Fix documentation where SQL is correct; record SQL defects as gaps to fix, not as documentation errors.
5. Re-run the static scan after every change.

Repo commands used:

```bash
grep -h "CREATE TABLE" supabase/migrations/*.sql
grep -h "CREATE TYPE" supabase/migrations/*.sql
grep -n "CREATE POLICY" supabase/migrations/20261207091000_rls_policies.sql
```

## 2. Table Inventory

21 tables exist in SQL:

`regions`, `facilities`, `roles`, `users`, `user_jurisdictions`, `engineer_facility_assignments`, `equipment_categories`, `equipment`, `distributions`, `distribution_items`, `functional_tests`, `trainings`, `handovers`, `fault_tickets`, `ticket_messages`, `downtime_records`, `maintenance_schedules`, `notifications`, `audit_log`, `file_attachments`, `equipment_status_history`.

ERD now documents all 21. Before this pass it documented 20: `user_jurisdictions` had no entity section.

## 3. Discrepancy Matrix

| ID | Item | Documentation said | SQL says | Resolution | Severity |
|---|---|---|---|---|---|
| D-01 | `user_jurisdictions` | Referenced in the RLS matrix, no entity section | Table with shape constraint and two partial unique indexes | Added ERD §4b | Resolved |
| D-02 | `functional_tests` cardinality | 1:1, `equipment_id UNIQUE` | 1:N; one row per attempt, indexed by `(equipment_id, created_at DESC)` | ERD corrected; retry model is canonical | Resolved |
| D-03 | `roles` columns | No `is_system` | `is_system BOOLEAN NOT NULL DEFAULT true` | ERD corrected | Resolved |
| D-04 | `roles.permissions` | "Consumed by API middleware" | Documentation mirror only; authorization is RLS + service | ERD and PRD corrected | Resolved |
| D-05 | `equipment` columns | Missing `maintenance_counter`, `status_reason` | Both exist | ERD corrected | Resolved |
| D-06 | `distributions` columns | Missing `estimated_delivery_date` | Exists | ERD corrected | Resolved |
| D-07 | `audit_log.action` | `VARCHAR(50)` | Enum `audit_action` | ERD corrected | Resolved |
| D-08 | `audit_log.request_id` | Not documented | Column exists; trigger never populates it | ERD corrected; gap recorded in `AUDIT.md` §2.1 | Open gap |
| D-09 | Downtime creation | AUTO_SLA job creates downtime at 24 h | Only the ticket-progress trigger creates downtime; `AUTO_SLA` is unused | ERD/PRD corrected; SLA job is a target feature | Open gap |
| D-10 | Verified test/training immutability | "Verified records locked" | No lock existed | Trigger guards added: `FUNCTIONAL_TEST_VERIFIED_IMMUTABLE`, `TRAINING_VERIFIED_IMMUTABLE` | Fixed in SQL (unexecuted) |
| D-11 | `users_read` policy | Own profile or Platform Admin | Also allowed every same-facility peer | Policy tightened to own profile or Platform Admin | Fixed in SQL (unexecuted) |
| D-12 | `public.can_view_ticket` | Helpers live in `private`, `search_path` pinned | Wrapper was created in exposed `public` with `search_path = public` | Moved to `private`, `search_path = ''` | Fixed in SQL (unexecuted) |
| D-13 | Service utilization table | ADR 0007 expects `service_reports` import table | No such table exists | KPI-11 is marked unavailable; no query may claim it | Open gap |
| D-14 | `equipment_status_history` reference fields | Documented | `reference_type`, `reference_id` exist | Match | None |
| D-15 | `facilities.aspak_code` uniqueness | Not documented | Partial unique index where not null | ERD unchanged; index list is advisory | Doc note |
| D-16 | `regions` uniqueness | Not documented | Unique `city_code` where not null | Doc note | Doc note |
| D-17 | Index list | Lists indexes by intent | Some names differ; extra indexes exist (`idx_ft_*`, `idx_efa_*`, partial indexes) | Index strategy section is advisory, SQL is canonical | Doc note |
| D-18 | `ticket_messages` delete | "CASCADE DELETE" | `ON DELETE CASCADE`, but `authenticated` has no DELETE grant | Match with grant restriction | None |
| D-19 | `equipment_status_history.from_status` type | `VARCHAR(50)` | Enum `equipment_status` | ERD corrected | Resolved |
| D-20 | `downtime_records.resolve_date` | Implies resolution timestamp | Date-only; hour math uses `created_at`/`resolved_hours` | `KPI.md` states event-time rule | Resolved |
| D-21 | Seed table `service_reports` in traceability | Referenced in readiness traceability | Table absent | Traceability row marked unavailable | Open gap |
| D-22 | `fault_tickets` SLA | "24 hr SLA" | `DEFAULT now() + INTERVAL '24 hours'` | Match | None |
| D-23 | Audit `LOGIN`, `LOGIN_FAILURE`, role events | Named as audit actions | `audit_action` enum has no such values | `AUDIT.md` maps them to closest values until enum extension | Open gap |
| D-24 | `users.is_super_admin` | ADR 0009 requires it | Column, helper, and guard trigger exist in migration `20261207091500` | Implemented; runtime proof pending | Resolved in SQL |
| D-25 | API contract ownership | `Implementation.md` §4 owned envelopes, errors, headers, pagination, and idempotency; PRD §K owned a second endpoint list | Both duplicated each other and disagreed on auth | `API.md` owns the wire contract; `Implementation.md` §4 and PRD §K/L defer to it | Resolved in docs |
| D-26 | Storage coverage | `file_attachments` allows `DISTRIBUTION` and `UJI_FUNGSI` | Buckets and `storage_bucket_type_ok` mapping added in migration `20261207091400` | OD-13 closed | Resolved in SQL |
| D-27 | Guidance hub | PRD N.3 requires documents, versions, publish state, MP4 | No table, no `GUIDANCE` entity type, no `video/mp4` MIME | Module deferred; OD-12 opened | Open gap |
| D-28 | QR media type | Bucket allows PNG and SVG | `file_attachments.mime_type` has no `image/svg+xml` | API serves PNG only | Doc constraint |
| D-30 | Upload media types | Metadata allows DOC and DOCX | No bucket allows DOC or DOCX | API accepts PDF, JPEG, PNG only | Doc constraint |
| D-31 | `supabase/README.md` migration sequence | README described 14 migrations, PG15, 22 assertions | Actual 23 migrations, PG17, 104 assertions, 8 buckets | README replaced with actual inventory | Resolved |
| D-32 | RLS test-count wording | Readiness implied 22 assertions as full coverage | 104 assertions written across 4 files; 24 matrix cases | Readiness/RLS matrix reconciled | Resolved in docs |
| D-33 | `file_attachments` metadata update | Uploader could retarget identity fields | `public.guard_file_attachment_identity()` rejects identity changes | Implemented in migration `20261207091400` | Resolved in SQL |
| D-29 | Idempotency and export state | `Implementation.md` §4.7 promises 24-hour replay; PRD N.4 promises async exports | No idempotency or export table | Semantics kept, storage gap stated; OD-11 opened | Open gap |

## 4. Enum Inventory

| Enum | Values | Used by |
|---|---|---|
| `equipment_status` | `PENDING_DELIVERY`, `ON_DELIVERY`, `DELIVERED`, `INSTALLATION`, `FUNCTIONAL_TEST`, `TRAINING`, `HANDOVER`, `ACTIVE`, `UNDER_MAINTENANCE`, `DOWNTIME`, `DECOMMISSIONED` | `equipment.status`, history from/to |
| `distribution_status` | `ON_DELIVERY`, `SELESAI` | `distributions.status` |
| `handover_status` | `PENDING`, `SELESAI` | `handovers.status` |
| `facility_type` | `PUSKESMAS`, `RSUD`, `RSIA`, `RS_RUJUKAN`, `KLINIK` | `facilities.facility_type` |
| `ticket_status` | `PENDING`, `ON_PROGRESS`, `SELESAI` | `fault_tickets.status` |
| `ticket_fault` | `HARDWARE`, `SOFTWARE`, `POWER_BATTERY`, `OTHER` | `fault_tickets.fault_type` |
| `followup_action` | `SERVICE`, `RETURN`, `DISKUSI` | `fault_tickets.follow_up_action` |
| `test_result` | `LULUS`, `GAGAL`, `PENDING` | `functional_tests` |
| `training_status` | `MENUNGGU_JADWAL`, `TERJADWAL`, `LULUS`, `GAGAL`, `BELUM_DILAKSANAKAN` | `trainings.status` |
| `pm_status` | `BELUM_SELESAI`, `SELESAI` | `maintenance_schedules.status` |
| `downtime_status` | `ON_PROGRESS`, `RESOLVED` | `downtime_records.status` |
| `trigger_type` | `MANUAL`, `AUTO_SLA` | `downtime_records.trigger_type` (`AUTO_SLA` unused) |
| `notif_type` | `PM_DUE`, `TICKET_CREATED`, `TICKET_RESPONDED`, `TICKET_RESOLVED`, `SLA_BREACH`, `DELIVERY_ARRIVED`, `HANDOVER_COMPLETE` | `notifications.type` |
| `audit_action` | `CREATE`, `UPDATE`, `DELETE`, `STATUS_CHANGE`, `LOGIN`, `FILE_UPLOAD` | `audit_log.action` |
| `actor_type` | `USER`, `SYSTEM` | `audit_log`, `equipment_status_history` |
| `jurisdiction_level` | `PROVINCE`, `CITY` | `user_jurisdictions.level` |

No enum value is invented by the documentation. Where documentation needs an event that has no enum value, the mapping is named in `AUDIT.md`.

## 5. Migration Order

| Order | File | Creates |
|---|---|---|
| 1 | `20261207090000_enums.sql` | 16 enums |
| 2 | `20261207090100_regions_facilities.sql` | `regions`, `facilities` |
| 3 | `20261207090200_roles_users_jurisdictions.sql` | `roles`, `users`, `user_jurisdictions` |
| 4 | `20261207090300_equipment.sql` | `equipment_categories`, `equipment` |
| 5 | `20261207090400_distributions.sql` | `distributions`, `distribution_items` |
| 6 | `20261207090500_testing_training_handover.sql` | `functional_tests`, `trainings`, `handovers` |
| 7 | `20261207090600_tickets_downtime_pm_notifications.sql` | `fault_tickets`, `ticket_messages`, `downtime_records`, `maintenance_schedules`, `notifications` |
| 8 | `20261207090700_files_history_assignments.sql` | `file_attachments`, `equipment_status_history`, `engineer_facility_assignments` |
| 9 | `20261207090800_audit_log.sql` | `audit_log` |
| 10 | `20261207090900_rls_helpers.sql` | `private` schema, identity helpers |
| 11 | `20261207091000_rls_policies.sql` | Grants, RLS enablement, policies, ticket wrapper |
| 12 | `20261207091100_triggers.sql` | Lifecycle, ticket, downtime, PM, audit triggers |
| 13 | `20261207091200_storage_buckets.sql` | Buckets and Storage policies |
| 14 | `20261207091300_security_hardening.sql` | Append-only guards, role guard, metadata fix |
| 15 | `20261207091400_od13_storage_evidence_buckets.sql` | Two buckets, bucket/entity mapping, attachment identity guard |
| 16 | `20261207091500_super_admin.sql` | `is_super_admin`, helper, guard trigger |
| 17 | `20261207091600_active_user_identity_guard.sql` | Inactive profile cannot resolve an identity |
| 18 | `20261208010000_auth_login_failure_audit.sql` | Anonymous `LOGIN_FAILURE` audit exception |
| 19 | `20261208011000_audit_read_scope_hardening.sql` | Audit read scope |
| 20 | `20261208012000_audit_login_failure_constraint_fix.sql` | Boolean-safe constraint |
| 21 | `20261208013000_audit_read_scope_tighten.sql` | Tighter audit read scope |
| 22 | `20261208014000_audit_read_scope_auth_only_personal.sql` | Auth-only personal audit scope |
| 23 | `20261208015000_audit_login_failure_payload_shape.sql` | Full anonymous payload shape |

Dependency check: no table references a table created later. `equipment` references `facilities` and `equipment_categories`; `distributions` references `users`; tickets reference equipment/facilities/users; history references equipment/users. All earlier.

## 6. Document Corrections Applied

| Document | Correction |
|---|---|
| `ERD.md` | 21st table, 1:N functional tests, missing columns, enum types, audit `request_id`, downtime trigger truth |
| `PRD.md` | Module catalogue, workflows, permission catalogue, RBAC enforcement and admin safeguards |
| `UXDS.md` | Ten UI states, form lifecycle, upload and accessibility contracts, form inventory |
| `ARCHITECTURE.md` | New; Drizzle boundary, JWT propagation, Cloudflare/Nuxt facts, 11 diagrams |
| `Implementation.md` | New; API contract, error catalogue, sequence, gates |
| `AUDIT.md` | New; capture, immutability, gaps |
| `SEEDS.md` | New; environment matrix, idempotency, Auth provisioning |
| `KPI.md` | New; availability, MTTR, exclusions, unavailable utilization |
| `RLS_MATRIX.md` | New; table-by-table policy matrix and negative tests |
| `TECH_STACK.md` | ORM and runtime notes |
| `DOCUMENTATION.md` | Index updated |

## 7. Remaining contradictions

None are left unrecorded. The open items are gaps, not conflicting statements:

1. Row-trigger audit rows do not populate `request_id`, IP, or user agent. Auth service events do.
2. SLA job and `AUTO_SLA` are not implemented.
3. `service_reports` table is absent; utilization KPI is unavailable.
4. Audit enum has no dedicated login/export/role values; auth events map to `LOGIN`/`UPDATE` with an `after_data.event` discriminator.
5. The database has not been executed on this host; CI is the execution gate.
6. Guidance hub has no persistence model (OD-12).
7. Idempotency and export state have no store (OD-11).
8. Hosted production schema divergence remains unreconciled (OD-01).

Each is tracked in the readiness report with an owner and an unblock condition.
