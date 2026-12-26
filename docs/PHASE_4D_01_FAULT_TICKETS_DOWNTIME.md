# Phase 4D-01: Fault Tickets and Downtime

**Status:** Implemented on \`codex/phase-4d-01-fault-tickets-downtime\`; acceptance requires all six exact-head CI gates and merge to \`main\`.

## 1. Scope

This slice turns the existing fault-ticket and downtime schema into an executable operational workflow:

- Facility Admin and Platform Admin can create scoped fault tickets.
- Facility Admin and Platform Admin can attach initial evidence and post immutable messages within ticket scope.
- Platform Admin can assign/progress a pending ticket and resolve an in-progress ticket with a registered BA Penyelesaian.
- Ticket status triggers open and close downtime records and update equipment lifecycle status.
- Downtime is read-only through the API and UI.
- Ticket evidence, message attachments and BA Penyelesaian use private Storage buckets and server-generated paths.
- Mutations use durable idempotency keys and guarded database RPCs.

This slice does not implement SLA scheduler execution, notifications, email, or PM completion. Those remain Phase 4D-02 / 4E and OD-06 / OD-09 dependencies.

## 2. Roles and permissions

| Operation | Permission | Allowed actor |
|---|---|---|
| List/detail tickets and messages | \`ticket.read\` | Facility Admin (own facility), Dinas, Kemenkes, Platform Admin |
| Create ticket | \`ticket.create\` | Facility Admin (own facility), Platform Admin |
| Attach initial evidence | \`ticket.create\` | Facility Admin (own facility), Platform Admin |
| Post ticket message | \`ticket.message\` | Facility Admin (own facility), Platform Admin |
| Progress/assign ticket | \`ticket.progress\` | Platform Admin only |
| Resolve ticket | \`ticket.resolve\` | Platform Admin only |
| Read downtime | \`downtime.read\` | Role-scoped read access |

Field Engineers do not receive \`ticket.read\` or \`ticket.message\` in v1. No client role can insert, update or delete \`fault_tickets\` or \`ticket_messages\` directly. The API calls guarded SECURITY DEFINER RPCs; the database independently validates actor, scope, status and registered evidence.

## 3. Ticket workflow

### 3.1 Creation

\`POST /api/v1/fault-tickets\` accepts equipment, facility, fault type, description and reporter contact details. The database derives \`reported_by\`, ticket number, initial status and SLA deadline.

- Fault type: HARDWARE, SOFTWARE, POWER_BATTERY or OTHER.
- Description: 10–2,000 characters.
- Equipment must belong to the submitted facility.
- Decommissioned equipment cannot receive a new ticket.
- Initial state is always PENDING.
- An OTHER ticket can be created before evidence is uploaded, but cannot be progressed until evidence is registered.

### 3.2 Evidence and messages

\`POST /api/v1/files\` accepts one multipart file and supports these TICKET document types:

- \`TICKET_EVIDENCE\`: private \`evidence\` bucket; attached to the pending ticket by a guarded RPC.
- \`TICKET_MESSAGE\`: private \`evidence\` bucket; referenced by the subsequent message RPC.
- \`TICKET_BA_PENYELESAIAN\`: private \`service-reports\` bucket; required by the resolution RPC.

Files are PDF/JPEG/PNG, 1 byte–5 MiB. The server validates filename, extension, MIME and signature; generates the object path and unique filename; uploads through the caller-scoped Storage client; and registers metadata through caller-JWT/RLS. No public bucket or client-supplied path is accepted. Uncertain Storage outcomes remain quarantined under the same idempotency key.

Messages are immutable. The sender is always derived from the authenticated application user. Message updates/deletes and direct inserts are unavailable to authenticated users.

### 3.3 Progress and resolution

Platform Admin progresses a PENDING ticket to ON_PROGRESS with a follow-up action (SERVICE, RETURN or DISKUSI), optional note and optional active assignee.

- OTHER tickets require registered initial evidence before progression.
- The trigger records \`responded_at\`, inserts a downtime record if one does not already exist for the equipment, and transitions ACTIVE equipment to DOWNTIME.
- Resolution is allowed only from ON_PROGRESS and requires a registered BA Penyelesaian file belonging to the same ticket.
- Reopening a resolved ticket is not supported.

## 4. Shared downtime integrity

The database enforces at most one ON_PROGRESS downtime record per equipment with the existing partial unique index. Ticket progressions are serialized on the equipment row, and the first transition to DOWNTIME records the opening ticket as the equipment-history reference.

The close trigger was corrected to count other PENDING/ON_PROGRESS tickets before resolving the shared downtime record:

1. Resolve one ticket while another remains open: downtime stays ON_PROGRESS and equipment stays DOWNTIME.
2. Resolve the final open ticket: the downtime record receives RESOLVED, resolve_date and resolved_hours.
3. Equipment returns to ACTIVE only after no active downtime remains.
4. Concurrent resolutions are serialized by locking the equipment row before checking remaining open tickets. The final reactivation writes `equipment_status_history.reference_type = TICKET` and references the final resolved ticket.

No API or UI endpoint can create, edit or resolve downtime directly. The database trigger is the sole writer.

## 5. SLA and notifications

The database continues to assign the default 24-hour \`sla_deadline\`. The list API supports an \`sla_breached\` filter for pending tickets whose deadline has passed.

No scheduler, queue consumer, escalation flag, notification fan-out or email is claimed:

- OD-06 remains open for job runtime ownership, scheduler, secrets, alerting and runbook.
- In-app notification fan-out is deferred to Phase 4E.
- Email volume/provider decision remains OD-09.

## 6. API and UI

Implemented API:

- \`GET/POST /api/v1/fault-tickets\`
- \`GET /api/v1/fault-tickets/{id}\`
- \`GET/POST /api/v1/fault-tickets/{id}/messages\`
- \`POST /api/v1/fault-tickets/{id}/follow-up\`
- \`POST /api/v1/fault-tickets/{id}/resolve\`
- \`GET /api/v1/downtime\`
- \`GET /api/v1/downtime/{id}\`
- \`POST /api/v1/files\`
- \`GET /api/v1/files?entity_type=TICKET&entity_id=...\`
- \`GET /api/v1/files/{id}/download\`

Bilingual UI:

- \`/tickets\`: scoped ticket directory and create form.
- \`/tickets/{id}\`: ticket detail, evidence, immutable message thread, Platform Admin progress and resolution actions.
- \`/downtime\`: read-only downtime directory.
- \`/downtime/{id}\`: downtime detail and linked ticket/equipment.

Page guards improve navigation; API permissions and database RLS/RPC checks remain authoritative.

## 7. Verification

The acceptance suite must cover:

- Direct authenticated DML denial on fault_tickets and ticket_messages.
- Facility scope on ticket creation, evidence, messages and file access.
- Platform Admin-only progress and resolution.
- OTHER evidence gate.
- Registered evidence and BA Penyelesaian ownership/bucket/MIME/size checks.
- Idempotent replay and uncertain-upload reconciliation.
- Multiple tickets for one equipment produce one active downtime.
- Resolving the first ticket does not close shared downtime while another remains open.
- Resolving the final ticket closes downtime and restores equipment to ACTIVE.
- Read-only downtime API and UI.
- All six existing CI gates on the exact final PR head.

## 8. Operational boundary

- No hosted Supabase migration or data mutation.
- No Auth invitation, production Storage change, Cloudflare deployment, DNS or secret change.
- No scheduled SLA job or notification/email fan-out.
- No automatic file deletion; retention/legal hold remains OD-08.
