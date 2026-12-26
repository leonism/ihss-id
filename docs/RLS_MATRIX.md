# RLS and Authorization Matrix

> **Canonical source for:** per-table row-level security, grants, `SECURITY DEFINER` review, service-role boundaries, Storage policies, and negative tests.
> **Policy SQL:** `supabase/migrations/20261207090900_rls_helpers.sql`, `20261207091000_rls_policies.sql`, `20261207091200_storage_buckets.sql`, `20261207091300_security_hardening.sql`, `20261207091400_od13_storage_evidence_buckets.sql`, `20261207091500_super_admin.sql`.
> **Executed?** The database baseline has previously passed GitHub-hosted clean-room CI, but this auth remediation branch adds no database migration. The exact current branch commit still requires its own pull-request CI run before any new claim.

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
| `fault_tickets` | R | — | — | — | `can_view_ticket(id)`; all writes use guarded RPCs: create/evidence for FA own facility or admin; progress/resolve Platform Admin only |
| `ticket_messages` | R | — | — | — | `can_view_ticket(ticket_id)`; immutable message creation uses `post_ticket_message` RPC |
| `downtime_records` | R | — | — | — | `can_access_facility(facility_id)`; triggers write as definer |
| `maintenance_schedules` | R | — | — | — | `pm_read` via `can_access_facility(facility_id)`; completion only through `complete_maintenance_schedule` RPC (Platform Admin, own-facility FA, assigned FE) |
| `notifications` | R | — | own rows (read-only transition) | — | `user_id = current_app_user_id()`; trigger permits only `is_read: false → true` and rejects content/recipient mutation |
| `audit_log` | R | — | — | — | super-admin: full; KEMENKES/ordinary PLATFORM_ADMIN: own `auth` rows + approved shared reference (`regions`,`equipment_categories`,`roles`) |
| `file_attachments` | R | uploader or entity scope | uploader or admin | admin | `can_access_attachment` |
| `equipment_status_history` | R | — | — | — | `can_access_equipment(equipment_id)` |

### 3.1 Notes that matter

1. `fault_tickets` has no authenticated INSERT/UPDATE/DELETE grants. `create_fault_ticket`, `attach_ticket_evidence`, `progress_fault_ticket`, and `resolve_fault_ticket` are the only write paths. Facility Admins can create and attach evidence only within their facility; only Platform Admin can progress or resolve.
2. `ticket_messages` has no authenticated INSERT/UPDATE/DELETE grants. `post_ticket_message` creates immutable messages after checking ticket scope and sender identity.
3. `downtime_records` has no DML grant for app roles. Only `SECURITY DEFINER` ticket triggers write it; closing one ticket does not resolve shared downtime while another ticket remains open.
4. `maintenance_schedules` has no authenticated INSERT/UPDATE/DELETE. The only write path is `complete_maintenance_schedule`; `complete_pm_cycle` creates the successor as the table owner. A partial unique index enforces one open cycle per equipment.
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

### 4.1 Audit read scope (reconciled)

`audit_log_read` is enforced by forward migrations (`20261208011000`, `20261208013000`, `20261208014000`). Super-admin (`PLATFORM_ADMIN` + `users.is_super_admin=true`) has full cross-tenant read. Ordinary PLATFORM_ADMIN and KEMENKES have read-only access to own `auth` rows (`table_name='auth' AND user_id = private.current_app_user_id()`) and approved global shared-reference rows (`regions`, `equipment_categories`, `roles`). Facility audit rows are not shared-reference readable. Dinas/Facility Admin/Field Engineer/inactive/anonymous have no direct audit_log read. Authenticated direct INSERT/UPDATE/DELETE remain denied.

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


## 5.1 Distribution mutation boundary

Distribution writes are performed through three active-user-checked SECURITY DEFINER RPCs:

