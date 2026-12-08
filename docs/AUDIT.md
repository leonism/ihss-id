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
| `record_id` | uuid | Affected record; for non-row events, the subject id | Trigger `NEW.id` / `OLD.id` |
| `before_data` | jsonb null | Prior row, null on insert | `to_jsonb(OLD)` |
| `after_data` | jsonb null | New row, null on delete | `to_jsonb(NEW)` |
| `request_id` | uuid null | Correlates with HTTP request or job | **Gap:** trigger does not populate it today |
| `ip_address` | inet null | Caller address for user events | Service, when available |
| `user_agent` | text null | Caller agent | Service, when available |
| `created_at` | timestamptz | Event time | `now()` |

### 2.1 Known gap: correlation fields

The current trigger inserts `user_id`, `actor_type`, `action`, `table_name`, `record_id`, `before_data`, `after_data`, and `created_at`. It does **not** populate `request_id`, `ip_address`, or `user_agent`.

Closing the gap (first audit hardening slice):

1. The service sets a transaction-local value: `select set_config('ihss.request_id', $1, true)` before the mutation.
2. `public.write_audit_log()` reads `current_setting('ihss.request_id', true)` and casts to uuid.
3. IP and user agent are written only by the service for non-row events; row triggers do not read HTTP headers.
4. `ihss.request_id` is **not** an authorization input. Authorization still comes only from the JWT (ADR 0005).

Until this lands, the audit viewer shows `request_id` as empty for trigger-captured rows. Do not claim end-to-end correlation.

## 3. Capture Mechanism

### 3.1 Database triggers (row events)

`AFTER INSERT OR UPDATE OR DELETE` on:

`facilities`, `roles`, `users`, `user_jurisdictions`, `engineer_facility_assignments`, `equipment_categories`, `equipment`, `distributions`, `distribution_items`, `functional_tests`, `trainings`, `handovers`, `fault_tickets`, `ticket_messages`, `downtime_records`, `maintenance_schedules`, `file_attachments`.

`action` is `STATUS_CHANGE` when a `status` column changed, otherwise `CREATE`, `UPDATE`, or `DELETE`.

**No duplicate events.** A service that updates a row does not also insert a manual audit row for that row. Manual rows are only for events with no row change.

### 3.2 Service events (no row change)

| Event | When | `table_name` | `record_id` |
|---|---|---|---|
| `LOGIN` | Successful login | `auth` | user id |
| `LOGOUT` | Explicit logout | `auth` | user id |
| `LOGIN_FAILURE` | Failed login | `auth` | attempted identifier hash or null |
| `PASSWORD_CHANGE` | Password changed | `auth` | user id |
| `MFA_ENROLLED` | MFA verified | `auth` | user id |
| `EXPORT_REQUESTED` / `EXPORT_COMPLETED` / `EXPORT_FAILED` | Export lifecycle | `export` | export id |
| `FILE_DOWNLOAD` | Sensitive document download (sampled/aggregated, see §7) | `storage` | file id |
| `ROLE_ASSIGNED` / `ROLE_REVOKED` | Admin role change | `users` | target user id |
| `SUPER_ADMIN_GRANTED` | Super-admin flag set | `users` | target user id |
| `SLA_BREACH_DETECTED` | Cron finds a breach | `fault_tickets` | ticket id |
| `SYSTEM_JOB_EXECUTION` | Job finished with a material side effect | `jobs` | job id |

`actor_type = SYSTEM` for jobs and cron. The job id is written to `after_data` as `{"job_id": "..."}`.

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
| Platform Admin | All rows | CSV |
| Kemenkes | National, read-only | No |
| Dinas Kesehatan | No direct access; sees module timelines inside jurisdiction | No |
| Facility Admin | No direct access; sees own-record timeline | No |
| Field Engineer | No direct access; sees own-record timeline | No |

The viewer is a Platform Admin/Kemenkes screen. It never returns a row the caller cannot see, and it does not reveal records outside national scope.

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
| Kemenkes reads audit | Rows visible, export denied |
| Failed transaction | No audit row persists |

Current pgTAP suite covers append-only rejection, trigger presence, and the absence of `app.*` identity. Correlation-field tests are added with §2.1.

## 9. Known Limitations

1. `request_id`, IP, and user agent are not populated by row triggers today.
2. `audit_action` has no dedicated values for `LOGIN_FAILURE`, `EXPORT`, or role changes; those use the closest existing value plus `table_name` until the enum is extended.
3. No partition or archive job exists.
4. The viewer is specified but not implemented.
5. Database-owner tampering cannot be prevented inside the database.
