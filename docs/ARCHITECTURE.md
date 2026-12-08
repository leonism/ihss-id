# IHSS System Architecture

> **Canonical source for:** system components, boundaries, trust model, identity propagation, data access, integration, and deployment topology.
> **Status:** Approved baseline for implementation. Behaviour is owned by [`PRD.md`](PRD.md); schema by [`ERD.md`](ERD.md); execution conventions by [`Implementation.md`](Implementation.md).

## Table of Contents

- [1. System Overview](#1-system-overview)
- [2. Architecture Diagrams](#2-architecture-diagrams)
  - [Diagram Index](#diagram-index)
- [3. Application Layers](#3-application-layers)
- [4. Request Lifecycle](#4-request-lifecycle)
- [5. Identity and Authorization](#5-identity-and-authorization)
- [6. Data Access and ORM Boundary](#6-data-access-and-orm-boundary)
- [7. File and Document Lifecycle](#7-file-and-document-lifecycle)
- [8. Notifications and Background Jobs](#8-notifications-and-background-jobs)
- [9. Offline-First Architecture](#9-offline-first-architecture)
- [10. Runtime and Deployment Compatibility](#10-runtime-and-deployment-compatibility)
- [11. Audit and Observability](#11-audit-and-observability)
- [12. Security Boundaries and Failure Modes](#12-security-boundaries-and-failure-modes)

# 1. System Overview

IHSS is a multi-tenant operational system for the Indonesian primary-health equipment programme. It tracks a medical device from central-warehouse dispatch through installation, functional testing, training, formal handover, active use, downtime, preventive maintenance, and decommissioning. It also records facility-level service-utilization aggregates for programme reporting.

| Dimension | Definition |
|---|---|
| Users | Facility Admin, Field Engineer, Platform Admin, Dinas Kesehatan, Kemenkes |
| Tenant unit | Facility. Every operational record resolves to one facility. |
| Regional scope | Dinas Kesehatan jurisdiction: one province or one kab/kota. |
| National scope | Platform Admin and Kemenkes. |
| Identity provider | Supabase Auth. No parallel password store. |
| Authoritative data store | Supabase PostgreSQL. |
| Primary runtime | Nuxt 4 on Cloudflare Workers (Nitro `cloudflare_module` preset). |
| Async runtime | **Target only.** Cloudflare Queues + Cron Triggers are not implemented. |
| File store | Supabase Storage, private buckets, signed URLs on demand (schema and policies only; no upload route). |

## 1.0 Implementation status (2026-12-09)

This document describes the target architecture. The repository currently implements only the foundation below. Treat every other component in this document as a target, not as deployed behaviour.

| Area | Implemented | Notes |
|---|---|---|
| Auth and session | Yes | Supabase Auth, HttpOnly cookies, MFA gate, first-login gate |
| Server authorization | Yes | Permission and scope helpers; enforced on auth routes |
| Database schema, RLS, triggers | Yes (CI-gated) | 23 migrations, 21 tables, 104 pgTAP assertions |
| Audit capture | Yes | Auth events persisted with request id, IP, user agent; row triggers do not populate correlation fields |
| Authentication rate limiting | Yes (mock-tested) | App Worker → service binding → limiter Worker → Durable Object |
| Business modules | **No** | No equipment, distribution, testing, training, handover, ticket, PM, file, or report route |
| Drizzle ORM | **No** | Target decision in ADR 0008; not installed or used |
| Cloudflare Queues / Cron | **No** | No queue, consumer, or scheduled handler exists |
| Supabase Realtime | **No** | No subscription code exists |
| Sentry | **No** | No SDK or configuration exists |
| Pinia / TanStack Query / Zod / i18n / PWA | **No** | Target client stack; the current client is minimal Vue |

Diagrams below show the intended system. A component appearing in a diagram is not evidence that it exists.

## 1.1 Business capabilities

1. Authentication, profile, and access administration.
2. Guidance hub (documents, videos, templates).
3. Role-scoped dashboards and reports.
4. Distribution and delivery receipt.
5. Installation and functional testing with attempt history.
6. Operational training with attempt history.
7. Formal handover and equipment activation.
8. Fault ticketing, SLA tracking, and resolution.
9. Downtime monitoring.
10. Preventive maintenance cycles.
11. Notifications.
12. Audit log.
13. Reference and administrative data.

## 1.2 System boundaries

**Inside IHSS:** user interface, server API routes, application services, validation, notification fan-out, audit capture, schema migrations, seed data, and reporting queries.

**Outside IHSS:** Supabase platform (Auth, Postgres, Storage, Realtime), Cloudflare edge (Workers, Queues, Cron), email delivery, and future ASPAK/FHIR integrations. Each external system is a trust boundary crossing.

**Explicitly out of scope:** clinical records, patient identifiers, billing, procurement, and asset accounting. IHSS stores device and facility operations only.

## 1.3 Trust boundaries

| Boundary | Trusted side | Untrusted side | Control |
|---|---|---|---|
| Browser → Worker | Worker, Supabase | Browser input | Server validation, authentication, rate limits |
| Worker → Supabase Data API | Supabase | Worker | User JWT; RLS evaluates every row |
| Worker → Supabase Admin API | Trusted server | — | Secret key held in Worker secret; restricted operations only |
| Worker → PostgreSQL direct | Trusted server | — | Service role or explicit transaction identity; never browser |
| Worker → Storage | Supabase | Worker/browser | Bucket policy + signed URL |
| Queue/Cron → Worker | Cloudflare | — | System actor, idempotency keys |
| IHSS → external report feed | IHSS | External | Explicit export, no inbound trust |

## 1.4 Multi-tenant model

- A **facility** is the tenant boundary for operational data.
- `users.facility_id` gives a Facility Admin their tenant.
- `engineer_facility_assignments` gives a Field Engineer a set of tenants.
- `user_jurisdictions` gives a Dinas user one province or kab/kota scope.
- `PLATFORM_ADMIN` and `KEMENKES` read nationally; only Platform Admin writes operationally.
- Every tenant-scoped table carries `facility_id` or resolves to it through a parent row.
- RLS, not the UI, enforces the boundary.

# 2. Architecture Diagrams

## Diagram Index

Eleven diagrams, each with one owner and one canonical source for the detail it shows. A change to the behaviour requires a change to the owning document first, then the diagram.

| # | Diagram | Shows | Canonical detail |
|---|---|---|---|
| 2.1 | System context | Actors, app, Supabase services, queues, observability | `PRD.md` H, this document §1.2 |
| 2.2 | Application component architecture | Browser and Worker layers, Supabase clients, jobs | This document §3, `Implementation.md` §2 |
| 2.3 | Frontend-to-backend request flow | One command end to end | This document §4, `API.md` §9 |
| 2.4 | Authentication and authorization flow | Login, MFA gate, session cookie, per-request check | This document §5, `API.md` §3 |
| 2.5 | RLS identity propagation | JWT to policy predicate; system job path | `RLS_MATRIX.md` §1, ADR 0005 |
| 2.6 | Entity relationship overview | 21-table cardinality | `ERD.md`, migrations |
| 2.7 | File upload and download lifecycle | Intent, upload, register, signed download | `API.md` §11, `RLS_MATRIX.md` §6 |
| 2.8 | Notification and background job architecture | Outbox, queue, idempotent fan-out | This document §8, `API.md` §12 |
| 2.9 | Offline submission and sync | Queue states and conflict resolution | This document §9, `PRD.md` F.2 |
| 2.10 | Audit event lifecycle | Trigger and service capture, rollback | `AUDIT.md` §2–3 |
| 2.11 | Production deployment topology | Edge, Worker, Supabase, queue, backups | This document §10 |

## 2.1 System context

```mermaid
flowchart LR
    FA[Facility Admin] --> APP
    FE[Field Engineer] --> APP
    PA[Platform Admin] --> APP
    DK[Dinas Kesehatan] --> APP
    KM[Kemenkes] --> APP

    APP[IHSS Nuxt app<br/>Cloudflare Workers] --> SA[Supabase Auth]
    APP --> DB[(Supabase PostgreSQL<br/>RLS enforced)]
    APP --> ST[Supabase Storage<br/>private buckets]
    APP --> RT[Supabase Realtime<br/>OD-05 open]
    APP --> Q[Cloudflare Queues]
    CRON[Cloudflare Cron] --> Q
    Q --> W[Worker job handlers]
    W --> DB
    W --> MAIL[Email provider]
    APP --> OBS[Sentry / Cloudflare observability]
    W --> OBS
```

## 2.2 Application component architecture

```mermaid
flowchart TB
    subgraph Browser
        PAGES[Pages and layouts]
        COMP[IHSS components]
        COMPOS[Composables]
        STORE[Pinia stores]
        QDB[(IndexedDB queue)]
    end

    subgraph Worker
        MW[Server middleware<br/>request id, auth, error envelope]
        API[Server API routes]
        SVC[Application services]
        VAL[Zod schemas]
        REPO[Repositories]
        SB[Supabase client<br/>user JWT]
        ADMIN[Supabase admin client<br/>secret key]
        JOBS[Queue and cron handlers]
    end

    PAGES --> COMP --> COMPOS
    COMPOS --> API
    COMPOS --> STORE
    COMPOS --> QDB
    API --> MW --> SVC
    SVC --> VAL
    SVC --> REPO
    REPO --> SB
    SVC --> ADMIN
    JOBS --> SVC
    SB --> PG[(PostgreSQL + RLS)]
    ADMIN --> PG
```

## 2.3 Frontend-to-backend request flow

```mermaid
sequenceDiagram
    participant U as User
    participant N as Nuxt page
    participant A as /api route
    participant S as Service
    participant DB as Supabase/Postgres
    U->>N: Submit form
    N->>N: Client validation (Zod)
    N->>A: HTTPS + session cookie + CSRF + Idempotency-Key
    A->>A: Verify session, resolve profile, assign request_id
    A->>S: Validated command
    S->>S: Authorize role + resource scope
    S->>DB: Execute as authenticated user
    DB-->>S: Rows or constraint error
    S->>DB: Audit/notification rows in same transaction where required
    S-->>A: Result
    A-->>N: Canonical envelope
    N-->>U: Success, field errors, or conflict
```

## 2.4 Authentication and authorization flow

```mermaid
flowchart TD
    L[Login: username or email + password] --> R[Server lookup:<br/>users.username -> provisioned email]
    R --> SU[Supabase Auth signInWithPassword]
    SU -->|failure| E[Generic invalid-credentials error<br/>rate limit + audit LOGIN_FAILURE]
    SU -->|success| J[Tokens held server-side]
    J --> P[Server loads users profile by auth.uid]
    P -->|missing or inactive| D[Deny and sign out]
    P -->|active| C[HttpOnly session cookies + client state]
    C --> RQ[Every request: verify session, load role/scope]
    RQ --> AUTHZ{Authorized for action and resource?}
    AUTHZ -->|no| F[403 FORBIDDEN, no data]
    AUTHZ -->|yes| DB[(Query under RLS)]
```

## 2.5 Supabase RLS identity propagation

```mermaid
flowchart LR
    T[User access token] --> H[PostgREST / Data API]
    H --> G[SET ROLE authenticated]
    G --> U[auth.uid from JWT sub]
    U --> F1[private.current_app_user_id]
    F1 --> F2[role, facility, jurisdiction]
    F2 --> POL[Policy predicate]
    POL --> ROW[Visible/ writable rows]
    S[Service-role job] --> B[bypasses RLS, actor_type=SYSTEM]
    B --> AUD[audit_log]
```

RLS derives identity only from the verified JWT. No policy reads `app.*` session variables. The helper functions live in the non-exposed `private` schema, pin `search_path = ''`, and are executable only by `authenticated` (see [ADR 0005](adr/0005-rls-identity-propagation.md)). Supabase guidance requires RLS plus explicit grants, one policy per operation, and a pgTAP suite per protected table.

## 2.6 Database entity relationship overview

```mermaid
erDiagram
    REGIONS ||--o{ FACILITIES : contains
    FACILITIES ||--o{ USERS : employs
    ROLES ||--o{ USERS : grants
    USERS ||--o{ USER_JURISDICTIONS : scopes
    USERS ||--o{ ENGINEER_FACILITY_ASSIGNMENTS : assigned
    FACILITIES ||--o{ ENGINEER_FACILITY_ASSIGNMENTS : receives

    EQUIPMENT_CATEGORIES ||--o{ EQUIPMENT : classifies
    FACILITIES ||--o{ EQUIPMENT : hosts
    DISTRIBUTIONS ||--o{ DISTRIBUTION_ITEMS : contains
    EQUIPMENT ||--o{ DISTRIBUTION_ITEMS : shipped
    EQUIPMENT ||--o{ FUNCTIONAL_TESTS : tested
    EQUIPMENT ||--o{ TRAININGS : trained
    EQUIPMENT ||--o| HANDOVERS : handed_over
    EQUIPMENT ||--o{ FAULT_TICKETS : faults
    FAULT_TICKETS ||--o{ TICKET_MESSAGES : thread
    FAULT_TICKETS ||--o| DOWNTIME_RECORDS : causes
    EQUIPMENT ||--o{ MAINTENANCE_SCHEDULES : scheduled
    EQUIPMENT ||--o{ EQUIPMENT_STATUS_HISTORY : history
    EQUIPMENT ||--o{ FILE_ATTACHMENTS : documents
    USERS ||--o{ NOTIFICATIONS : receives
    USERS ||--o{ AUDIT_LOG : acts
```

## 2.7 File upload and download lifecycle

```mermaid
sequenceDiagram
    participant U as User
    participant A as API
    participant S as Supabase Storage
    participant DB as file_attachments
    U->>A: Request upload (entity, name, type, size)
    A->>A: Authorize entity scope + validate MIME/size
    A-->>U: Signed upload URL or upload token
    U->>S: PUT object to bucket/entity/id/name
    S-->>U: 200
    U->>A: Register metadata (path, checksum)
    A->>DB: Insert row as authenticated user
    A->>A: Audit FILE_UPLOAD
    U->>A: Request download
    A->>DB: Row + entity scope check
    A->>S: createSignedUrl (TTL 3600s)
    A-->>U: Short-lived URL
```

Signed URLs are never persisted. The database stores `bucket` + `object_path` + metadata only.

## 2.8 Notification and background job architecture

```mermaid
flowchart LR
    EV[Domain event committed] --> OUT[(outbox / notifications)]
    OUT --> Q[Cloudflare Queue]
    CRON[Cron: SLA 15 min<br/>PM daily] --> Q
    Q --> C[Consumer worker]
    C --> I{Idempotency key already processed?}
    I -->|yes| SKIP[Skip]
    I -->|no| FAN[Fan-out by role/scope]
    FAN --> N[(notifications)]
    FAN --> E[Email provider]
    FAN --> R[Supabase Realtime]
    C --> A[audit_log actor_type=SYSTEM]
```

## 2.9 Offline-first submission and synchronization

```mermaid
stateDiagram-v2
    [*] --> Online
    Online --> Queued: submit while offline
    Queued --> Syncing: connectivity restored
    Syncing --> Synced: server accepts (2xx)
    Syncing --> Conflict: 409 stale state
    Syncing --> Retryable: 5xx / timeout
    Retryable --> Syncing: backoff
    Syncing --> Failed: 4xx non-retryable
    Conflict --> Queued: user resolves and reapplies
    Synced --> [*]
    Failed --> Queued: user corrects
```

The queue is per user and per browser profile. Logout purges queued payloads and cached sensitive data. Replay always re-runs server authorization and validation.

## 2.10 Audit log event lifecycle

```mermaid
sequenceDiagram
    participant C as Client
    participant A as API service
    participant DB as PostgreSQL
    participant T as Audit trigger
    participant L as audit_log
    C->>A: Mutation
    A->>DB: BEGIN; authorize; write row
    DB->>T: AFTER INSERT/UPDATE/DELETE
    T->>L: INSERT actor, action, before, after
    DB-->>A: COMMIT
    Note over T,L: request_id stays null until the AUDIT.md 2.1 gap closes.<br/>A failed transaction rolls back its audit row too.
    A->>L: Explicit LOGIN/EXPORT/FILE events when no row trigger applies
```

## 2.11 Production deployment topology

```mermaid
flowchart TB
    DNS[Cloudflare DNS/WAF] --> WK[Worker: ihss]
    WK --> ASSET[Static assets]
    WK --> SUP[Supabase project<br/>approved region (OD-02 open)]
    WK --> Q1[Queue: ihss-jobs]
    CR1[Cron: SLA scan] --> Q1
    CR2[Cron: PM reminders] --> Q1
    Q1 --> WK2[Worker queue consumer]
    WK2 --> SUP
    SUP --> BK[Backups / PITR]
    WK -.-> SENTRY[Sentry]
    WK2 -.-> SENTRY
```

This diagram is the target topology. Queues, Cron, and Sentry are not implemented. The implemented edge topology is the application Worker plus the rate-limiter Worker and its Durable Object; see [`STAGING_ENVIRONMENT.md`](STAGING_ENVIRONMENT.md) §2.

# 3. Application Layers

| Layer | Location | Responsibility | Must not contain |
|---|---|---|---|
| Presentation | `app/pages`, `app/layouts` | Route composition, data loading, role-aware navigation | Business rules, direct DB access |
| UI components | `app/components/ui`, `app/components/ihss` | Rendering, accessibility, local interaction state | Authorization decisions |
| Composables | `app/composables` | Reusable client behaviour, API calls, offline queue | Server-trusted validation |
| Client state | `app/stores` | Session, preferences, ephemeral UI state | Authoritative operational data cache beyond documented offline scope |
| Server middleware | `server/middleware` | Request ID, auth extraction, error envelope, rate limits | Domain logic |
| API routes | `server/api` | HTTP parsing, status codes, call one service | SQL, multi-step business rules |
| Services | `server/services` | Authorization, business rules, transaction orchestration, audit | HTTP concerns |
| Validation | `shared/schemas` | Zod schemas shared by client and server | Side effects |
| Repositories | `server/repositories` | Typed queries with the Supabase client or Drizzle | Authorization policy decisions |
| Database | `supabase/migrations` | Schema, constraints, triggers, RLS, grants | Application presentation logic |
| Jobs | `server/jobs`, Nitro hooks | Idempotent scheduled/queued work | User-scoped actions without an actor |
| Integrations | `server/integrations` | Email, exports, future ASPH/FHIR adapters | Core domain rules |

**Rule:** a business rule that protects data, money, safety, or lifecycle state belongs in a service, a database constraint, or a trigger. Never only in a Vue component.

# 4. Request Lifecycle

1. User acts in the UI.
2. Client validates with the shared Zod schema.
3. Request reaches the Worker over HTTPS with the Supabase access token.
4. Server middleware verifies the session and attaches `request_id`; it never trusts a client-supplied user id or role.
5. Service loads the app profile and resolves role, facility, assignment, and jurisdiction.
6. Service checks permission for the action and resource scope.
7. Server re-validates the payload with the same schema plus server-only rules.
8. Business rules run: lifecycle gate, duplicate check, SLA rule, required evidence.
9. The data operation executes under the user's JWT so RLS applies.
10. Audit rows are written by triggers or by the service for non-row events.
11. Notification/outbox rows are written in the same transaction; delivery is asynchronous.
12. A canonical response envelope is returned.
13. UI updates only after a confirmed success response.

**Transactions:** steps 9–11 for one command run in one PostgreSQL transaction. If any step fails, the whole command rolls back, including audit and outbox rows. Sending email and creating signed URLs happen after commit and are retried idempotently. A failed request never reports success.

# 5. Identity and Authorization

## 5.1 Authentication

- Supabase Auth is the only identity and password provider (ADR 0004).
- A login identifier (`username` or email) is resolved server-side to the provisioned email. Facility-code login is deferred because `facility_code` is not unique per user (`API.md` §16). The client never queries the identity mapping directly.
- Access and refresh tokens live only in server-set `HttpOnly`, `Secure`, `SameSite` cookies. The browser never receives a token value and never persists a service key.
- Session refresh uses Supabase's refresh flow. Expired sessions return `401 SESSION_EXPIRED`, not a generic error.
- Login failures are rate-limited per identifier and IP, return a generic message, and write `LOGIN_FAILURE` audit events.
- MFA is required for super-admin accounts and recommended for all Platform Admin accounts (ADR 0009).

## 5.2 Authorization dimensions

A decision combines: role, permission, resource, facility, assignment, jurisdiction, record ownership, lifecycle state, and privileged flag. The canonical permission list is in [`PRD.md` H](PRD.md#h-role-based-access-control-rbac); enforcement is RLS plus service checks.

## 5.3 Enforcement points

| Point | Enforces | Failure result |
|---|---|---|
| Navigation | Hides unavailable modules | Item absent |
| Route middleware | Blocks unauthorized pages | Redirect or 403 page |
| Server service | Action permission and scope | 403 `FORBIDDEN` |
| RLS | Row visibility and mutation | 0 rows or 42501 |
| Storage policy | Object path scope | 403 |
| Jobs/exports | System scope and actor | Job fails, audit records it |

UI visibility is not a security boundary.

# 6. Data Access and ORM Boundary

**Decision:** Drizzle ORM is the typed schema and query layer for trusted server-side work. Supabase CLI SQL migrations remain the only schema owner. See [ADR 0008](adr/0008-orm-drizzle.md).

| Use case | Mechanism | Reason |
|---|---|---|
| Normal user reads/writes | Supabase JS client with the user's JWT | RLS applies automatically; no identity to propagate manually |
| Typed schema and query building | Drizzle schema + queries | Type safety, composable SQL |
| Reporting/aggregate reads | Drizzle over a direct Postgres connection | Read-only, service-scoped, no user identity needed |
| Background jobs | Drizzle + service role | Trusted system actor, explicit audit attribution |
| Schema changes | Supabase CLI timestamped SQL | One migration owner; policies/triggers stay reviewable SQL |

**Hard boundary:** Drizzle does not apply Supabase JWT claims. A direct Postgres connection must never be used to serve an ordinary user request unless the implementation starts a transaction, runs `SET LOCAL ROLE authenticated`, sets `request.jwt.claims` from a verified token, executes the query, and commits — and that path has integration tests proving RLS. Version 1 does not use that path. User-scoped requests use the Supabase client.

**Schema synchronization:** SQL is canonical. Drizzle schema files are generated from the migrated database with `drizzle-kit pull` and committed. CI fails when a regenerated schema differs from the committed one (drift gate). No `drizzle-kit push` against shared environments.

# 7. File and Document Lifecycle

| Bucket | Contents | Upload | Read |
|---|---|---|---|
| `evidence` | Fault evidence | Facility Admin (own ticket) | Ticket scope + Platform Admin |
| `pm-proofs` | PM completion proof | Facility Admin / Field Engineer (assigned) | Facility scope |
| `handover-docs` | STTB, BASTO, BA ASPAK | Platform Admin | Facility/region/national scope |
| `training-docs` | Training documents | Field Engineer / Platform Admin | Facility scope |
| `service-reports` | BA Penyelesaian Keluhan | Platform Admin | Ticket scope |
| `qr-codes` | Generated QR images | Platform Admin | Scope of equipment |
| `distribution-receipts` | Distribution receipt evidence | Platform Admin / Facility Admin (own distribution) | Distribution scope |
| `uji-fungsi-docs` | Functional-test evidence | Field Engineer (assigned) / Platform Admin | Equipment scope |

Rules: private buckets only; 10 MiB per file (1 MiB for `qr-codes`); PDF, JPEG, PNG; `qr-codes` also accepts SVG; object path `<entity_type>/<entity_id>/<uuid>-<name>`; metadata in `file_attachments`; signed URL TTL 3600 seconds; uploads validated server-side before a signed URL is issued; rejected files never reach Storage. Each bucket maps to exactly one entity type through `public.storage_bucket_type_ok`.

# 8. Notifications and Background Jobs

| Job | Trigger | Idempotency key | Actor |
|---|---|---|---|
| SLA scan | Cron every 15 min | `sla:{ticket_id}:{deadline}` | SYSTEM |
| PM due-soon | Cron daily 23:00 UTC (06:00 WIB) | `pm-due:{schedule_id}:{due_date}` | SYSTEM |
| Email fan-out | Queue event | `notify:{event_id}:{user_id}` | SYSTEM |
| Export generation | User request → queue | `export:{request_id}` | USER (initiator recorded) |

Jobs write `audit_log` with `actor_type = SYSTEM` and a stable `job_id`. A retry must not duplicate a notification, downtime row, or PM successor. Failures are retried with backoff, then recorded and alerted; they are never silently dropped.

# 9. Offline-First Architecture

Only two workflows are offline-capable in the baseline: **fault-ticket creation with evidence** and **PM completion with proof**. Everything else requires connectivity.

| Concern | Decision |
|---|---|
| Storage | IndexedDB via Dexie; one database per browser profile |
| Queue identity | `owner_user_id` on every queued item; items are invisible to another account |
| Payload | Validated form data + client timestamp + idempotency key |
| Attachments | Stored as Blob with size cap; uploaded after reconnect, then bound to the record |
| Replay | Server re-authenticates, re-authorizes, re-validates, and checks idempotency |
| Conflict | `409 CONFLICT` with current server state; default is reload, never overwrite |
| Expiry | Queue entries expire after 7 days or on session expiry, whichever is first |
| Logout | Purge queue, cached lists, and sensitive blobs |
| Cache protection | No service-role key, no long-lived signed URL, no other user's data on disk |
| Account switch | Separate queue namespace; previous user's data purged before switch completes |

# 10. Runtime and Deployment Compatibility

## 10.1 Verified platform facts

- Nitro's Cloudflare Workers preset is `cloudflare_module`. Cloudflare Workers is the recommended target; Cloudflare Pages is legacy-preferred only when Pages-specific features are required (Nitro Cloudflare provider documentation).
- Nitro exposes `cloudflare:scheduled`, `cloudflare:queue`, and related runtime hooks. Cron expressions can be declared through `scheduledTasks` and become Worker Cron Triggers at build time.
- Cloudflare makes environment variables available only inside a request lifecycle, not in module-global scope. Secrets must be read per event through runtime config.
- Workers do not provide a general long-lived TCP pool from global scope; direct Postgres access requires a Worker-compatible driver and pooling strategy (Cloudflare Hyperdrive or Supabase Supavisor). User-scoped traffic avoids this by using the Supabase Data API over HTTPS.

## 10.2 Selected deployment

| Item | Decision | Implemented |
|---|---|---|
| Preset | `cloudflare_module` | Yes |
| Node compatibility | The generated Worker config contains `compatibility_flags: ["no_nodejs_compat_v2"]`; Node compatibility is not enabled | Yes (as generated) |
| Static assets | Served by the Worker via the `ASSETS` binding | Yes |
| User data path | Supabase HTTPS (PostgREST/Auth/Storage) with user JWT | Yes for auth; no business data path |
| Reporting data path | Drizzle over Hyperdrive/Supavisor, read-only service scope | No |
| Queue | One queue `ihss-jobs` with typed message union | No |
| Cron | SLA every 15 minutes; PM daily at 23:00 UTC | No |
| Rate limiting | App Worker → `IHSS_RATE_LIMITER` service binding → `ihss-rate-limiter` → `LIMITERS` Durable Object (`RateLimitCounter`, SQLite, migration `v1`) | Yes in code; not deployed |
| Secrets | Worker secrets; never in `wrangler.json` vars or the client bundle | Yes in code |
| Local dev | `nuxt dev` for UI; `wrangler dev` for Worker bindings; Supabase CLI for the local stack | Yes |

The deployable app config is generated at `.output/server/wrangler.json`. The root `wrangler.jsonc` is a merge template and cannot be dry-run on its own. Staging names, secrets, and isolation rules are in [`STAGING_ENVIRONMENT.md`](STAGING_ENVIRONMENT.md).

## 10.3 Known limitations

- Nuxt server routes on Workers have CPU-time limits; long exports must run in Queues, not inline.
- Supabase connection limits apply to direct Postgres; reporting uses pooled connections and bounded concurrency.
- Email volume depends on the selected provider; Supabase built-in email is not sized for national fan-out.
- Offline sync is best-effort and not a substitute for server availability.
- The project must run in an approved data-residency region (open decision OD-02).

# 11. Audit and Observability

> **Implementation status (2026-12-09):** audit capture is implemented for authentication service events and by database row triggers. Sentry, structured request logging, and metrics dashboards are **not** implemented. The bullets below mix current behaviour with target behaviour.

- Database triggers capture row-level CREATE/UPDATE/DELETE/STATUS_CHANGE for critical tables.
- Services capture events with no row change: LOGIN, LOGOUT, LOGIN_FAILURE, PASSWORD_CHANGE, EXPORT, FILE_UPLOAD, FILE_DELETE, ROLE_ASSIGNED, ROLE_REVOKED, PERMISSION_CHANGED, SYSTEM_JOB_EXECUTION.
- Row-trigger audit rows do **not** populate `request_id`, IP, or user agent today (`AUDIT.md` §2.1). Service events carry `request_id`; jobs carry `job_id`; system rows carry `actor_type = SYSTEM`. Do not claim end-to-end correlation until the documented fix lands.
- Audit rows are append-only by grant and by a mutation-rejecting trigger.
- Logs are structured JSON with `request_id`, route, status, duration, and user id (never tokens or passwords). Sentry captures exceptions with the same correlation id. Metrics cover request rate, error rate, latency, job failures, and queue depth.

# 12. Security Boundaries and Failure Modes

| Threat | Control | Residual risk |
|---|---|---|
| Client sets another user's id | Identity from JWT only | None if RLS tests pass |
| Cross-facility read | Facility scope in RLS | Policy bug; covered by negative tests |
| Privilege escalation | Super-admin-only role changes + trigger guard | Requires super-admin compromise |
| Service key leak | Server-only secret, never bundled | Worker compromise |
| Signed URL sharing | 1-hour TTL, scope-checked issuance | Link forwarded within TTL |
| Duplicate job side effects | Idempotency keys and unique constraints | Missed key; covered by tests |
| Audit tampering | Append-only grants + trigger | Database owner can still alter; operational control required |
| Offline replay of stale action | 409 conflict contract | User may choose to reapply |
| Enumeration via login | Generic errors + rate limit | Timing differences must be measured |

## Canonical References

- Product behaviour: [`PRD.md`](PRD.md)
- HTTP contract: [`API.md`](API.md)
- Data model and RLS matrix: [`ERD.md`](ERD.md)
- Execution conventions and API contract: [`Implementation.md`](Implementation.md)
- Stack and versions: [`TECH_STACK.md`](TECH_STACK.md)
- Decisions: [`adr/`](adr/README.md)
- Deployment evidence: [Nitro Cloudflare provider](https://nitro.build/deploy/providers/cloudflare), [Nuxt deployment](https://nuxt.com/docs/4.x/getting-started/deployment), [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security)
