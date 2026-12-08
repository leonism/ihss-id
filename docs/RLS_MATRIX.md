# RLS and Authorization Matrix

> **Canonical source for:** per-table row-level security, grants, `SECURITY DEFINER` review, service-role boundaries, Storage policies, and negative tests.
> **Policy SQL:** `supabase/migrations/20261207090900_rls_helpers.sql`, `20261207091000_rls_policies.sql`, `20261207091200_storage_buckets.sql`, `20261207091300_security_hardening.sql`.
> **Executed?** No. Everything below is a reading of the SQL, not a test result.

## 1. Identity Model

| Helper (schema `private`) | Returns | Used for |
|---|---|---|
| `current_app_user_id()` | `users.id` for `auth.uid()` | Ownership, actor |
| `current_role_name()` | one of five roles | Role gates |
| `current_facility_id()` | `users.facility_id` | Own-facility checks |
| `current_region_id()` | `users.region_id` | Legacy region hint |
| `is_active_app_user()` | active profile exists | Reference reads |
| `is_national_scope()` | `PLATFORM_ADMIN` or `KEMENKES` | National read |
| `is_platform_admin()` | `PLATFORM_ADMIN` | Admin write |
| `has_region_access(region_id)` | jurisdiction match | Dinas scope |
| `can_access_facility(facility_id)` | facility scope | Tenant isolation |
| `can_access_equipment(equipment_id)` | equipment scope | Equipment-derived reads |
| `can_access_ticket(ticket_id)` | ticket scope | Attachment scope |
| `can_access_attachment(entity_type, entity_id)` | owning-entity scope | Files/Storage |
| `can_view_ticket(ticket_id)` | ticket read scope | Ticket policies |

Rules:

- No policy reads `app.*` or a client-supplied user id.
- `search_path = ''`; all object references are schema-qualified.
- `EXECUTE` is revoked from `PUBLIC` and granted to `authenticated`.
- The helpers live in `private`, a schema not exposed through the Data API.
- `authenticated` has `USAGE` on `private` but no table privileges there.

## 2. Grants

| Object set | `anon` | `authenticated` |
|---|---|---|
| Tables in `public` | No privileges | `SELECT, INSERT, UPDATE, DELETE` granted, then constrained below |
| `audit_log`, `equipment_status_history` | None | `SELECT` only |
| `downtime_records` | None | `SELECT` only |
| `notifications` | None | `SELECT`, `UPDATE` |
| Delete on reference/operational tables | None | Revoked |
| Sequences | None | `USAGE, SELECT` |

Grant removal matters: a policy can only narrow a grant, never widen one. Adding a table later requires an explicit grant and RLS enablement in the same migration.

## 3. Table Matrix

Legend: **R** = read policy exists; **I/U/D** = insert/update/delete policy; **—** = no policy and no grant.

| Table | R | I | U | D | Scope predicate |
|---|---|---|---|---|---|
| `regions` | R | admin | admin | — | Any active user reads; Platform Admin writes |
| `facilities` | R | admin | admin | — | `can_access_facility(id)`; Platform Admin writes |
| `roles` | R | admin | admin | — | Any active user reads; Platform Admin writes |
| `users` | R | admin | admin | — | Own profile or Platform Admin |
| `user_jurisdictions` | R | admin | admin | — | Own rows or Platform Admin |
| `engineer_facility_assignments` | R | admin | admin | — | Own assignments or Platform Admin |
| `equipment_categories` | R | admin | admin | — | Any active user reads; Platform Admin writes |
| `equipment` | R | admin | admin | — | `can_access_equipment(id)`; Platform Admin writes |
| `distributions` | R | admin | admin + own-facility FA | — | `can_access_facility(facility_id)` |
| `distribution_items` | R | admin | admin | — | Parent distribution scope |
| `functional_tests` | R | FE assigned or admin | FE assigned or admin | — | `can_access_facility(facility_id)` |
| `trainings` | R | FE assigned or admin | FE assigned or admin | — | `can_access_facility(facility_id)` |
| `handovers` | R | admin | admin | — | `can_access_facility(facility_id)` |
| `fault_tickets` | R | FA own facility or admin | admin | — | `can_view_ticket(id)` |
| `ticket_messages` | R | ticket scope + sender = self | — | — | `can_view_ticket(ticket_id)` |
| `downtime_records` | R | — | — | — | `can_access_facility(facility_id)`; triggers write as definer |
| `maintenance_schedules` | R | admin | admin + FA own + FE assigned | — | `can_access_facility(facility_id)` |
| `notifications` | R | — | own rows | — | `user_id = current_app_user_id()` |
| `audit_log` | R | — | — | — | `PLATFORM_ADMIN`, `KEMENKES` |
| `file_attachments` | R | uploader or entity scope | uploader or admin | admin | `can_access_attachment` |
| `equipment_status_history` | R | — | — | — | `can_access_equipment(equipment_id)` |

