# Phase 4E-01: In-App Notifications

**Status:** Implementation prepared on `codex/phase-4e-01-in-app-notifications`. Acceptance requires all six repository CI gates to pass on the exact final PR head and merge to `main`.

## 1. Scope

This slice implements synchronous, persisted in-app notifications for operational events. It does not implement email, scheduled reminders, WebSocket/Realtime delivery, or notification preferences.

Delivered:
- Database event fan-out for ticket creation, ticket response, ticket resolution, delivery receipt, handover completion and PM completion.
- Role/facility/jurisdiction-scoped recipients.
- A distinct `PM_COMPLETED` notification type.
- Internal event/recipient deduplication.
- Caller-owned list, mark-one-read and mark-all-read APIs.
- Bilingual notification center with resource deep links, unread count, filters, pagination, stale-data and permission states.
- Navigation unread count synchronized after read actions and route changes.

## 2. Event and recipient matrix

| Event | Recipients | Type | Status |
|---|---|---|---|
| `ticket.created` | Platform Admin; Facility Admin of the ticket facility | `TICKET_CREATED` | Implemented |
| `ticket.responded` | Facility Admin of the ticket facility; assigned active Field Engineer, if any | `TICKET_RESPONDED` | Implemented |
| `ticket.resolved` | Facility Admin of the ticket facility; Platform Admin | `TICKET_RESOLVED` | Implemented |
| `delivery.arrived` | Destination Facility Admin; Platform Admin | `DELIVERY_ARRIVED` | Implemented |
| `handover.completed` | Facility Admin; matching Dinas Kesehatan jurisdiction; Platform Admin | `HANDOVER_COMPLETE` | Implemented |
| `pm.completed` | Facility Admin; Platform Admin | `PM_COMPLETED` | Implemented |
| `sla.breached` | Platform Admin and escalation contacts | `SLA_BREACH` | Deferred: OD-06 scheduler/runtime |
| `pm.due_soon` | Facility Admin and assigned Field Engineer | `PM_DUE` | Deferred: OD-06 scheduler/runtime |

Recipient selection uses active user profiles and the domain row's facility/region. Dinas recipients are selected through active province/city jurisdiction records, not the initiating caller's RLS context.

## 3. Deduplication and transaction behavior

The internal dedupe key is:

`notify:{event_name}:{entity_id}:{user_id}`

The event name is part of the key so that creation, response and resolution on the same ticket remain distinct events. `ON CONFLICT (dedupe_key) DO NOTHING` makes trigger retries idempotent.

Fan-out runs synchronously in the same database transaction as the domain event. A notification insertion failure rolls back that domain transaction; the function does not claim asynchronous queueing or email delivery.

The key is internal and is never returned by the API.

## 4. API contract

| Method | Route | Behavior |
|---|---|---|
| GET | `/api/v1/notifications` | Own rows only; filters `is_read` and `type`; pagination; unread count |
| PATCH | `/api/v1/notifications/{id}` | Accepts only `{ "is_read": true }`; another user's id is indistinguishable from missing |
| POST | `/api/v1/notifications/read-all` | Marks all unread own rows; returns 204 |

GET uses stable `created_at DESC, id DESC` ordering, page size 25 by default and 100 maximum. It returns `meta.pagination` and `meta.unread_count`, and uses `Cache-Control: private, no-store`.

All mutations require CSRF validation. API reads/updates use the caller session and existing RLS. A repeated PATCH on an already-read row is a no-op.

## 5. Database security

- Authenticated users have SELECT and UPDATE grants only; direct INSERT and DELETE are denied.
- RLS restricts SELECT and UPDATE to `user_id = current_app_user_id()`.
- A database trigger permits only `is_read: false → true`.
- The same trigger rejects changes to recipient, type, title, body, reference and other notification fields.
- Internal fan-out and guard functions are SECURITY DEFINER with pinned empty search paths; execution is revoked from PUBLIC, anon and authenticated.
- Notification content and recipient cannot be altered by the recipient.

No separate audit row is written for notification reads or delivery fan-out, consistent with AUDIT.md §3.3.

## 6. UI behavior

The application navigation shows an unread count for users with `notification.read`. The notification center provides:
- Indonesian/English content.
- Read/unread and notification-type filters.
- Stable pagination.
- Mark-one-read and mark-all-read actions.
- Deep links to ticket, PM, distribution, handover, training and functional-test resources.
- Loading, empty, error, stale-data, refreshing and forbidden states.

The unread count refreshes on navigation and after read actions. WebSocket/Realtime push is not implemented.

## 7. Explicit deferrals

- **OD-06:** scheduled SLA breach and PM due reminders require an approved scheduler/runtime owner, retry, alerting and runbook.
- **OD-09:** email delivery requires provider, capacity, throttling, retry and deliverability decisions.
- **L4:** notification channel preferences remain deferred because no preferences table exists.
- WebSocket/Realtime delivery is not claimed.
- No bulk email, external messaging, or notification delivery service was configured.

## 8. Verification

The pgTAP suite covers:
- Direct insert/delete denial and internal function privileges.
- Trigger presence and seed-driven ticket event recipients.
- Own-row RLS, cross-user isolation and read-state one-way enforcement.
- Dedupe replay.
- Delivery receipt, handover completion and PM completion through their guarded RPCs, including recipient fan-out.

Vitest covers filter/type/reference helpers and the notification center's list, mark-read, mark-all-read, permission and stale-data behavior.

All six repository CI gates must pass on the exact PR head. No hosted Supabase, Auth/Storage production data, Cloudflare, DNS, secrets or deployment changes are part of this slice.