| RPC | Caller | Mutation | Controls |
|---|---|---|---|
| \`public.create_distribution(...)\` | Platform Admin | Creates the batch and batch items; advances linked equipment \`PENDING_DELIVERY → ON_DELIVERY\` | Locks equipment rows; only accepts active destination facilities and eligible/unassigned equipment; writes distribution reference to lifecycle history |
| \`public.update_distribution_metadata(...)\` | Platform Admin | Updates carrier, resi and estimated delivery date | \`ON_DELIVERY\` only; \`updated_at\` compare-and-swap |
| \`public.confirm_distribution_receipt(...)\` | Destination Facility Admin or Platform Admin | Sets receipt data and \`SELESAI\` | Confirms current actor and destination scope; requires a registered, actor-owned Storage object and optional matching ETag |

Authenticated direct \`INSERT\`, \`UPDATE\` and \`DELETE\` grants on \`distributions\` and \`distribution_items\` are revoked. The RLS read policies continue to expose only the caller's permitted facility scope. The \`distributions_update\` policy is Platform Admin-only; a destination Facility Admin cannot edit receipt/status fields through the Data API and must use the receipt RPC.

The receipt trigger then updates every linked \`ON_DELIVERY\` equipment row to \`DELIVERED\` and sets its destination facility in the same transaction. The transition guard checks that the equipment is linked to the distribution ID in \`distribution_items\`; the status-history trigger and audit trigger record the transition. A partial batch update raises an exception and rolls back the receipt.

## 6. Storage Policies

| Bucket | Entity type | Limit | Read scope | Write scope |
|---|---|---|---|---|
| `evidence` | `TICKET` | 10 MB, PDF/JPG/PNG | `can_access_attachment` | Active user with ticket access + `owner_id = auth.uid()::text` |
| `pm-proofs` | `PM` | 10 MB, PDF/JPG/PNG | PM's facility scope | Same |
| `handover-docs` | `HANDOVER` | 10 MB, PDF | Handover facility scope | Same |
| `training-docs` | `TRAINING` | 10 MB, PDF/JPG/PNG | Training facility scope | Same |
| `service-reports` | `TICKET` | 10 MB, PDF/JPG/PNG | Ticket scope | Same |
| `qr-codes` | `EQUIPMENT` | 1 MB, PNG/SVG | Equipment scope | Same |
| `distribution-receipts` | `DISTRIBUTION` | 10 MB Storage ceiling, 5 MiB app limit, PDF/JPG/PNG | Distribution facility scope | Active destination Facility Admin or Platform Admin; owner_id must match Auth identity |
| `uji-fungsi-docs` | `UJI_FUNGSI` | 10 MB, PDF/JPG/PNG | Functional-test facility scope | Same |

Path: `<entity_type>/<entity_id>/<filename>`. The storage policy checks that the bucket is known, the entity ID parses as UUID, the bucket matches the entity type (`storage_bucket_type_ok`), the caller passes `can_access_attachment`, and `owner_id = auth.uid()::text`. File metadata registration separately verifies the same bucket/entity/path tuple and the real Storage object. For distributions, the API emits `DISTRIBUTION/<distribution_id>/<random-id>-<safe-filename>`. Delete is Platform Admin only.

Repository-side limit is 5 MiB per [`PRD.md`](PRD.md); the bucket limit is a hard ceiling at 10 MiB. The application enforces the smaller number. This difference is intentional and recorded.

## 7. Negative / Security Behavior Tests

The following must exist and pass before any claim of tenant isolation.

**Count reconciliation (actual, Phase 3.3-B):**
- `supabase/tests/database_contracts.test.sql`: **26 assertions** (`plan(26)`).
- `supabase/tests/security_authorization.test.sql`: **30 assertions** (`plan(30)`).
- `supabase/tests/audit_security.test.sql`: **42 assertions** (`plan(42)`).
- `supabase/tests/rls_scope.test.sql`: **6 assertions** (`plan(6)`).
- `supabase/tests/security_invariants.test.sql`: **11 assertions** (`plan(11)`).
- `supabase/tests_legacy/legacy_security_regression.test.sql`: **50 assertions** (`plan(50)`) — isolated legacy fixture only; run via `scripts/test-legacy-security-fixture.sh`, not canonical clean-room.
- Canonical clean-room total: **115 pgTAP assertions** (written across the five canonical files).
- Separate legacy fixture: **50 pgTAP assertions**. Repository-wide total across canonical and legacy suites: **165 assertions**.
- The legacy fixture models selected remote behaviors; it does not validate every remote object or replace a disposable-clone probe. Remote RLS is **not** validated by the canonical clean-room suite.

| # | Test | Expected | State |
|---|---|---|---|
| 1 | FA reads own equipment | 1 row | Written (contracts + security) |
| 2 | FA reads other facility equipment | 0 rows | Written (contracts + security) |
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
| 17 | User grants self a different role / privilege field | Rejected | Written (super-admin flag escalation blocked; role escalation still planned explicit case) |
| 18 | Last super-admin demotes self | Rejected | Written |
| 19 | Audit update/delete | Rejected | Written |
| 20 | Verified test update | Rejected | Planned (trigger exists) |
| 21 | Verified training update | Rejected | Planned (trigger exists) |
| 22 | Storage upload with wrong bucket/entity pair | Rejected | Written (entity-type mismatch path) |
| 23 | Storage read outside entity scope | Rejected | Written (cross-facility object read denied) |
| 24 | Service-role key absent from client bundle | Build check | Planned |

Additional written security-behavior assertions (not in original 24-count list): normal platform admin cannot self-escalate to super-admin; super-admin can grant/revoke another super-admin when another remains; self-revoke forbidden; FA cannot update/insert other-facility equipment; platform admin retains cross-facility equipment update; storage insert wrong owner denied; invalid object path shape denied; attachment object_path/bucket retarget denied; unprivileged role cannot execute audit trigger function; audit trigger records privileged update; audit_log correlation columns exist (request_id/ip/user_agent) — **correlation population not implemented in DB trigger** (gap).

## 8. Known Gaps

1. Canonical policies are validated only by clean-room CI. Remote RLS is unverified; the clone probe matrix in the [security plan](REMOTE_SECURITY_REMEDIATION_PLAN.md) §6.2 is the only remote proof.
2. `is_super_admin` and guard exist in migration `20261207091500_super_admin.sql` (not applied remotely).
3. Attachment identity retargeting guard exists (`20261207091400_od13_storage_evidence_buckets.sql`, trigger `trg_file_attachment_identity_guard`); still not runtime-verified in CI for this pass.
4. Trigger functions in `public` keep `search_path = public` for some; definer trigger functions now revoked from PUBLIC/anon/authenticated (this pass). Qualification remains; search_path pinning still follow-up.
5. No rate limiting or abuse control exists at the database layer; it belongs to the server.
6. Storage bucket limits (10 MB) differ from the UX limit (5 MB); the application is authoritative for users.
7. OD-13 bucket/mapping migration exists (`20261207091400_od13_storage_evidence_buckets.sql`), not applied remotely.
8. Audit correlation population not implemented: `write_audit_log()` does not set `request_id/ip_address/user_agent` (columns exist). App-layer correlation required.


## Private Operational State: Idempotency

| Object | Schema | RLS / access | Permitted caller | Notes |
|---|---|---|---|---|
| `api_idempotency_records` | `private` | RLS enabled; all direct privileges revoked from `PUBLIC`, `anon`, and `authenticated`; DML granted only to `service_role` | Server-only service client through the four idempotency RPCs | Actor ID is supplied from verified `AppIdentity`; never accept it from a request body |
| `claim_api_idempotency_key` | `public` | EXECUTE revoked from `PUBLIC`, `anon`, and `authenticated`; granted to `service_role` | Server helper | Atomic claim, replay, conflict, in-progress and reconciliation decisions |
| `complete_api_idempotency_key` | `public` | EXECUTE revoked from `PUBLIC`, `anon`, and `authenticated`; granted to `service_role` | Server helper | Requires the current fencing token and stores a bounded 2xx response |
| `release_api_idempotency_key` | `public` | EXECUTE revoked from `PUBLIC`, `anon`, and `authenticated`; granted to `service_role` | Server helper | Retryable only when no side effect is known to have occurred; otherwise reconciliation required |
| `purge_expired_api_idempotency_keys` | `public` | EXECUTE revoked from `PUBLIC`, `anon`, and `authenticated`; granted to `service_role` | Server-side maintenance only | Bounded cleanup primitive; no scheduler/runtime is configured yet |

This is a server-only infrastructure boundary, not an application-role RLS policy. Passing CI tests does not authorize applying the migration to the hosted Supabase project.

\n\n## Phase 4C-02 commissioning write boundary\n\n| Resource | SELECT | Direct DML | Guarded mutation |\n|---|---|---|---|\n| `functional_tests` | Facility/assignment/jurisdiction RLS | Revoked for authenticated | `record_functional_test`, `attach_functional_test_evidence`, `verify_functional_test` |\n| `trainings` | Facility/assignment/jurisdiction RLS | Revoked for authenticated | `create_training`, `record_training`, `verify_training` |\n| `handovers` | Facility/assignment/jurisdiction RLS | Revoked for authenticated | `create_handover`, `complete_handover` |\n\nRPCs derive the actor from the authenticated database context. Platform Admin-only verification and handover operations are rechecked inside SECURITY DEFINER functions. Evidence uploads use caller-scoped Storage access and metadata registration; signed download URLs are short-lived and never persisted.\n