### 3.1 Notes that matter

1. `fault_tickets_update` is Platform Admin only. A Facility Admin cannot edit a ticket after creation; messages are the facility channel.
2. `ticket_messages` has no update or delete policy. The thread is immutable.
3. `downtime_records` has no DML grant for app roles. Only `SECURITY DEFINER` triggers write it.
4. `maintenance_schedules` insert is Platform Admin only; the successor row is created by the PM trigger as the table owner.
5. `users_read` was tightened to own profile or Platform Admin; same-facility peers cannot read each other's email or phone.
6. `notifications` update is limited to own rows; `user_id` cannot be changed to another user because the `WITH CHECK` repeats the ownership predicate.
7. `file_attachments_update` allows the uploader to change metadata for an entity they can still access; content replacement is a new version row.
8. `equipment_status_history` is written only by the lifecycle trigger; app roles read only.

## 4. SECURITY DEFINER Review

| Function | Schema | Writes? | `search_path` | Grants | Risk |
|---|---|---|---|---|---|
| `current_app_user_id` | `private` | No | `''` | authenticated | Low |
| `current_role_name` | `private` | No | `''` | authenticated | Low |
| `current_facility_id` | `private` | No | `''` | authenticated | Low |
| `current_region_id` | `private` | No | `''` | authenticated | Low |
| `is_national_scope` | `private` | No | `''` | authenticated | Low |
| `is_platform_admin` | `private` | No | `''` | authenticated | Low |
| `is_active_app_user` | `private` | No | `''` | authenticated | Low |
| `has_region_access` | `private` | No | `''` | authenticated | Low |
| `can_access_facility` | `private` | No | `''` | authenticated | Low |
| `can_access_equipment` | `private` | No | `''` | authenticated | Low |
| `can_access_ticket` | `private` | No | `''` | authenticated | Low |
| `can_access_attachment` | `private` | No | `''` | authenticated | Low |
| `can_view_ticket` | `private` | No | `''` | authenticated | Low |
| `validate_equipment_transition` | `public` | Yes (history) | `public` | trigger only | Medium: definer writes history |
| `apply_distribution_receipt` | `public` | Yes (equipment) | `public` | trigger only | Medium: definer updates equipment |
| `open_ticket_downtime` | `public` | Yes | `public` | trigger only | Medium |
| `close_ticket_downtime` | `public` | Yes | `public` | trigger only | Medium |
| `complete_pm_cycle` | `public` | Yes | `public` | trigger only | Medium |
| `write_audit_log` | `public` | Yes (audit) | `public` | trigger only | High if called directly; `EXECUTE` revoked |
| `apply_handover_completion` | `public` | Yes | `public` | trigger only | Medium |

Findings:

- The identity helpers are correctly isolated in `private`.
- `can_view_ticket` was moved from `public` to `private`; leaving it in `public` exposed a definer function through the Data API.
- Trigger functions remain in `public` but are revoked from `PUBLIC`; they are only reachable as triggers. Their `search_path` is `public`, which is acceptable only because they qualify referenced objects. A later hardening pass can pin `search_path = ''` and qualify every reference.
- No definer function accepts a caller-supplied role or user id as authority.

## 5. Service-Role Boundary

| Use | Allowed | Control |
|---|---|---|
| Auth Admin API (invite, MFA reset) | Yes, server only | Secret key in Worker secret |
| Seed/bootstrap | Yes, offline | Separate script, not request path |
| Cron/queue jobs | Yes | Signed job, idempotency key, `SYSTEM` audit |
| Ordinary user read/write | **No** | Supabase client with user JWT |
| Reporting | Read-only role | Direct pooled connection, aggregate only |
| Client bundle | **Never** | Build check rejects the key name |

If a service-role query must touch tenant data, it filters by an explicit id and writes an audit row that names the system job. It never uses service role to "make RLS work".

## 6. Storage Policies

