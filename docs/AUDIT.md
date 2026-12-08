# IHSS Audit Log Specification

> **Canonical source for:** audit events, record structure, capture mechanism, immutability, access, UI, retention, and testing.
> **Schema:** `audit_log` in [`ERD.md`](ERD.md). **Access rules:** [`PRD.md`](PRD.md#n13-audit-log-viewer) and [`RLS_MATRIX.md`](RLS_MATRIX.md). **Migrations:** baseline audit schema plus forward authentication-audit and RLS hardening migrations `20261208010000` through `20261208015000`.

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
| `record_id` | uuid nullable only by constraint | Affected record; null is permitted only for the fully validated anonymous `LOGIN_FAILURE` event | Trigger `NEW.id` / `OLD.id`; ordinary service events require a real subject row |
| `before_data` | jsonb null | Prior row, null on insert | `to_jsonb(OLD)` |
| `after_data` | jsonb null | New row, null on delete | `to_jsonb(NEW)` |
| `request_id` | uuid null | Correlates with HTTP request or job | **Gap:** trigger does not populate it today |
| `ip_address` | inet null | Caller address for user events | Service, when available |
| `user_agent` | text null | Caller agent | Service, when available |
| `created_at` | timestamptz | Event time | `now()` |

### 2.1 Known gap: correlation fields

The current row trigger inserts `user_id`, `actor_type`, `action`, `table_name`, `record_id`, `before_data`, `after_data`, and `created_at`. It does **not** populate `request_id`, `ip_address`, or `user_agent`; this remains a row-trigger correlation gap.

The authentication service does populate `request_id`, trusted Cloudflare client IP when present, and user agent on service-level authentication events. It does not trust arbitrary forwarding headers.

For row-triggered business mutations, request correlation remains future work:
1. Set a transaction-local value with `set_config('ihss.request_id', $1, true)` before audited mutations.
2. Update `public.write_audit_log()` to read and validate the transaction-local UUID.
3. Never read HTTP headers from database triggers.
4. `ihss.request_id` is **not** an authorization input. Authorization still comes only from the JWT (ADR 0005).

Do not describe row-trigger events as end-to-end correlated until that separate work is implemented.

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
| `LOGIN_FAILURE` | `LOGIN` | `auth` | Narrow exception only: `actor_type='SYSTEM'`, `user_id NULL`, `record_id NULL`, `after_data.event='LOGIN_FAILURE'`; identifier stored only as HMAC-SHA256 fingerprint | `LOGIN_FAILURE` |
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

The auth service writes `LOGIN`, `LOGOUT`, `PASSWORD_CHANGE`, and `MFA_ENROLLED` events for known, resolved application users using the subject user's real `users.id` as `user_id` and `record_id`. It also writes anonymous `LOGIN_FAILURE` records for unknown, inactive, invalid-credential, and unresolved-identity attempts.

Service-level authentication events include the validated request ID, trusted Cloudflare client IP when available, and user agent. Passwords, access/refresh tokens, OTPs, recovery credentials, and raw identifiers are excluded.

Anonymous `LOGIN_FAILURE` is supported only by the narrow boolean-safe exception in migration `20261208015000`: `record_id IS NULL`, `user_id IS NULL`, `actor_type='SYSTEM'`, `table_name='auth'`, `action='LOGIN'`, `before_data IS NULL`, `request_id IS NOT NULL`, and `after_data` is a JSON object containing exactly `event`, `reason`, and `identifier_fingerprint`. The event must equal `LOGIN_FAILURE`; reason must be in `unknown_identifier`, `inactive_account`, `invalid_credentials`, or `identity_unresolved`; fingerprint must be 64 lowercase hexadecimal characters. Raw identifiers are never stored. Fingerprints use HMAC-SHA256 with the request-scoped `IHSS_RATE_LIMIT_HMAC_SECRET`. Mandatory audit persistence failure returns generic `503 DEPENDENCY_UNAVAILABLE` without an enumeration leak.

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

| Identity | Direct database RLS visibility | Application audit viewer | Export |
|---|---|---|---|
| Super-admin | Full cross-tenant audit | Permitted | Super-admin only |
| Ordinary PLATFORM_ADMIN | Own `auth` events and approved shared-reference rows only | Denied by application permission map | No |
| KEMENKES | Own `auth` events and approved shared-reference rows only | Denied by application permission map | No |
| DINAS_KESEHATAN | No direct access | Denied | No |
| FACILITY_ADMIN | No direct access | Denied | No |
| FIELD_ENGINEER | No direct access | Denied | No |
| Inactive / anonymous | No direct access | Denied | No |

Approved shared-reference tables are `regions`, `equipment_categories`, and `roles`; tenant-specific `facilities` events are not shared-reference events.

The database policy implements ADR 0009 through the forward migrations. The application permission map reserves `audit.read` and `audit.export` for super-admin. Scoped PLATFORM_ADMIN and KEMENKES row visibility is a database-level restriction, not a grant of the full audit viewer or export capability. The audit viewer and export workflow remain unimplemented.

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
| Kemenkes reads audit | Own auth + approved shared reference rows only; no export; no other users' auth/tenant rows |
| Failed transaction | No audit row persists |

The authentication audit/RLS pgTAP suite defines 42 assertions covering the constrained anonymous payload, role visibility, and append-only permissions. The authoritative result is the exact-head clean-room CI run. Row-trigger correlation remains a separate gap described in §2.1.

## 9. Remote legacy audit surface (Phase 3.3-B, read-only)

The hosted project does **not** use this canonical `audit_log` design. It carries two legacy stores and two trigger families:

| Surface | Rows | Trigger | Notes |
|---|---|---|---|
| `public.audit_logs` | 3696 | `audit_trigger` → `public.handle_audit_log()` | permissive `SELECT USING (true)` policy for `authenticated` (F-04) |
| `audit.logs` | 1427 | `audit_capture` → `audit.capture_change()` | partitioned into 24 children; parent RLS on, children RLS off (F-06) |

Both families fire on the same nine tables, and the counts disagree, so neither is proven equivalent. `public.set_audit_context(text,text)` lets any caller set `app.client_ip` and `app.user_agent`, which the legacy capture trigger records as metadata; the actor still comes from `auth.uid()`, so actor spoofing is not possible, but IP/UA evidence is forgeable (F-07).

No role holds `SELECT` on `audit.logs` or its children today, and `service_role` has no `USAGE` on schema `audit`. The exposure is defense-in-depth, not a live read path.

Disposition is in the [Phase 3.3-B design](PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md) §3 and the [object reconciliation](REMOTE_OBJECT_RECONCILIATION.md) §7–8. Do not drop either family before a row-level comparison on a clone. The canonical `audit_log` remains the target design.

## 10. Known Limitations

1. Row triggers do not populate `request_id`, IP, or user agent; the authentication service does populate those fields for service-level authentication events.
2. Anonymous `LOGIN_FAILURE` is allowed only for the complete, boolean-safe SYSTEM/auth exception enforced by migration `20261208015000`; all other null `record_id` rows are rejected.
3. Direct database RLS visibility for ordinary PLATFORM_ADMIN and KEMENKES is intentionally narrower than the super-admin application viewer permission.
4. `audit_action` has no dedicated value for logout, login failure, password change, MFA, export, download, or job events. §3.2 documents the stored action and `after_data.event` mapping until the enum is extended.
5. No partition or archive job exists.
6. The viewer and export workflow are specified but not implemented.
7. Database-owner tampering cannot be prevented inside the database.

