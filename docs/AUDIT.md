# IHSS Audit Log Specification

> **Canonical source for:** audit events, record structure, capture mechanism, immutability, access, UI, retention, and testing.
> **Schema:** `audit_log` in [`ERD.md`](ERD.md). **Access rules:** [`PRD.md` H](PRD.md#h-role-based-access-control-rbac). **Migration:** `supabase/migrations/20261207090800_audit_log.sql`, `20261207091100_triggers.sql`, `20261207091300_security_hardening.sql`.

## 1. Purpose

The audit log answers four questions without relying on application logs:

1. Who changed this record?
2. What changed, before and after?
3. When did it change, in which request or job?
4. Was the actor a user or the system?

It is evidence, not a debugging log. Application logs remain the place for stack traces and timings.

## 2. Record Structure

| Column | Type | Meaning | Source |
|---|---|---|---|
| `id` | uuid | Audit row identity | `gen_random_uuid()` |
| `user_id` | uuid null | App user who acted; null for system | `private.current_app_user_id()` |
| `actor_type` | enum | `USER` or `SYSTEM` | Derived: null user → `SYSTEM` |
| `action` | enum | `CREATE`, `UPDATE`, `DELETE`, `STATUS_CHANGE`, `LOGIN`, `FILE_UPLOAD` | Trigger derives row actions; service supplies non-row actions |
| `table_name` | varchar | Affected table or logical source | `TG_TABLE_NAME` or service constant |
| `record_id` | uuid nullable by narrow exception | Affected record or subject id | Null is accepted only for a complete SYSTEM `LOGIN_FAILURE` auth event with UUID request ID, allow-listed reason, and 64-character HMAC fingerprint |
| `before_data` | jsonb null | Prior row, null on insert | `to_jsonb(OLD)` |
| `after_data` | jsonb null | New row, null on delete | `to_jsonb(NEW)` |
| `request_id` | uuid null | Correlates with HTTP request or job | **Gap:** trigger does not populate it today |
| `ip_address` | inet null | Caller address for user events | Service, when available |
| `user_agent` | text null | Caller agent | Service, when available |
| `created_at` | timestamptz | Event time | `now()` |

### 2.1 Known gap: correlation fields

The current row trigger inserts `user_id`, `actor_type`, `action`, `table_name`, `record_id`, `before_data`, `after_data`, and `created_at`. It does **not** populate `request_id`, `ip_address`, or `user_agent`. The authentication service writes request ID, trusted Cloudflare client IP when available, and user agent for service-level authentication events.

Remaining row-trigger correlation work:

1. Set a transaction-local request ID before audited business mutations with `select set_config('ihss.request_id', $1, true)`.
2. Update `public.write_audit_log()` to read `current_setting('ihss.request_id', true)` and cast to uuid.
3. IP and user agent remain service-level metadata; row triggers must not read HTTP headers.
4. `ihss.request_id` is **not** an authorization input. Authorization still comes only from the JWT (ADR 0005).

Until this lands, the audit viewer shows `request_id` as empty for trigger-captured rows. Do not claim end-to-end correlation.

## 3. Capture Mechanism

### 3.1 Database triggers (row events)

`AFTER INSERT OR UPDATE OR DELETE` on:

`facilities`, `roles`, `users`, `user_jurisdictions`, `engineer_facility_assignments`, `equipment_categories`, `equipment`, `distributions`, `distribution_items`, `functional_tests`, `trainings`, `handovers`, `fault_tickets`, `ticket_messages`, `downtime_records`, `maintenance_schedules`, `file_attachments`.

`action` is `STATUS_CHANGE` when a `status` column changed, otherwise `CREATE`, `UPDATE`, or `DELETE`.

**No duplicate events.** A service that updates a row does not also insert a manual audit row for that row. Manual rows are only for events with no row change.

### 3.2 Service events (no row change)

`audit_log.action` is the enum `CREATE`, `UPDATE`, `DELETE`, `STATUS_CHANGE`, `LOGIN`, `FILE_UPLOAD`. There is no separate event-name column: a logical event that shares an enum value is distinguished by `table_name` plus `after_data.event`.

| Logical event | Stored `action` | `table_name` | `record_id` | `after_data.event` |
|---|---|---|---|---|
| `LOGIN` | `LOGIN` | `auth` | user id | `LOGIN` |
| `LOGOUT` | `LOGIN` | `auth` | user id | `LOGOUT` |
| `LOGIN_FAILURE` | `LOGIN` | `auth` | `NULL` under the constrained exception | `LOGIN_FAILURE` plus reason and HMAC identifier fingerprint |
| `PASSWORD_CHANGE` | `UPDATE` | `auth` | user id | `PASSWORD_CHANGE` |
| `MFA_ENROLLED` | `UPDATE` | `auth` | user id | `MFA_ENROLLED` |
| `EXPORT_REQUESTED` | `CREATE` | `export` | export id | `EXPORT_REQUESTED` |
| `EXPORT_COMPLETED` / `EXPORT_FAILED` | `UPDATE` | `export` | export id | the event name |
| `FILE_DOWNLOAD` | `FILE_UPLOAD` | `storage` | file id | `FILE_DOWNLOAD` |
| `ROLE_ASSIGNED` / `ROLE_REVOKED` / `SUPER_ADMIN_GRANTED` | `UPDATE` | `users` | target user id | the label |
| `SLA_BREACH_DETECTED` | `UPDATE` | `fault_tickets` | ticket id | `SLA_BREACH_DETECTED` |
| `SYSTEM_JOB_EXECUTION` | `CREATE` or `UPDATE` (per side effect) | `jobs` | job id | `SYSTEM_JOB_EXECUTION` |

Rows whose logical name is `CREATE`, `UPDATE`, `DELETE`, or `STATUS_CHANGE` carry no `after_data.event`.

#### Current application integration status

The auth service writes `LOGIN`, `LOGOUT`, `PASSWORD_CHANGE`, and `MFA_ENROLLED` for known users, and `LOGIN_FAILURE` for unknown, inactive, invalid-credential, or unresolved identities. Known-user events use the real application `users.id` as `user_id` and `record_id`. Anonymous failures use `user_id = NULL`, `actor_type = SYSTEM`, `record_id = NULL`, a UUID request ID, an allow-listed reason, and an HMAC-SHA256 identifier fingerprint. Passwords, tokens, OTPs, and raw identifiers are excluded. Auth service events include request ID and trusted Cloudflare client IP when available, plus user agent.

The forward migration `20261208010000_auth_login_failure_audit.sql` allows a null `record_id` only for a fully validated SYSTEM `LOGIN_FAILURE` event in the `auth` logical table. Its CHECK expression explicitly converts nullable JSON predicates to `false`, requires a UUID request ID, allow-listed reason, exactly three JSON properties, and HMAC fingerprint. Application failures to persist this security event are not silently swallowed.

Role and super-admin changes are captured by the existing `users` row trigger. The current trigger stores the changed row, but does not stamp `after_data.event` with the logical alias `ROLE_ASSIGNED`, `ROLE_REVOKED`, or `SUPER_ADMIN_GRANTED`; do not claim those labels are currently persisted.

`actor_type = SYSTEM` for jobs and cron. The job id is written to `after_data` as `{"job_id": "..."}`. When the enum is extended, the stored action moves to the dedicated value and `after_data.event` stays for compatibility.

**Label versus row.** The PRD and `API.md` use logical names such as `ROLE_ASSIGNED`, `SUPER_ADMIN_GRANTED`, `FILE_UPLOAD`, `TICKET_CREATED`, `HANDOVER_COMPLETED`, and `PM_COMPLETED`. Each is a label for a row that a trigger already writes; it is not an extra insert and not a value of `audit_log.action`. `audit_log.action` only holds the enum values above (`CREATE`, `UPDATE`, `DELETE`, `STATUS_CHANGE`, and the service events listed in this table). A service event row is written only when the event changes no audited row. This keeps the no-duplicate rule in §3.1 true.

### 3.3 Events that are not audited

- Page views and list reads (except sensitive downloads).
- Notification reads.
- Cache refreshes.
- Failed validation that changes no row.
- Health checks.

This keeps the log small enough to stay useful.

## 4. Immutability

| Control | Implementation |
|---|---|
| No UPDATE | `REVOKE UPDATE ON audit_log FROM authenticated`; trigger `trg_audit_append_only` raises `42501` |
| No DELETE | `REVOKE DELETE ON audit_log FROM authenticated`; same trigger |
| No TRUNCATE | Not granted to app roles |
| Insert-only | `authenticated` has no direct INSERT grant; rows come from `SECURITY DEFINER` trigger functions |
| Failed transaction | Audit row rolls back with the mutation; no orphan audit |
| Owner risk | A database owner can still alter data; this is an operational control, not a technical guarantee |

`equipment_status_history` has the same append-only trigger.

## 5. Access Rules

| Role | Read | Export |
|---|---|---|
| Super-admin (`PLATFORM_ADMIN` subset) | All rows across tenants | CSV export |
| Ordinary Platform Admin | No direct audit-log access | No |
| Kemenkes | Own auth events and shared reference-data events only; read-only | No |
| Dinas Kesehatan | No direct access; sees module timelines inside jurisdiction | No |
| Facility Admin | No direct access; sees own-record timeline | No |
| Field Engineer | No direct access; sees own-record timeline | No |

The forward migration `20261208011000_audit_read_scope_hardening.sql` now matches ADR 0009: super-admin has full cross-tenant access; Kemenkes can read only its own auth events and shared reference-data events; ordinary Platform Admin and other roles have no direct `audit_log` read. Kemenkes access is read-only and does not imply a national-wide operational audit feed. The viewer is not implemented.

## 6. UI

| Element | Behaviour |
|---|---|
| List | Newest first; columns: time, actor, role, action, table, record, request id |
| Filters | Date range, actor, role, facility, table, record id, action, request id |
| Detail | Before/after diff with changed fields highlighted; unchanged fields collapsed |
| Redaction | Password, token, key, and free-text note fields are redacted in the diff |
| Pagination | 25 default, 100 max; cursor above 10,000 rows |
| Export | CSV of the current filter, maximum 50,000 rows, asynchronous above 5,000 |
| Empty | "No audit events match these filters"; never a blank table |
| Forbidden | Non-authorised roles do not see the page at all |

## 7. Retention and Volume

- Minimum retention: 7 years.
- Partitioning is not implemented in v1; revisit when the table exceeds 50 million rows.
- `FILE_DOWNLOAD` is recorded as a daily aggregate per file and user for sensitive documents, not one row per click.
- Audit rows are included in backups and PITR.
- Deletion of expired rows requires a documented, approved job and its own audit record.

## 8. Testing

| Test | Expected |
|---|---|
| Insert equipment | One `CREATE` row with `after_data` |
| Status change | One `STATUS_CHANGE` row, `before_data.status` differs from `after_data.status` |
| Update non-status field | One `UPDATE` row |
| Delete reference row | One `DELETE` row with `before_data`, `after_data` null |
| Delete blocked by FK | No audit row (transaction rolled back) |
| Service updates a row | Exactly one row, not two |
| System job | `actor_type = SYSTEM`, `user_id` null |
| `UPDATE audit_log` | Rejected with `42501` |
| `DELETE audit_log` | Rejected with `42501` |
| Facility Admin reads audit | 0 rows / `403` |
| Kemenkes reads audit | Own auth and shared reference-data rows visible; other operational/auth rows hidden; export denied |
| Failed transaction | No audit row persists |

The pgTAP suite covers the narrow anonymous-failure exception (including null/missing JSON and missing fingerprint/request ID), super-admin full read, Kemenkes scoped read-only visibility, ordinary Platform Admin denial, Facility Admin denial, and direct insert denial. Route-level Supabase Auth integration remains a separate requirement.

## 9. Known Limitations

1. Row triggers do not populate `request_id`, IP, or user agent; request context still needs transaction-local propagation for row-level events.
2. Route-level integration tests for complete Supabase Auth, recovery email delivery, session revocation, MFA gating, and jurisdiction scopes remain outstanding.
3. `audit_action` has no dedicated value for logout, login failure, password change, MFA, export, download, or job events. §3.2 maps the logical event to the existing enum plus `after_data.event`.
4. No partition or archive job exists.
5. The audit viewer and export implementation are not built.
6. Database-owner tampering cannot be prevented inside the database.