| Bucket | Entity type | Limit | Read scope | Write scope |
|---|---|---|---|---|
| `evidence` | `TICKET` | 10 MB, PDF/JPG/PNG | `can_access_attachment` | Active user with ticket access + `owner = auth.uid()` |
| `pm-proofs` | `PM` | 10 MB, PDF/JPG/PNG | PM's facility scope | Same |
| `handover-docs` | `HANDOVER` | 10 MB, PDF | Handover facility scope | Same |
| `training-docs` | `TRAINING` | 10 MB, PDF/JPG/PNG | Training facility scope | Same |
| `service-reports` | `TICKET` | 10 MB, PDF/JPG/PNG | Ticket scope | Same |
| `qr-codes` | `EQUIPMENT` | 1 MB, PNG/SVG | Equipment scope | Same |

Path: `<entity_type>/<entity_id>/<filename>`. The storage policy checks four things: bucket is known, entity id parses as UUID, bucket matches the entity type (`storage_bucket_type_ok`), and the caller passes `can_access_attachment`. Delete is Platform Admin only.

Repository-side limit is 5 MB per [`PRD.md`](PRD.md); the bucket limit is a hard ceiling at 10 MB. The application enforces the smaller number. This difference is intentional and recorded.

## 7. Negative Tests

The following must exist and pass before any claim of tenant isolation.

**Count reconciliation (actual):** `supabase/tests/database_contracts.test.sql` has **22 pgTAP assertions** (`SELECT plan(22)`). They were **not executed** in this review (no Docker/Supabase CLI, no remote run). This matrix lists **24 cases**; rows marked Written/Partially written correspond to assertions present in that file, rows marked Planned/Blocked are **not written**. Do not report "24 passing" or "22 passing" without execution evidence.

| # | Test | Expected | State |
|---|---|---|---|
| 1 | FA reads own equipment | 1 row | Written |
| 2 | FA reads other facility equipment | 0 rows | Written |
| 3 | FA reads only own profile | 1 row | Written |
| 4 | FA updates another facility distribution | 0 rows affected | Planned |
| 5 | FE reads unassigned facility equipment | 0 rows | Planned |
| 6 | FE inserts a test in an unassigned facility | Rejected | Planned |
| 7 | Dinas reads inside province | Rows | Planned |
| 8 | Dinas reads outside province | 0 rows | Planned |
| 9 | Dinas reads ticket outside jurisdiction | 0 rows | Planned |
| 10 | Kemenkes inserts equipment | Rejected | Planned |
| 11 | Anon reads any table | 0 rows / permission denied | Partially written (audit grant) |
| 12 | FA inserts a ticket for another facility | Rejected | Planned |
| 13 | FA updates a ticket status | 0 rows | Planned |
| 14 | FA deletes a ticket message | Permission denied | Planned |
| 15 | Engineer reads ticket list | 0 rows | Planned |
| 16 | Non-admin updates a region | Rejected | Planned |
| 17 | User grants self a different role | Rejected | Planned |
| 18 | Last super-admin demotes self | Rejected (after ADR 0009 migration) | Blocked |
| 19 | Audit update/delete | Rejected | Written |
| 20 | Verified test update | Rejected | Planned (trigger added) |
| 21 | Verified training update | Rejected | Planned (trigger added) |
| 22 | Storage upload with wrong bucket/entity pair | Rejected | Planned |
| 23 | Storage read outside entity scope | Rejected | Planned |
| 24 | Service-role key absent from client bundle | Build check | Planned |

## 8. Known Gaps

1. No policy has been executed; the matrix is a static reading.
2. `is_super_admin` and its guard do not exist yet (ADR 0009).
3. `file_attachments_update` lets an uploader update metadata with no column restriction, including `object_path`/`bucket`/`entity_type`/`entity_id`. Unique index prevents collisions but not retargeting. Proposed fix (OD-13 follow-up, not applied): DB trigger/check restricting updates to version-state fields only (`is_current` and controlled version transition) and rejecting identity-field changes.
4. Trigger functions in `public` keep `search_path = public`; qualification is present, but pinning is a follow-up.
5. No rate limiting or abuse control exists at the database layer; it belongs to the server.
6. Storage bucket limits (10 MB) differ from the UX limit (5 MB); the application is authoritative for users.
7. OD-13: `DISTRIBUTION` and `UJI_FUNGSI` are in file/entity scope but have no matching storage bucket or `storage_bucket_type_ok` mapping. Upload/download for mandatory distribution receipt and uji-fungsi evidence is blocked until migration is applied.
