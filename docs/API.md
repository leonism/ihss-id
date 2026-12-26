# IHSS API Contract

> **Canonical source for:** HTTP API surface, authentication and session contract, headers, envelopes, error mapping, pagination, idempotency, file lifecycle, endpoint catalogue, and the endpoint-level RBAC matrix.
> **Behaviour:** [`PRD.md`](PRD.md). **Schema:** [`ERD.md`](ERD.md). **Policies:** [`RLS_MATRIX.md`](RLS_MATRIX.md). **Audit events:** [`AUDIT.md`](AUDIT.md). **Architecture:** [`ARCHITECTURE.md`](ARCHITECTURE.md).
> **Status:** The authentication foundation is implemented in the repository: login/logout/session, refresh, password change/recovery, MFA, CSRF middleware and identity/RBAC helpers. This does not mean all production prerequisites are configured or all auth flows have runtime integration proof. Business-resource endpoints are marked individually below: implemented routes are evidenced by their repository handlers, tests and database contracts; unimplemented contracts remain proposed or deferred.

## Table of Contents

- [1. Scope and Authority](#1-scope-and-authority)
- [2. Conventions](#2-conventions)
- [3. Authentication and Session](#3-authentication-and-session)
- [4. Headers](#4-headers)
- [5. Envelopes](#5-envelopes)
- [6. Error Model](#6-error-model)
- [7. Pagination, Sorting, and Filtering](#7-pagination-sorting-and-filtering)
- [8. Idempotency and Concurrency](#8-idempotency-and-concurrency)
- [9. Resource Scope and Endpoint Patterns](#9-resource-scope-and-endpoint-patterns)
- [10. Endpoint Catalogue](#10-endpoint-catalogue)
- [11. File Lifecycle](#11-file-lifecycle)
- [12. Internal Jobs](#12-internal-jobs)
- [13. RBAC Matrix](#13-rbac-matrix)
- [14. Worked Examples](#14-worked-examples)
- [15. Reconciliation](#15-reconciliation)
- [16. Dependencies and Unresolved Items](#16-dependencies-and-unresolved-items)
- [17. Contract Checks](#17-contract-checks)

# 1. Scope and Authority

| Question | Owner |
|---|---|
| What the product must do | `PRD.md` |
| What the database stores | `ERD.md` + `supabase/migrations/` |
| Who may see which row | `RLS_MATRIX.md` + policies |
| What the HTTP API accepts and returns | **this document** |
| How code is organised and tested | `Implementation.md` |

Rules that follow from that split:

1. This document does not invent business rules. Every validation, transition, and permission below traces to a PRD requirement, a database constraint, or a trigger in the migrations.
2. Where the PRD and the schema disagree, this document follows the executable schema and records the difference in §15.
3. Every endpoint is `Settled`, `Proposed`, or `Deferred`.
   - **Settled**: requirement, permission, and schema support the contract as written.
   - **Proposed**: the contract is defined here but needs approval or a schema addition before implementation.
   - **Deferred**: cannot be specified honestly until a listed decision closes. It is absent from `v1`; a request returns `404 NOT_FOUND`.
4. No endpoint claims a database, RLS, or Storage behaviour that has executed. Static SQL reading only.

# 2. Conventions

| Rule | Value |
|---|---|
| Base path | `/api/v1` |
| Transport | HTTPS only; HTTP requests are rejected by the edge |
| Media type | `application/json; charset=utf-8`; file download returns a signed URL, not bytes |
| Field naming | Exact SQL column names in `snake_case`; no casing transform |
| Resource identity | `id` is a UUID string. Human codes (`ticket_number`, `batch_code`, `reference_code`, `record_code`) are read-only display values |
| Timestamps | RFC 3339 UTC with milliseconds, e.g. `2026-12-08T09:30:00.000Z` |
| Dates | `YYYY-MM-DD` |
| Enums | The exact database enum labels, uppercase |
| Nulls | A nullable field that belongs to the returned representation is `null`, never omitted. Examples in §14 may be abridged; the resource definition is authoritative |
| PATCH semantics | An omitted field is unchanged. An explicit `null` clears a nullable field only where the PRD or schema allows it |
| Unknown fields | Rejected with `VALIDATION_ERROR`; no silent stripping |
| Server-owned fields | `id`, `created_at`, `updated_at`, `created_by`, `reported_by`, `uploaded_by`, `verified_by`, `verified_at`, `status` where a command owns it. A client that sends them gets `VALIDATION_ERROR` |
| Success codes | `200` read/update, `201` create with `Location`, `202` accepted asynchronous work, `204` no content (logout, password change, mark-read) |
| Versioning | Additive fields allowed in `v1`; removal or meaning change requires `/api/v2`; deprecated routes send `Deprecation` and `Sunset` |
| Locale | `Accept-Language: id` (default) or `en`; `error.message` is localised and safe to display |

`GET /api/health` exists today outside `v1`. It returns `{"status":"ok","service":"ihss","timestamp":"..."}` and is not part of this contract.

# 3. Authentication and Session

Supabase Auth is the only identity and password provider (ADR 0004). Application API responses never return access tokens, refresh tokens, or service keys. Invitation acceptance is the only flow that temporarily handles one-time Supabase proof in the browser; the callback strips it from the visible URL and posts it to a same-origin server route that writes the session to HttpOnly cookies.

## 3.1 Token placement

| Item | Where it lives | Never |
|---|---|---|
| Session access and refresh tokens | Supabase SSR cookie storage, normally `sb-<project-ref>-auth-token` plus numbered chunks when required. The cookie is server-managed, HttpOnly, Secure in production, SameSite=Lax, Path=/; Supabase manages token rotation and storage lifetime. | API response bodies, logs, localStorage, persistent browser storage. Invitation tokens are removed from the callback URL immediately and exchanged server-side. |
| CSRF token | `ihss_csrf` cookie, readable by the page, plus `X-CSRF-Token` on protected unsafe methods | In a URL |
| Service role key | Private runtime configuration or Cloudflare Worker secret binding only | Any browser bundle or response |

The application uses `@supabase/ssr` with request-scoped `getAll`/`setAll` cookie handling. Do not assume separate `ihss_access` and `ihss_refresh` cookies. The exact Supabase cookie name is derived from the project and may be chunked. The browser uses same-origin API routes and does not instantiate a Supabase Auth client. Invitation verification runs through a server route; its response contains only an acceptance flag and the application first-login state.

`Authorization: Bearer <jwt>` is **not accepted for user sessions in v1**. A personal-access-token scheme for scripts is deferred (§16).

## 3.2 Session rules

- Login accepts `identifier` (username or email, both unique in `users`) and `password`. Facility-code login is deferred: `facility_code` is not unique per user, so no safe mapping exists (§16).
- The identifier is resolved to the provisioned email server-side. The client never queries the identity mapping.
- A missing, inactive, or unprovisioned profile denies access with the same generic message as a wrong password.
- Successful primary authentication writes a `LOGIN` service audit event. Unknown identifiers, inactive accounts, invalid credentials, and unresolved identities write a constrained anonymous `LOGIN_FAILURE` event using an HMAC-SHA256 identifier fingerprint; raw identifiers are never stored. Mandatory audit persistence failure returns generic `503 DEPENDENCY_UNAVAILABLE` without creating an authenticated session.
- Login failures are limited to 5 per normalized identifier and 20 per trusted Cloudflare client IP per 15 minutes. Recovery requests are limited to 10 per identifier and 20 per IP per 15 minutes. A Durable Object-backed service is required; production fails closed if the app service binding is unavailable.
- Every unsafe browser request (`POST`, `PATCH`, `PUT`, `DELETE`) requires an actual `Origin` header matching the configured app origin. CSRF token equality is also required except for login, forgot-password, recovery-reset, and invite-acceptance routes. Invite acceptance requires a one-time Auth proof in its POST body; same-origin Origin validation still applies. These exemptions never bypass Origin validation. Missing, malformed, `null`, or mismatched origins are rejected.
- Refresh rotates the Supabase SSR cookie family. An expired or revoked session returns `401 SESSION_EXPIRED`; the client redirects to login. It never retries indefinitely.
- Logout revokes only the current session (`scope: local`) and clears the CSRF cookie. Supabase SSR clears its session cookie family.
- Password change requires the current password except for a server-verified first-login user. It revokes other sessions (`scope: others`) and retains the current session. Recovery reset revokes all sessions (`scope: global`).
- MFA is required for accounts with `users.is_super_admin` (ADR 0009). Password-only login returns a restricted session with only `auth.session`; normal APIs enforce AAL2 server-side. Only the explicitly permitted auth-session and MFA flows remain reachable while MFA is pending.
- Deactivation must revoke sessions through the user-administration flow; that flow is not yet implemented.
- One-time recovery codes are removed from the visible URL before the recovery UI proceeds. Tokens, passwords, and OTPs are never written to logs, audit rows, or API response bodies.

## 3.3 Invite acceptance

`POST /api/v1/auth/invite/accept` is an unauthenticated, same-origin, one-time proof exchange. It accepts exactly one of:
- `{ "token_hash": "..."}` for the preferred server-side invitation email template; the server calls `verifyOtp({ token_hash, type: 'invite' })`.
- `{ "access_token": "...", "refresh_token": "..."}` for the default Supabase confirmation redirect fallback; the callback removes the URL fragment and forwards the pair in the same-origin POST body, and the server calls `setSession`.

The route validates the resulting Auth user against an active IHSS application profile before accepting the session. The server-side Supabase SSR cookie adapter writes the session to HttpOnly cookies. Invalid, expired, unlinked or inactive identities are rejected and any temporary local session is signed out. The endpoint never returns access/refresh tokens. The route is exempt from the CSRF double-submit equality check because the request carries a single-use Auth proof; strict Origin validation remains mandatory.

For production configuration, prefer the custom Invite email template using `{{ .TokenHash }}` with the invite redirect URL. The default confirmation template may deliver session tokens in a URL fragment; the callback fallback strips those values from browser history before the server exchange. The project's Site URL and redirect allowlist must include the exact application callback URL; an unapproved `redirectTo` is ignored by Supabase. See the [Supabase Auth email template guidance](https://supabase.com/docs/guides/auth/auth-email-templates) and [Auth user invitation guidance](https://supabase.com/docs/guides/auth/users).

## 3.4 Login identifiers in requests

`identifier` is the username or the email. Both are `VARCHAR` unique columns. The API never accepts `users.id` or `auth_user_id` as a login credential.

# 4. Headers

| Header | Direction | Required | Contract |
|---|---|---|---|
| `Cookie` | Request | Session endpoints | Supabase SSR cookie family (including chunks where required) and `ihss_csrf` |
| `X-CSRF-Token` | Request | All unsafe methods | Must equal the `ihss_csrf` cookie |
| `X-Request-ID` | Both | Optional | Accepted only as UUID version 1–8 with RFC variant bits; otherwise a UUID v4 is generated |
| `Idempotency-Key` | Request | Required on endpoints marked **required** in §10 | UUID or 8–64 safe ASCII characters; scoped to actor + stable operation identifier |
| `If-Match` | Request | Optional on state-changing endpoints | Weak ETag from the last `GET`; mismatch returns `409 CONFLICT` |
| `Accept-Language` | Request | Optional | `id` or `en` |
| `ETag` | Response | Single-resource `GET` and mutation responses | `W/"<updated_at as epoch milliseconds>"` |
| `Location` | Response | `201` | Absolute path of the created resource |
| `X-Request-ID` | Response | Always | Echoes or supplies the correlation id |
| `Retry-After` | Response | `429`, `503` | Seconds |
| `Deprecation`, `Sunset` | Response | Deprecated routes | RFC 8594 / RFC 9745 values |

Supabase SSR session cookies are HttpOnly and SameSite=Lax; Secure is forced for production. Cookie expiry/rotation follows Supabase SSR session configuration rather than an application-imposed one-hour refresh-cookie lifetime. `ihss_csrf` is intentionally readable by the browser.

# 5. Envelopes

These are the canonical envelopes from `Implementation.md` §4, restated because this document now owns the wire contract.

## 5.1 Success

```json
{
  "success": true,
  "data": {},
  "meta": {
    "request_id": "11111111-1111-4111-8111-111111111111",
    "timestamp": "2026-12-08T09:30:00.000Z"
  }
}
```

`204` responses have no body. `202` responses return `{ "success": true, "data": { "job_id": "...", "status": "QUEUED" }, "meta": {...} }`.

## 5.2 Error

```json
{
  "success": false,
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "Data yang dikirim tidak valid.",
    "details": [
      { "field": "serial_number", "code": "REQUIRED", "message": "Nomor seri wajib diisi." }
    ]
  },
  "meta": {
    "request_id": "11111111-1111-4111-8111-111111111111",
    "timestamp": "2026-12-08T09:30:00.000Z"
  }
}
```

- Exactly one `error.code` per response.
- `details` appears only for `VALIDATION_ERROR` and field-level `409` conflicts.
- `message` is localised and safe to show. Internal text, stack traces, SQL, constraint names, and storage paths never reach the client.
- A failed request has no `data` member.

## 5.3 List metadata

```json
{
  "success": true,
  "data": [],
  "meta": {
    "request_id": "11111111-1111-4111-8111-111111111111",
    "timestamp": "2026-12-08T09:30:00.000Z",
    "pagination": { "page": 1, "page_size": 25, "total": 132, "total_pages": 6 }
  }
}
```

Cursor mode replaces `pagination` with `{ "page_size": 25, "next_cursor": "eyJpZCI6..." }` and omits `total`.

# 6. Error Model

## 6.1 Codes

| HTTP | Code | Meaning | Retry |
|---|---|---|---|
| 400 | `VALIDATION_ERROR` | Shape, type, format, unknown field, or missing required field | No |
| 401 | `UNAUTHENTICATED` | No session, invalid cookie, or inactive profile | No; go to login |
| 401 | `SESSION_EXPIRED` | Access token expired or revoked | Refresh once, then login |
| 403 | `FORBIDDEN` | Authenticated but lacking permission or scope; includes CSRF mismatch | No |
| 404 | `NOT_FOUND` | Missing **or** invisible to this caller. Used for every out-of-scope read so existence does not leak | No |
| 409 | `CONFLICT` | Stale `If-Match`, idempotency key reused with a different body, or offline replay against changed state | Reload, then reapply |
| 409 | `DUPLICATE_RECORD` | A unique business key already exists | No |
| 409 | `INVALID_TRANSITION` | Lifecycle edge not allowed | No |
| 413 | `PAYLOAD_TOO_LARGE` | Body or file over the limit | No |
| 415 | `UNSUPPORTED_MEDIA_TYPE` | MIME type or `Content-Type` not allowed | No |
| 422 | `BUSINESS_RULE_VIOLATION` | Shape valid, domain rule or trigger gate rejected it | No |
| 429 | `RATE_LIMITED` | Attempt limit exceeded; `Retry-After` set | After the delay |
| 500 | `INTERNAL_ERROR` | Unexpected failure; `request_id` logged | Yes, once, same idempotency key |
| 503 | `DEPENDENCY_UNAVAILABLE` | Database, Auth, or Storage unavailable; `Retry-After` set | After the delay |

## 6.2 Trigger-to-API mapping

The catalogue in §6.1 and the trigger definitions in `20261207091100_triggers.sql` produce this table. Endpoint cards cite it directly.

| Trigger exception | API code | HTTP |
|---|---|---|
| `INVALID_EQUIPMENT_TRANSITION`, `INVALID_TICKET_TRANSITION` | `INVALID_TRANSITION` | 409 |
| `LIFECYCLE_GATE` | `BUSINESS_RULE_VIOLATION` | 422 |
| `TRANSITION_REASON_REQUIRED` | `VALIDATION_ERROR` | 400 |
| `TICKET_CLOSURE_REQUIRES_BA_PENYELESAIAN` | `BUSINESS_RULE_VIOLATION` | 422 |
| `TICKET_FOLLOWUP_REQUIRED` | `BUSINESS_RULE_VIOLATION` | 422 |
| `TICKET_EQUIPMENT_FACILITY_MISMATCH`, `TICKET_MUST_START_PENDING` | `VALIDATION_ERROR` | 400 |
| `DISTRIBUTION_RECEIPT_INCOMPLETE` | `VALIDATION_ERROR` | 400 |
| `HANDOVER_DOCUMENTS_REQUIRED`, `HANDOVER_VERIFIER_REQUIRED` | `BUSINESS_RULE_VIOLATION` | 422 |
| `FUNCTIONAL_TEST_VERIFY_REQUIRES_LULUS`, `TRAINING_VERIFICATION_CANNOT_BE_REVOKED`, `FUNCTIONAL_TEST_VERIFICATION_CANNOT_BE_REVOKED` | `BUSINESS_RULE_VIOLATION` | 422 |
| `FUNCTIONAL_TEST_VERIFIED_IMMUTABLE`, `TRAINING_VERIFIED_IMMUTABLE` | `CONFLICT` | 409 |
| unique violation (`23505`) | `DUPLICATE_RECORD` | 409 |
| foreign key (`23503`), check (`23514`) without a named trigger | `VALIDATION_ERROR` | 400 |
| append-only (`42501` on `audit_log`, `equipment_status_history`) | `FORBIDDEN` | 403 |

Mapping rules:

1. The service translates by exception code and a fixed prefix match. It never forwards `SQLERRM` text.
2. An unmapped database error becomes `500 INTERNAL_ERROR` with the `request_id`; the raw error goes to logs only.
3. RLS rejects a write by affecting zero rows. That is reported as `404 NOT_FOUND`, not `403`, so a caller cannot probe which rows exist.

## 6.3 Rate limits

| Route | Limit | Scope |
|---|---|---|
| `POST /auth/login` | 5 failed attempts / 15 min per identifier, 20 failed attempts / 15 min per trusted edge IP | Failed authentication only; successful identity resolution releases reservations |
| `POST /auth/password/forgot` | 10 requests / 15 min per identifier, 20 requests / 15 min per trusted edge IP | All well-formed requests |
| Other routes | No numeric per-actor limiter is currently implemented | Do not claim a limit until configured and tested |

Production implementation uses the separate Durable Object Worker under `cloudflare/rate-limiter/`, accessed through the app's private `IHSS_RATE_LIMITER` service binding. The Worker and binding are **not deployed/configured by this repository change**. Production authentication endpoints fail closed with `503 DEPENDENCY_UNAVAILABLE` until that binding is configured and verified.

# 7. Pagination, Sorting, and Filtering

- Page mode: `?page=1&page_size=25`; default 25, maximum 100. Out-of-range values return `VALIDATION_ERROR`.
- Cursor mode: `?cursor=<opaque>&page_size=25` for feeds above 10,000 rows. Cursors are opaque; clients do not construct them.
- Sorting: `?sort=-created_at`. A leading `-` means descending. Each endpoint lists its allowed sort fields; any other value returns `VALIDATION_ERROR`.
- Filters are explicit query parameters validated by a strict schema. Unknown filters return `VALIDATION_ERROR`. There is no generic `q` where an endpoint does not list one.
- `page_size` above the maximum is rejected, not clamped, so a client cannot believe it received everything.

# 8. Idempotency and Concurrency

## 8.1 Idempotency

- Mutating endpoints accept `Idempotency-Key`; endpoints marked **required** in §10 reject a request without one using `VALIDATION_ERROR`.
- The key must contain 8–64 safe ASCII characters (UUIDs are valid) and is scoped by the authenticated application actor, a stable versioned operation identifier, and the client key. The operation identifier represents the endpoint/action contract, not an arbitrary URL string.
- The server fingerprints canonical JSON: object keys are sorted recursively, array order is preserved, and non-JSON values are rejected. The payload supplied to the helper must include every validated value that can affect the result (path parameters, relevant query parameters, body fields and applicable preconditions), not merely the raw body. The database stores the SHA-256 fingerprint, not the original request body.
- Same actor + operation + key + request hash returns the stored successful response (2xx status and bounded JSON body) for 24 hours. A replay uses the original response payload, including its saved response envelope and request metadata. Headers such as `Location` must be deterministically reconstructed from the saved DTO, or explicitly added to an allowlisted response-metadata contract before an endpoint claims full replay equivalence.
- Same actor + operation + key with a different request hash returns `409 CONFLICT`.
- A duplicate while the first claim lease is active returns an in-progress decision and must not execute the mutation again.
- A claim may become retryable only when the caller can prove no side effect began. An expired in-progress lease or uncertain external outcome moves to `RECONCILIATION_REQUIRED`; it is never automatically re-executed.
- Saved response DTOs are limited to 64 KiB and must not contain credentials, access/refresh tokens, OTPs, or other secrets.
- The private `private.api_idempotency_records` table is inaccessible to `anon` and `authenticated`; service-role-only RPCs perform claim, completion, release and bounded cleanup. The server helper derives the actor from the verified `AppIdentity`, never from the request body.
- Database-only mutations must execute reservation, domain mutation and completion within one transaction boundary (for example, one database function). Supabase Auth Admin calls cannot share a Postgres transaction and require an explicit saga/compensation/reconciliation design.
- Offline replay always sends the original key it queued with. Background jobs must use a stable operation identifier and deterministic key namespace distinct from HTTP requests.
- **Implementation boundary:** Phase 4A-01 provides the durable reservation/replay foundation only. No user-management endpoint consumes it yet, and export/job state plus a scheduled cleanup runtime remain unimplemented. Do not claim endpoint-level replay safety until each mutation integrates the helper and tests its transaction or saga boundary.

## 8.2 Concurrency

- Single-resource `GET` and mutation responses carry `ETag: W/"<updated_at epoch ms>"`.
- Mutations that can overwrite user work accept `If-Match`. A mismatch returns `409 CONFLICT` with `details` describing the stale field and the current value:

```json
{
  "success": false,
  "error": {
    "code": "CONFLICT",
    "message": "Data sudah berubah. Muat ulang lalu ulangi.",
    "details": [
      { "field": "updated_at", "code": "STALE", "expected": "1765181400000", "current": "1765181523000" }
    ]
  },
  "meta": { "request_id": "11111111-1111-4111-8111-111111111111", "timestamp": "2026-12-08T09:30:00.000Z" }
}
```

- Commands that are pure state transitions (`.../status`, `.../verify`, `.../complete`, `.../resolve`) do not accept `If-Match`; the trigger's current-state check is the guard and returns `409 INVALID_TRANSITION`.

# 9. Resource Scope and Endpoint Patterns

## 9.1 Scope vocabulary

| Scope | Predicate |
|---|---|
| `national` | `PLATFORM_ADMIN` or `KEMENKES` |
| `jurisdiction` | Dinas: `has_region_access(row.region_id)`; a ticket or equipment resolves through its facility's region |
| `facility` | `can_access_facility(row.facility_id)` |
| `assigned` | Field Engineer with an active `engineer_facility_assignments` row |
| `own` | `row.user_id = current_app_user_id()`, or the ticket/message/document ownership rule |
| `none` | No read and no write |

The database is authoritative. A service check that disagrees with RLS is a bug; RLS wins and reports `404`.

## 9.2 Standard list contract

These attributes apply to every list endpoint in §10 and are not repeated per row.

| Aspect | Contract |
|---|---|
| Method / path | `GET /<collection>` |
| Auth | Session cookie + CSRF only for unsafe methods |
| Permission | Stated in the group table |
| Scope | Stated in the group table; enforced by RLS and repeated in the repository query |
| Headers | Standard (§4). No `Idempotency-Key` |
| Success | `200`, `data` array, `meta.pagination` or `next_cursor` |
| Errors | Baseline set + resource filters |
| Audit | None for list reads (AUDIT.md §3.3) |
| Side effects | None |
| Idempotency | Not applicable |
| Acceptance | A caller outside scope sees an empty array or `404` for a direct id; never another tenant's row count |

**Baseline error set for every authenticated endpoint:** `400 VALIDATION_ERROR`, `401 UNAUTHENTICATED`, `401 SESSION_EXPIRED`, `403 FORBIDDEN`, `404 NOT_FOUND`, `429 RATE_LIMITED`, `500 INTERNAL_ERROR`, `503 DEPENDENCY_UNAVAILABLE`. Endpoint cards list only additional codes.

## 9.3 Standard detail contract

`GET /<collection>/{id}`: same auth and scope as the list, returns one object or `404`, carries `ETag`, no audit, no side effects.

## 9.4 Standard write contract

- `POST /<collection>` returns `201` + `Location` + the created object.
- `PATCH /<collection>/{id}` returns `200` + the updated object. Unknown or server-owned fields are rejected.
- No `DELETE` is exposed for operational records. The database revokes delete on reference and operational tables; deactivation is a state change, not a delete.
- Every successful write is audited once. A row change is captured by the row trigger; the PRD's logical event names (`TICKET_CREATED`, `USER_CREATED`, `ROLE_ASSIGNED`, `DISTRIBUTION_RECEIPT_CONFIRMED`, and similar) are labels for that trigger row, not extra inserts.
- `audit_log.action` has only six enum values: `CREATE`, `UPDATE`, `DELETE`, `STATUS_CHANGE`, `LOGIN`, `FILE_UPLOAD`. A logical event that shares one of them is distinguished by `table_name` and `after_data.event`. [`AUDIT.md` §3.2](AUDIT.md#32-service-events-no-row-change) holds the exact mapping.
- A command that changes several rows produces one row-trigger event per changed row. It does not add a summary row.

# 10. Endpoint Catalogue

Status legend: **S** settled, **P** proposed, **D** deferred.

## 10.A Authentication and Session

Module: PRD N.1. Permission: public or `auth.session`.

| # | Endpoint | Status | Auth | Notes |
|---|---|---|---|---|
| A1 | `POST /auth/login` | S | Public | Sets cookies; never returns tokens |
| A2 | `POST /auth/logout` | S | Session | Revokes session, clears cookies |
| A3 | `POST /auth/refresh` | S | Refresh cookie | Rotates both cookies |
| A4 | `GET /auth/session` | S | Session | Current user, role, scope, permissions |
| A5 | `POST /auth/password` | S | Session | Current + new password |
| A6 | `POST /auth/password/forgot` | S | Public | Always `202` |
| A7 | `POST /auth/password/reset` | S | Public (recovery code) | Completes reset |
| A8 | `POST /auth/mfa/enroll` | S | Session | Returns enrolment challenge |
| A9 | `POST /auth/mfa/verify` | S | Interim session | Verifies factor, completes login |

### A1 `POST /auth/login`

- **Purpose / permission / scope:** establish a session. Public, no scope.
- **Headers:** `Content-Type`, optional `X-Request-ID`. No CSRF (no session yet).
- **Body:** `{ "identifier": "santi.puskesmas1", "password": "..." }`. `identifier` required, ≤100 chars (PRD N.1); `password` required, length bound enforced by the identity provider.
- **Validation:** identifier matched case-insensitively against `users.username` or `users.email`; profile must exist with `is_active = true`; failure is generic.
- **Success:** `200` with `data` = session summary (§14.1) and Supabase SSR session cookies. If MFA is required: `200` with `{ "mfa_required": true, "enrollment_required": false }`; the session summary is restricted to `auth.session`.
- **Errors:** `400 VALIDATION_ERROR`, `401 UNAUTHENTICATED`, `429 RATE_LIMITED`.
- **Audit:** `LOGIN` on successful primary authentication; anonymous `LOGIN_FAILURE` on unknown identifier, inactive account, invalid credentials, or unresolved identity. Failure rows contain only a constrained reason and HMAC identifier fingerprint, never the raw identifier. If mandatory audit persistence fails, the route returns generic `503 DEPENDENCY_UNAVAILABLE`; if successful-login audit persistence fails, the local Supabase session is signed out and no authenticated response is returned.
- **Side effects:** session created; failure counters incremented.
- **Idempotency:** not applicable.
- **Acceptance:** correct credentials create a session; wrong credentials return one generic message; a deactivated user cannot log in; no token appears in the body, URL, or log.

### A2 `POST /auth/logout`

- **Purpose / permission / scope:** revoke the session. `auth.session`, own session.
- **Headers:** CSRF required.
- **Body:** none.
- **Success:** `204`, cookies cleared.
- **Errors:** baseline.
- **Audit:** `LOGOUT`.
- **Side effects:** Supabase session revoked; offline queue purged client-side.
- **Idempotency:** safe to repeat.
- **Acceptance:** the old cookies no longer authenticate; repeat logout still returns `204`.

### A3 `POST /auth/refresh`

- **Purpose / permission / scope:** rotate an expired access cookie. Refresh cookie, own session.
- **Headers:** CSRF required; the `ihss_csrf` cookie outlives an expired access cookie.
- **Body:** none.
- **Success:** `200` with the session summary and rotated cookies.
- **Errors:** `401 SESSION_EXPIRED` when the refresh token is invalid or revoked.
- **Audit:** none; refresh is not a business event.
- **Side effects:** new access and refresh cookies.
- **Acceptance:** an expired access token refreshes once; a replayed old refresh token fails.

### A4 `GET /auth/session`

- **Purpose / permission / scope:** return the caller's identity, role, facility, region, jurisdictions, active assignments, and permission keys. `auth.session`, own.
- **Success:** `200` with `data` = session summary + `permissions: string[]`.
- **Errors:** baseline.
- **Side effects:** none.
- **Acceptance:** a permission the role does not hold never appears; a deactivated user gets `401`.

### A5 `POST /auth/password`

- **Body:** `{ "new_password": "..." }` for a server-verified first-login account; otherwise `{ "current_password": "...", "new_password": "..." }`. The new password must satisfy the identity provider policy and differ from the current one.
- **Success:** `204`.
- **Errors:** `400 VALIDATION_ERROR` (a wrong current password is reported on `current_password` to avoid an oracle), `401 UNAUTHENTICATED` when the session is gone.
- **Audit:** `PASSWORD_CHANGE`.
- **Side effects:** other sessions for the user are revoked.
- **Idempotency:** not applicable.
- **Acceptance:** the new password works; the old one fails; no password value appears in audit.

### A6 `POST /auth/password/forgot`

- **Body:** `{ "identifier": "..." }`.
- **Success:** `202` for any well-formed identifier, whether or not it exists.
- **Errors:** `400 VALIDATION_ERROR`, `429 RATE_LIMITED`.
- **Audit:** none (no account enumeration signal).
- **Acceptance:** response time and body do not differ between a known and unknown identifier.

### A7 `POST /auth/password/reset`

- **Body:** exactly one of `{ "token_hash": "<recovery token hash>", "password": "..." }` or `{ "code": "<PKCE authorization code>", "password": "..." }`.
- **Success:** `204`.
- **Errors:** `400 VALIDATION_ERROR` for an invalid or expired code.
- **Audit:** `PASSWORD_CHANGE`.
- **Acceptance:** a used code fails; the reset revokes existing sessions.

### A8 `POST /auth/mfa/enroll`

- **Body:** none. Returns `{ "factor_id": "...", "qr_svg": "...", "secret": "..." }` once, never again.
- **Errors:** `403 FORBIDDEN` if a verified factor already exists.
- **Audit:** none until verified.
- **Acceptance:** the secret is never returned by any later call.

### A9 `POST /auth/mfa/verify`

- **Body:** `{ "factor_id": "...", "code": "123456" }`.
- **Success:** `200` + session summary; the server Supabase SSR client updates its session cookie family. AAL2 must be independently confirmed before ordinary API access.
- **Errors:** `400 VALIDATION_ERROR` for a wrong or expired code.
- **Audit:** `MFA_ENROLLED` only when this call completes a first enrolment; a login challenge writes no second event.
- **Acceptance:** a super-admin cannot obtain an access cookie without a verified factor.

## 10.B Users and Access Administration

Module: PRD N.2. Permissions: `user.read`, `user.create`, `user.update`, `user.deactivate`, `user.role.assign`, `user.scope.assign`.

All endpoints require `PLATFORM_ADMIN` (`national`) except `PATCH /users/me`, which is `own`. Only a super-admin may create or modify a `PLATFORM_ADMIN`; no user may change their own role; the last super-admin cannot be demoted or deactivated.

| # | Endpoint | Status | Permission | Body / query |
|---|---|---|---|---|
| B1 | `GET /users` | S | `user.read` | `role`, `facility_id`, `region_id`, `is_active`, `q`, `sort` (`full_name`, `created_at`), pagination |
| B2 | `POST /users` | S | `user.create` | profile fields below |
| B3 | `GET /users/{id}` | S | `user.read` | — |
| B4 | `PATCH /users/{id}` | S | `user.update` | `full_name`, `phone` only; email change requires a separate verified Auth email-change workflow |
| B5 | `PUT /users/{id}/role` | S | `user.role.assign` | `{ "role_name": "...", "reason": "..." }` |
| B6 | `PUT /users/{id}/scope` | S | `user.scope.assign` | `{ "facility_id": null, "region_id": null, "jurisdictions": [], "assignment_facility_ids": [], "reason": "..." }`; optional `role_name` requires `user.role.assign` |
| B7 | `POST /users/{id}/deactivate` | S | `user.deactivate` | `{ "reason": "..." }` |
| B8 | `POST /users/{id}/reactivate` | S | `user.update` | `{ "reason": "..." }` |
| B9 | `PATCH /users/me` | S | `profile.update` | `full_name`, `phone` only |
| B10 | `GET /users/me` | S | `auth.session` (`own`) | — |

### B1 `GET /users`

- **Filters:** optional `role` (one of the five canonical roles), `facility_id`, `region_id`, `is_active`, and `q` (1–100 safe letters/numbers/email-search characters). Unknown filters and repeated scalar parameters are rejected.
- **Sorting:** `full_name`, `-full_name`, `created_at`, or `-created_at`; default `-created_at`. A stable `id` tie-breaker is applied.
- **Pagination:** page mode only in this endpoint; `page` defaults to 1 and `page_size` to 25 (maximum 100). The response includes exact count and `total_pages`.
- **Authorization:** `user.read`; only a Platform Admin role may list profiles. The caller JWT and `users_read` RLS policy are used. No service-role read.
- **Response:** safe profile DTO with role, facility/region, activity and lifecycle timestamps. Each row also carries `facility` (`id`, `name`, `facility_code`) and `region` (`id`, `province_name`, `city_name`) labels for display, plus the active `jurisdictions` list. Auth user IDs, tokens and credential metadata are never returned.

### B3 `GET /users/{id}`

- **Path:** UUID application profile ID.
- **Authorization:** `user.read`; the caller JWT and RLS are authoritative. An inaccessible or absent profile returns `404 NOT_FOUND`.
- **Response:** safe profile DTO plus jurisdiction and engineer-facility assignment summaries. The response carries a strong ETag containing the exact `updated_at` value for safe optimistic concurrency.

### B10 `GET /users/me`

- **Authorization:** authenticated active user; own profile only. No elevated user-administration permission is required.
- **Response:** safe current profile DTO plus the caller's jurisdiction and engineer-facility assignment summaries. Uses the caller JWT and existing self-read RLS policies; no service-role read. Returns a strong ETag containing the exact `updated_at` value.

### B4 `PATCH /users/{id}`

- **Authorization:** `user.update`; Platform Admin only. The acting admin cannot use this route to update their own account; use B9 instead.
- **Headers:** CSRF and `If-Match` required. The value must exactly match the strong ETag from B3. Missing precondition is `400 VALIDATION_ERROR`; stale version is `409 CONFLICT`.
- **Body:** one or both of `full_name` (1-200 characters) and `phone` (valid phone string or `null` to clear). Unknown fields are rejected. Email, username, Auth identity, role, facility/region scope, active and first-login fields are not editable here.
- **Concurrency:** the update is a database compare-and-swap on `updated_at`; a concurrent update returns `409 CONFLICT` without overwriting the newer profile.
- **Data access:** uses the caller JWT and RLS. No service-role database update.
- **Audit:** one row-trigger-generated `UPDATE` audit record. No duplicate manual audit row.
- **Email changes:** deferred until an Auth-provider confirmation workflow can synchronize the verified identity and application profile without temporary identity mismatch.

### B9 `PATCH /users/me`

- **Authorization:** authenticated active user with `profile.update`; own profile only.
- **Headers:** CSRF and `If-Match` required. The value must exactly match the strong ETag from B10. Stale versions return `409 CONFLICT`.
- **Body:** `full_name` and/or `phone` only. `phone: null` clears the phone number. Unknown fields, including email, role, scope and account status, are rejected.
- **Concurrency:** database compare-and-swap on `updated_at`; no lost update.
- **Data access:** caller JWT and RLS. Authenticated database column grants expose UPDATE only on `full_name` and `phone`.
- **Audit:** one trigger-generated row. No service-role update.

### B2 `POST /users`

- **Purpose:** create an Auth identity and its `users` profile in one command.
- **Headers:** CSRF; `Idempotency-Key` **required**.
- **Body:** `{ "username", "full_name", "email", "phone", "role_name", "facility_id", "region_id", "jurisdictions": [], "assignment_facility_ids": [] }`.
- **Validation:** username and email unique; email format; role one of the five; `FACILITY_ADMIN` requires `facility_id`; `DINAS_KESEHATAN` requires at least one jurisdiction; `FIELD_ENGINEER` is expected to have at least one active assignment, and PRD N.2 permits none only with a warning.
- **Success:** `201` + `Location` + the safe user profile DTO. A Field Engineer created with no active facility assignments receives a `NO_ACTIVE_ASSIGNMENTS` warning.
- **Errors:** `400 VALIDATION_ERROR` (strict allowlist/payload), `409 DUPLICATE_RECORD`, `409 IN_PROGRESS`, `409 RECONCILIATION_REQUIRED` (an uncertain Auth side effect is quarantined and must not be re-invited), `403 FORBIDDEN` (non-super-admin targeting `PLATFORM_ADMIN`), `422 BUSINESS_RULE_VIOLATION`.
- **Audit:** one `CREATE` on `users` by trigger. `USER_CREATED`, `ROLE_ASSIGNED`, and `SUPER_ADMIN_GRANTED` are labels for that row, not extra rows.
- **Side effects:** Supabase invite email; no password is stored in the app schema.
- **Acceptance:** the invite arrives; a duplicate username or email is rejected; the role takes effect on the next request; one audit row per change.
- **Saga:** the idempotency claim and saga are created before the Auth Admin invitation. A successful invitation is recorded before profile/scope creation. The profile, scope rows, audit triggers and idempotency response complete in one Postgres transaction. An unknown Auth outcome or uncertain profile commit is marked `RECONCILIATION_REQUIRED`; the same key is not allowed to send a second invitation until an authorized operator resolves it.
- **Activation:** the invite redirect uses `/auth/callback`; verified sessions for `is_first_login` users are sent to `/change-password`. Passwords remain exclusively in Supabase Auth.
- **Reconciliation:** `GET /users/provisioning-reconciliations` is limited to active Platform Admins. It only lists quarantined or expired pending operations; it does not silently retry, delete Auth users, or modify profile state.

### B5 `PUT /users/{id}/role`

- **Authorization:** `user.role.assign`; super-admin only. The acting super-admin cannot change their own role.
- **Headers:** CSRF and `If-Match` required. The ETag must match B3's latest `updated_at`.
- **Body:** `{ "role_name": "FACILITY_ADMIN | FIELD_ENGINEER | PLATFORM_ADMIN | DINAS_KESEHATAN | KEMENKES", "reason": "..." }`. Reason is mandatory (8-500 characters).
- **Validation:** only the five canonical roles are accepted. A role-only change is allowed only when the target's existing scope is compatible with the new role. Use B6 to atomically change both role and scope where a transition requires a different scope shape. A super-admin flag is never granted by assigning the `PLATFORM_ADMIN` role.
- **Concurrency:** database compare-and-swap on `updated_at`; stale versions return `409 CONFLICT`.
- **Errors:** `403 FORBIDDEN`, `422 BUSINESS_RULE_VIOLATION` (scope incompatibility or lifecycle invariant), `404 NOT_FOUND`, `409 CONFLICT`.
- **Audit:** the database trigger records before/after role values, actor and reason. The mutation and audit row are one transaction.

### B6 `PUT /users/{id}/scope`

- **Authorization:** `user.scope.assign`; active Platform Admin. Self-scope changes are prohibited. Supplying optional `role_name` also requires `user.role.assign` and a super-admin actor.
- **Headers:** CSRF and `If-Match` required. The ETag must match B3's latest `updated_at`.
- **Body:** complete replacement:
  `{ "facility_id": null, "region_id": null, "jurisdictions": [{ "level": "PROVINCE", "province_code": "32", "region_id": null }], "assignment_facility_ids": [], "reason": "..." }`.
  `role_name` is optional and, when included, changes role and scope atomically. Every submission includes facility/region nulls and both arrays, including empty arrays when a scope type is cleared.
- **Scope shapes:** `FACILITY_ADMIN` requires one active facility; `FIELD_ENGINEER` uses facility assignments (zero assignments are permitted but produce no facility access); `DINAS_KESEHATAN` requires at least one province or city jurisdiction; `PLATFORM_ADMIN` and `KEMENKES` have no facility or jurisdiction scope.
- **Validation:** facility and region references must exist, facilities must be active, province/city jurisdiction relationships must match the current `regions` rows, arrays must be unique, and unsupported fields are rejected. The official geography source/version remains OD-03 and is not inferred from synthetic fixtures.
- **Concurrency:** all profile and scope table changes execute in one Postgres transaction under the `If-Match` version.
- **Audit:** each changed `users`, `user_jurisdictions`, and `engineer_facility_assignments` row is trigger-audited with the same mandatory reason. Removed assignments are retained as inactive history. New/returned assignments are reactivated instead of duplicated.
- **Acceptance:** removed scopes stop authorizing access on the next request. No second audit event is manually emitted by the API.

### B7 `POST /users/{id}/deactivate`

- **Authorization:** `user.deactivate`; active Platform Admin. Self-deactivation is prohibited.
- **Headers:** CSRF and `If-Match` required. The ETag must match B3's latest `updated_at`.
- **Body:** `{ "reason": "..." }`; reason is mandatory (8-500 characters).
- **Success:** `200` with `is_active = false`.
- **Protection:** the last active super-admin cannot be deactivated. A super-admin cannot deactivate their own account.
- **Audit:** trigger records the status transition, actor and reason.
- **Access behavior:** the profile becomes inactive in the same transaction. The central identity/RLS helpers no longer resolve an active application identity, so subsequent application API/database requests are denied. This endpoint does not revoke or delete the Supabase Auth JWT itself; do not describe it as immediate Auth-session revocation. Existing tokens stop granting IHSS application access because the profile is inactive.

### B8 `POST /users/{id}/reactivate`

- **Authorization:** `user.update`; active Platform Admin. Reactivation of a super-admin profile is subject to the database super-admin guard.
- **Headers:** CSRF and `If-Match` required.
- **Body:** `{ "reason": "..." }`; reason is mandatory (8-500 characters).
- **Success:** `200` with `is_active = true`.
- **Audit:** trigger records the status transition, actor and reason.
- **Acceptance:** a reactivated user can establish application access again on their next authenticated request, subject to role, scope and MFA restrictions.

### B11 Administration console (Nuxt)

- **Routes:** `/admin/users` (directory), `/admin/users/new` (invitation), `/admin/users/[id]` (profile, role/scope, lifecycle) and `/admin/users/reconciliations` (read-only provisioning reconciliation).
- **Authorization:** the global route middleware redirects callers without `user.read` away from `/admin/*`. The API remains the authoritative check: every request uses the caller JWT and returns `403 FORBIDDEN` when a permission is missing. Hiding a control never grants access.
- **Directory:** server-side search, role/facility/region/status filters, sorting and pagination; `page_size` is capped at 100 and the browser never downloads the full directory. Filters and clearing are explicit.
- **Invitation:** collects username, full name, email, optional phone, one of the five canonical roles and the role-specific scope. No password field exists. Every submission sends a stable `Idempotency-Key` for that logical payload and never removes it after an uncertain outcome. `DUPLICATE_RECORD`, `IN_PROGRESS` and `RECONCILIATION_REQUIRED` produce distinct, actionable states; a second invitation is blocked until reconciliation.
- **Profile:** the admin edit form submits only `full_name` and `phone` with the strong ETag and CSRF token. Email and Auth identity are never posted. A `409 CONFLICT` displays the server copy beside local edits and requires an explicit server reload before resubmission.
- **Role and scope:** changes require a reason of 8–500 characters and `If-Match`. A role transition that changes the scope shape is sent as one atomic B6 request; a same-shape role-only change uses B5. Self role/scope changes are not offered.
- **Lifecycle:** deactivation and reactivation use the confirmation dialog with a mandatory reason. The copy states that the IHSS application profile becomes inactive on subsequent requests, and that the Supabase Auth JWT/session itself is not revoked. Self-deactivation is not offered; backend last-super-admin protection surfaces as a conflict.
- **Reconciliation:** the UI only lists `GET /users/provisioning-reconciliations`; it does not invent retry, delete or resolve endpoints.
- **States:** loading, refreshing, empty-no-data, empty-no-results, error, forbidden, offline, stale, submitting/queued and conflict are rendered in Indonesian and English, with live regions, labelled controls, keyboard access and responsive tables. Reference-data failure disables scope selectors and states that geography/facility data is unavailable rather than fabricating options.


## 10.C Guidance Hub (Panduan)

Module: PRD N.3. Permission: `guidance.read`, `guidance.manage`. **Status: D — deferred.**

| # | Endpoint | Status | Reason |
|---|---|---|---|
| C1 | `GET /guidance` | D | No guidance table in the 21-table baseline |
| C2 | `GET /guidance/{id}` | D | Same |
| C3 | `POST /guidance` | D | Same; needs publish state and version model |
| C4 | `PATCH /guidance/{id}` | D | Same |

Blocking facts, stated so nobody implements a fake contract:

1. `file_attachments.entity_type` allows `EQUIPMENT`, `TICKET`, `PM`, `HANDOVER`, `DISTRIBUTION`, `TRAINING`, `UJI_FUNGSI`; there is no `GUIDANCE`.
2. `file_attachments.mime_type` does not allow `video/mp4`, which PRD N.3 requires for videos.
3. There is no table for guidance documents, categories, publish state, or versions.
4. Therefore the module cannot be served by `file_attachments` plus a bucket without a schema change. See OD-12 and §16.
5. Until then, `/guidance` is not registered and returns `404`.

## 10.D Dashboard and Reports

Module: PRD N.4. Permissions: `dashboard.read`, `report.read`, `report.export`, scoped as `own facility`, `assigned`, `jurisdiction`, or `national`.

| # | Endpoint | Status | Permission | Query |
|---|---|---|---|---|
| D1 | `GET /dashboard/summary` | S | `dashboard.read` | `from`, `to`, `facility_id`, `category_id` |
| D2 | `GET /reports/equipment-status` | S | `report.read` | `from`, `to`, `facility_id`, `status`, `category_id` |
| D3 | `GET /reports/downtime` | S | `report.read` | `from`, `to`, `facility_id`, `status` |
| D4 | `GET /reports/pm-compliance` | S | `report.read` | `from`, `to`, `facility_id` |
| D5 | `GET /reports/aspak-export` | S (≤5,000 rows) | `report.export` | `facility_id`, `region_id` |
| D6 | `POST /exports` | P | `report.export` | `{ "report": "...", "format": "csv\|pdf", "filters": {...} }` |
| D7 | `GET /exports/{id}` | P | `report.export` | — |

### D1–D4 Read contract

- **Validation:** `from` and `to` required as dates; `to >= from`; range ≤ 366 days; `facility_id` must be inside the caller's scope; unknown filters rejected.
- **Success:** `200` with `data.metrics[]`, each carrying `key`, `value`, `unit`, `denominator`, `period`, and `available`.
- **Unavailable metrics:** return `available: false` with `reason`. Utilization (OD-04) and national coverage (OD-03) are never returned as a number. No zero-filled chart.
- **Errors:** `400 VALIDATION_ERROR`, `403 FORBIDDEN`.
- **Audit:** none for reads.
- **Acceptance:** a Facility Admin sees own-facility data only; Dinas sees jurisdiction only; an empty dataset returns `available: true` with `value: null` and an explicit empty marker, not a fabricated zero.

### D5 `GET /reports/aspak-export`

- **Success:** `200` with `Content-Type: text/csv` is **not** used; the envelope carries `{ "row_count": 812, "download_url": "https://...", "expires_at": "..." }` because all responses use the JSON envelope.
- **Limit:** up to 5,000 rows inline. Above 5,000 the endpoint returns `422 BUSINESS_RULE_VIOLATION` with `details.code = EXPORT_TOO_LARGE` and the client must use D6.
- **Audit:** `EXPORT_REQUESTED` and `EXPORT_COMPLETED`.
- **Acceptance:** the CSV columns match the approved ASPAK template; unavailable values are empty, not invented.

### D6 `POST /exports` — **Proposed**

- **Body:** report key, format, filters.
- **Success:** `202` with `job_id` and `status`.
- **Blocker:** no export job store exists. `file_attachments.entity_type` has no `EXPORT`; the queue message type is not implemented. OD-11 covers the durable store. Until it closes, only D5 is implementable.

## 10.E Distribution and Delivery Receipt

Module: PRD N.5. Permissions: `distribution.read`, `distribution.create`, `distribution.update`, `distribution.receipt.confirm`.

| # | Endpoint | Status | Permission | Body / query |
|---|---|---|---|---|
| E1 | `GET /distributions` | S | `distribution.read` | `facility_id`, `status`, `from`, `to`, `q` (batch code / resi), `sort` (`dispatch_date`, `created_at`), pagination |
| E2 | `POST /distributions` | S | `distribution.create` | batch + `equipment_ids` below |
| E3 | `GET /distributions/{id}` | S | `distribution.read` | batch, destination facility, equipment items, receipt details |
| E4 | `PATCH /distributions/{id}` | S | `distribution.update` | `carrier`, `estimated_delivery_date`, `resi_number`; `If-Match` required; `ON_DELIVERY` only |
| E5 | `POST /distributions/{id}/items` | P | `distribution.update` | `equipment_ids`; not in Phase 4C-01 |
| E6 | `DELETE /distributions/{id}/items/{item_id}` | P | `distribution.update` | `ON_DELIVERY` only; not in Phase 4C-01 |
| E7a | `POST /distributions/{id}/receipt-file` | S | `distribution.receipt.confirm` | multipart field `file`, PDF/JPEG/PNG, 1 byte–5 MiB |
| E7b | `POST /distributions/{id}/receipt` | S | `distribution.receipt.confirm` | `actual_delivery_date`, `receiver_name`, `receiver_jabatan`, `receiver_phone`, optional `receiver_email` / `receiver_notes`, registered `receipt_file_id` |
| E7c | `GET /distributions/{id}/receipt/download` | S | `distribution.read` | no body; returns a 5-minute signed download URL |

No `PUT /distributions/{id}/status` is exposed. Dispatch occurs when E2 commits, and `SELESAI` is reachable only through E7b. This prevents callers from bypassing receipt validation.

### E2 `POST /distributions`

- **Headers:** CSRF; `Idempotency-Key` required.
- **Body:** `{ "batch_code", "resi_number", "carrier", "facility_id", "dispatch_date", "estimated_delivery_date", "equipment_ids": [] }`.
- **Validation:** Platform Admin only; active destination facility; 1–100 unique equipment UUIDs; `batch_code` and `resi_number` required; dispatch date may not be in the future; ETA may not precede dispatch; every equipment item must be `PENDING_DELIVERY` and either unassigned or already allocated to the selected destination. Equipment rows are locked before the eligibility check.
- **Transaction:** one database RPC creates the distribution and items, then advances each equipment item `PENDING_DELIVERY → ON_DELIVERY` with `reference_type = 'DISTRIBUTION'` and the new batch ID. Batch, items, status history and audit rows commit or roll back together. Authenticated direct DML on `distributions` and `distribution_items` is revoked.
- **Success:** `201` + `Location` + created distribution.
- **Errors:** `409 DUPLICATE_RECORD`, `422 BUSINESS_RULE_VIOLATION` (facility/date/equipment eligibility), `403 FORBIDDEN`.
- **Audit:** one `CREATE` row for the distribution and one per inserted item; equipment transition trigger writes one `STATUS_CHANGE` row per equipment item. These are the actual audit rows, not manually duplicated API events.
- **Notifications:** dispatch notification fan-out is deferred to Phase 4E / OD-09. E2 does not claim that an email or in-app notification has been sent.

### E4 `PATCH /distributions/{id}`

- **Headers:** CSRF; `If-Match` required.
- **Validation:** active Platform Admin; batch must still be `ON_DELIVERY`; the ETag must match `updated_at`. Only resi, carrier and estimated delivery date can change. Receipt/status fields, batch code, destination and item identities are not accepted.
- **Concurrency:** a guarded database RPC locks the batch and compares `updated_at` before updating. Stale writes return `409 CONFLICT`.

### E7a `POST /distributions/{id}/receipt-file`

- **Headers:** CSRF; `Idempotency-Key` required.
- **Body:** one multipart file field named `file`.
- **Validation:** caller holds `distribution.receipt.confirm` and can read the target batch; batch is `ON_DELIVERY`; filename is sanitized; the declared extension, content type and file signature must agree; only PDF/JPEG/PNG are accepted; maximum file size is 5 MiB.
- **Storage:** the server creates a non-upsert signed upload capability and immediately uploads the validated bytes through the caller-scoped Storage client. The capability is never returned to the browser or persisted in idempotency state. The object path is server-generated as `DISTRIBUTION/{distribution_id}/{random-id}-{filename}`. The metadata row is then inserted through the caller JWT and RLS; metadata registration requires a real object owned by the same Auth identity. There is no public bucket.
- **Success:** `201` + safe file metadata and `Location`. The response and idempotency record contain no signed URL/token.
- **Uncertain result:** an object uploaded without a confirmed metadata commit is not silently re-uploaded under a new key. The existing idempotency key is retained for reconciliation; no automatic object deletion is claimed because OD-08 retention/legal-hold policy remains open.

### E7b `POST /distributions/{id}/receipt`

- **Headers:** CSRF; `Idempotency-Key` required; optional `If-Match`.
- **Body:** `{ "actual_delivery_date", "receiver_name", "receiver_jabatan", "receiver_phone", "receiver_email", "receiver_notes", "receipt_file_id" }`.
- **Validation:** active destination Facility Admin or active Platform Admin; distribution is `ON_DELIVERY`; `actual_delivery_date >= dispatch_date`; receiver name, position, phone, date and registered file are required; optional email must be valid. The file must belong to this distribution, be uploaded by the acting user, be registered in `distribution-receipts`, and be a PDF/JPEG/PNG no larger than 5 MiB.
- **Transaction:** one guarded RPC validates the actor, current distribution state, optional ETag and registered Storage object, then sets receiver details, receipt object path and batch status `SELESAI`. The receipt trigger advances every item `ON_DELIVERY → DELIVERED` and assigns the destination `facility_id`; a count mismatch aborts the entire transaction. Equipment status history includes the distribution reference.
- **Success:** `200` + distribution with `status: "SELESAI"` and the registered `receipt_object_path`; returns an ETag.
- **Errors:** `400 VALIDATION_ERROR`, `403 FORBIDDEN`, `404 NOT_FOUND` (missing or outside scope), `409 INVALID_TRANSITION` (already confirmed), `409 CONFLICT` (stale version), `422 BUSINESS_RULE_VIOLATION` (receiver, date, evidence or lifecycle checks).
- **Audit:** one `STATUS_CHANGE` row for the distribution; one `STATUS_CHANGE` row per equipment transition; one `CREATE` row for the registered receipt attachment. No duplicate manually generated audit rows.
- **Acceptance:** a Facility Admin cannot create a batch or confirm a different facility's receipt; a receipt without registered evidence is rejected; repeated confirmation cannot advance equipment twice; all status, facility assignment, history and audit changes commit atomically.

### E7c `GET /distributions/{id}/receipt/download`

- **Validation:** the caller must have `distribution.read`; both the distribution and its registered receipt metadata must be visible under caller-JWT/RLS. Missing/out-of-scope evidence returns `404`.
- **Success:** `200` with `download_url`, `expires_in_seconds: 300`, filename, MIME type and size. The bucket remains private and the signed URL is not persisted.
## 10.F Functional Testing (Uji Fungsi)

Module: PRD N.6. Permissions: `test.read`, `test.record`, `test.verify`.

| # | Endpoint | Status | Permission | Body / query |
|---|---|---|---|---|
| F1 | `GET /functional-tests` | S | `test.read` | `equipment_id`, `facility_id`, `test_result`, `verified`, `sort` (`created_at`) |
| F2 | `POST /functional-tests` | S | `test.record` | attempt fields below |
| F3 | `GET /functional-tests/{id}` | S | `test.read` | includes equipment summary |
| F4 | `PATCH /functional-tests/{id}/installation` | S | `test.record` | `installation_result`, `actual_installation_date`, `installation_doc_file_id`, `notes` |
| F5 | `PATCH /functional-tests/{id}/result` | S | `test.record` | `test_result`, `actual_test_date`, `test_doc_file_id`, `notes` |
| F6 | `POST /functional-tests/{id}/verify` | S | `test.verify` | none |

### F2 `POST /functional-tests`

- **Headers:** CSRF; `Idempotency-Key` **required**.
- **Body:** `{ "equipment_id", "facility_id", "target_installation_date", "target_test_date", "technician_id" }`.
- **Validation:** equipment exists and its facility equals `facility_id`; actor is an assigned Field Engineer or Platform Admin; no other unverified attempt for the equipment; `reference_code` is server-generated in the form `UF-<YYYYMMDD>-<seq>` and rejected if supplied.
- **Success:** `201` + `Location`.
- **Errors:** `422 BUSINESS_RULE_VIOLATION`, `403 FORBIDDEN` (unassigned facility), `409 DUPLICATE_RECORD`.
- **Audit:** one `CREATE` on `functional_tests` and one on `file_attachments`; `FUNCTIONAL_TEST_CREATED` and `FILE_UPLOAD` label them.
- **Acceptance:** a failed attempt is kept; a retry creates a new row; attempt history shows every try.

### F4 / F5

- **Storage dependency:** no bucket maps to `entity_type = UJI_FUNGSI`, so installation and test documents cannot be uploaded until OD-13 closes. The endpoints are contract-complete but **not implementable** with document evidence yet.
- **Validation:** installation document required before a result (PRD N.6); result required; a `GAGAL` result requires `notes`; a verified attempt rejects every change (trigger `stamp_functional_test_verification`); `installation_result` and `test_result` accept only `LULUS`, `GAGAL`, `PENDING`.
- **Success:** `200` + attempt + `ETag`.
- **Errors:** `409 CONFLICT` (`..._VERIFIED_IMMUTABLE`), `400 VALIDATION_ERROR`, `422 BUSINESS_RULE_VIOLATION`.
- **Audit:** `UPDATE` on `functional_tests`; `FUNCTIONAL_TEST_RESULT_RECORDED` labels that row.
- **Side effects:** none automatic; lifecycle advancement is a separate equipment transition.

### F6 `POST /functional-tests/{id}/verify`

- **Validation:** actor is Platform Admin; `test_result = 'LULUS'`; not already verified; sets `verified_by` and `verified_at` server-side.
- **Success:** `200` + attempt.
- **Errors:** `422 BUSINESS_RULE_VIOLATION` (`VERIFY_REQUIRES_LULUS`), `409 CONFLICT` (already verified), `403 FORBIDDEN`.
- **Audit:** `UPDATE` on `functional_tests`; `FUNCTIONAL_TEST_VERIFIED` labels that row.
- **Acceptance:** verification cannot be revoked; the verified row rejects later edits; the lifecycle gate for `TRAINING` now passes.

## 10.G Training (Pelatihan)

Module: PRD N.7. Permissions: `training.read`, `training.schedule`, `training.record`, `training.verify`.

| # | Endpoint | Status | Permission | Body / query |
|---|---|---|---|---|
| G1 | `GET /trainings` | S | `training.read` | `equipment_id`, `facility_id`, `status`, `sort` (`scheduled_date`, `created_at`) |
| G2 | `POST /trainings` | S | `training.schedule` | `equipment_id`, `facility_id`, `trainer_name`, `scheduled_date` |
| G3 | `GET /trainings/{id}` | S | `training.read` | — |
| G4 | `PATCH /trainings/{id}` | S | `training.schedule` | `trainer_name`, `scheduled_date` while not `LULUS`/`GAGAL` |
| G5 | `PATCH /trainings/{id}/outcome` | S | `training.record` | `status`, `actual_date`, `training_doc_file_id`, `notes` |
| G6 | `POST /trainings/{id}/verify` | S | `training.verify` | none |

- **G2 validation:** equipment has a verified `LULUS` functional test (PRD N.7), which is the rule that blocks training before testing; `scheduled_date` not in the past for a new schedule; actor is an assigned Field Engineer or Platform Admin.
- **G5 validation:** `status` in `MENUNGGU_JADWAL`, `TERJADWAL`, `LULUS`, `GAGAL`, `BELUM_DILAKSANAKAN`; `LULUS`/`GAGAL` require `actual_date` (constraint `trainings_completion_required`); `GAGAL` requires `notes`; a verified row rejects every change (trigger `stamp_training_verification`).
- **Success:** `200/201` + training; `ETag`.
- **Errors:** `422 BUSINESS_RULE_VIOLATION` (no verified test), `409 CONFLICT` (verified immutable), `400 VALIDATION_ERROR`.
- **Audit:** `CREATE`/`UPDATE`/`STATUS_CHANGE` rows on `trainings`; the three names label them.
- **Acceptance:** training before a verified test is impossible; retraining preserves the failed record; a failed training keeps the equipment out of handover.

## 10.H Handover (Serah Terima)

Module: PRD N.8. Permissions: `handover.read`, `handover.manage`, `handover.complete`.

| # | Endpoint | Status | Permission | Body |
|---|---|---|---|---|
| H1 | `GET /handovers` | S | `handover.read` | query: `facility_id`, `status` |
| H2 | `POST /handovers` | S | `handover.manage` | `equipment_id`, `facility_id` |
| H3 | `GET /handovers/{id}` | S | `handover.read` | — |
| H4 | `PATCH /handovers/{id}` | S | `handover.manage` | `sttb_file_id`, `basto_file_id`, `ba_aspak_file_id` |
| H5 | `POST /handovers/{id}/complete` | S | `handover.complete` | `verified_by` is server-set; `completed_at` server-set |

- **H2 validation:** passing training exists; one handover per equipment (`handovers.equipment_id` unique); actor is Platform Admin. Creating the row does not change equipment status.
- **H4 validation:** documents are registered files of entity type `HANDOVER`, bucket `handover-docs`, PDF only, ≤5 MB; paths are written server-side from file metadata; a client-supplied path is rejected.
- **H5 validation:** all three object paths present; `verified_by` set by the service from the session; status `PENDING`.
- **Success:** `200` + handover with `status: "SELESAI"` and `completed_at`.
- **Errors:** `422 BUSINESS_RULE_VIOLATION` (`HANDOVER_DOCUMENTS_REQUIRED`, `HANDOVER_VERIFIER_REQUIRED`), `409 INVALID_TRANSITION`, `409 DUPLICATE_RECORD`.
- **Audit:** trigger rows on `handovers` (`CREATE`, `UPDATE`, `STATUS_CHANGE`) and on `equipment` (`STATUS_CHANGE` at activation). `HANDOVER_*` and `EQUIPMENT_ACTIVATED` are labels for those rows.
- **Side effects (trigger `apply_handover_completion`):** if equipment is in `HANDOVER`, it becomes `ACTIVE` and `aspak_registered = true` in the same transaction. No separate activation endpoint exists, because a second activation call would be a no-op or a false claim.
- **Acceptance:** completion without one of the three documents is rejected; a second handover for the same equipment is rejected; activation appears once in `equipment_status_history`.

## 10.I Fault Tickets (Laporan Kendala)

Module: PRD N.9. Permissions: `ticket.read`, `ticket.create`, `ticket.message`, `ticket.progress`, `ticket.resolve`.

| # | Endpoint | Status | Permission | Body / query |
|---|---|---|---|---|
| I1 | `GET /fault-tickets` | S | `ticket.read` | `facility_id`, `equipment_id`, `status`, `fault_type`, `assigned_to`, `sla_breached`, `q` (ticket number), `sort` (`created_at`, `sla_deadline`) |
| I2 | `POST /fault-tickets` | S | `ticket.create` | ticket fields below |
| I3 | `GET /fault-tickets/{id}` | S | `ticket.read` | includes equipment, facility, downtime summary |
| I4 | `GET /fault-tickets/{id}/messages` | S | `ticket.read` | chronological, paginated |
| I5 | `POST /fault-tickets/{id}/messages` | S | `ticket.message` | `{ "message", "attachment_file_id" }` |
| I6 | `POST /fault-tickets/{id}/follow-up` | S | `ticket.progress` | `{ "follow_up_action", "follow_up_note", "assigned_to" }` |
| I7 | `POST /fault-tickets/{id}/resolve` | S | `ticket.resolve` | `{ "ba_penyelesaian_file_id", "follow_up_note" }` |

### I2 `POST /fault-tickets`

- **Headers:** CSRF; `Idempotency-Key` **required** (offline replay depends on it).
- **Body:** `{ "equipment_id", "facility_id", "fault_type", "description", "admin_name", "admin_phone" }`.
- **Validation:** `fault_type` in `HARDWARE`, `SOFTWARE`, `POWER_BATTERY`, `OTHER`; description 10–2,000 chars; `admin_name` and `admin_phone` required; equipment's facility must equal `facility_id` (trigger `TICKET_EQUIPMENT_FACILITY_MISMATCH`); the caller must access the facility; evidence is uploaded after ticket creation; it is required before progress when `fault_type = 'OTHER'`; `ticket_number`, `status`, `sla_deadline`, `reported_by` are server-owned.
- **Success:** `201` + `Location` + ticket. `sla_deadline` defaults to `created_at + 24 hours` from the column default.
- **Errors:** `400 VALIDATION_ERROR`, `403 FORBIDDEN`, `409 DUPLICATE_RECORD`.
- **Audit:** one `CREATE` on `fault_tickets`; evidence upload creates one `file_attachments` row with `FILE_UPLOAD`.
- **Side effects:** notification fan-out is deferred to Phase 4E; no notification is claimed by this endpoint.
- **Acceptance:** a ticket for another facility's equipment is rejected; a client-supplied `status` is rejected; replay with the same key returns the same ticket, not a second one.

### I5 `POST /fault-tickets/{id}/messages`

- **Validation:** actor can view the ticket; message 1–4,000 chars; attachment optional and must be a registered `TICKET`/`evidence` file for the same ticket; sender set from the session; a Facility Admin may message only own-facility tickets; a Field Engineer has no `ticket.message` permission in v1.
- **Success:** `201` + message.
- **Errors:** `403 FORBIDDEN`, `404 NOT_FOUND`, `400 VALIDATION_ERROR`.
- **Audit:** one `CREATE` on `ticket_messages`; `TICKET_MESSAGE_POSTED` labels that row.
- **Side effects:** notification fan-out is deferred to Phase 4E; no message notification is claimed by this endpoint.
- **Acceptance:** thread is chronological; no endpoint updates or deletes a message.

### I6 `POST /fault-tickets/{id}/follow-up`

- **Validation:** actor is Platform Admin; status is `PENDING`; `follow_up_action` in `SERVICE`, `RETURN`, `DISKUSI` (trigger `TICKET_FOLLOWUP_REQUIRED`); `assigned_to`, if present, is an active user.
- **Success:** `200` + ticket with `status: "ON_PROGRESS"` and `responded_at`.
- **Errors:** `409 INVALID_TRANSITION`, `422 BUSINESS_RULE_VIOLATION`, `403 FORBIDDEN`.
- **Audit:** `STATUS_CHANGE` on `fault_tickets`; `TICKET_FOLLOWUP_ASSIGNED` labels that row.
- **Side effects (triggers):** `open_ticket_downtime` inserts one `downtime_records` row (`ON_PROGRESS`) and sets equipment `ACTIVE → DOWNTIME`. Duplicate active downtime is suppressed by the partial unique index. SLA escalation jobs remain deferred until OD-06 runtime ownership is approved.
- **Acceptance:** progress without a follow-up action is rejected; OTHER requires registered evidence; two tickets for the same equipment produce one active downtime; notifications are deferred to Phase 4E.

### I7 `POST /fault-tickets/{id}/resolve`

- **Validation:** actor is Platform Admin; status is `ON_PROGRESS`; a registered `ba_penyelesaian_file_id` of entity type `TICKET`/bucket `service-reports` is required (trigger `TICKET_CLOSURE_REQUIRES_BA_PENYELESAIAN`).
- **Success:** `200` + ticket with `status: "SELESAI"` and `resolved_at`.
- **Errors:** `422 BUSINESS_RULE_VIOLATION`, `409 INVALID_TRANSITION`.
- **Audit:** `STATUS_CHANGE` on `fault_tickets` and on `downtime_records` from the trigger; `TICKET_RESOLVED` and `DOWNTIME_RESOLVED` label those rows.
- **Side effects (trigger `close_ticket_downtime`):** downtime becomes `RESOLVED` with `resolve_date` and `resolved_hours` only when no other pending/on-progress ticket remains; equipment returns to `ACTIVE` only when no open downtime remains. Notification fan-out is deferred to Phase 4E.
- **Acceptance:** resolution without BA is rejected; reopen is impossible in v1; the second ticket does not close downtime early.

## 10.J Downtime Monitoring

Module: PRD N.10. Permission: `downtime.read`. **Read-only by construction:** `authenticated` has `SELECT` only; there is no insert, update, or delete policy.

| # | Endpoint | Status | Permission | Query |
|---|---|---|---|---|
| J1 | `GET /downtime` | S | `downtime.read` | `facility_id`, `equipment_id`, `status`, `from`, `to` |
| J2 | `GET /downtime/{id}` | S | `downtime.read` | — |

- **Success:** `200`; `resolved_hours` is the authoritative duration, not a client computation.
- **Errors:** baseline only.
- **Audit:** none from the API; the ticket triggers write the `downtime_records` rows. `DOWNTIME_OPENED` and `DOWNTIME_RESOLVED` label those rows.
- **Acceptance:** no endpoint can create, edit, or close downtime directly; an overlapping second ticket does not create a second row.

## 10.K Preventive Maintenance (PM)

Module: PRD N.11. Permissions: `pm.read`, `pm.complete`.

| # | Endpoint | Status | Permission | Body / query |
|---|---|---|---|---|
| K1 | `GET /maintenance-schedules` | S | `pm.read` | `facility_id`, `equipment_id`, `status`, `due_before`, `overdue`, `sort` (`due_date`), pagination |
| K2 | `GET /maintenance-schedules/{id}` | S | `pm.read` | — |
| K3 | `POST /maintenance-schedules/{id}/completion` | S | `pm.complete` | `actual_date`, `proof_file_id`, `checklist`, `notes` |

No create, delete or defer endpoint is exposed: schedules are generated by seed (first cycle) and by the PM trigger (successors). Deferral semantics and approval rules remain open under OD-18. Authenticated direct INSERT/UPDATE/DELETE on `maintenance_schedules` is revoked. The only application write path is the guarded completion RPC. A partial unique index permits only one open PM cycle per equipment.

### K3 `POST /maintenance-schedules/{id}/completion`

- **Headers:** CSRF; `Idempotency-Key` **required**.
- **Body:**
  ```json
  {
    "actual_date": "2026-12-15",
    "proof_file_id": "b2000000-0000-0000-0000-000000000001",
    "checklist": [
      { "key": "visual", "label": "Visual inspection", "result": "PASS" },
      { "key": "power", "label": "Power and safety check", "result": "FLAGGED", "notes": "Connector housing requires replacement." }
    ],
    "notes": "Maintenance completed; flagged connector requires follow-up."
  }
  ```
- **Checklist contract:** 1–100 items; each item has a unique `key`, `label`, and `result` (`PASS`, `FLAGGED`, `NOT_APPLICABLE`). `notes` is required for every `FLAGGED` item. Item labels are entered from the facility-approved SOP; no unapproved equipment-specific technical template is invented by the application.
- **Validation:** status `BELUM_SELESAI`; `actual_date` required, not future and not before the previous completion; registered proof file of entity type `PM`, bucket `pm-proofs`, uploaded by the caller and backed by the caller-owned Storage object; PDF/JPEG/PNG, max 5 MiB; equipment must be `ACTIVE` or `UNDER_MAINTENANCE`; schedule counter must equal equipment maintenance counter + 1.
- **Success:** `200` with safe `completed` and `next_schedule` DTOs. The response includes `proof_file_id`, never a Storage object path.
- **Errors:** `400 VALIDATION_ERROR`; `403 FORBIDDEN` (role/facility scope); `404 NOT_FOUND`; `409 CONFLICT` (idempotency payload conflict or stale state); `409 INVALID_TRANSITION` (already `SELESAI`); `422 BUSINESS_RULE_VIOLATION` (equipment state, counter, proof ownership or previous-date rule); `503 DEPENDENCY_UNAVAILABLE`.
- **Audit:** `STATUS_CHANGE` on the completed schedule; `CREATE` on the successor; `STATUS_CHANGE` on equipment when `UNDER_MAINTENANCE → ACTIVE`, otherwise the maintenance counter/date update is `UPDATE`. No unsupported `PM_COMPLETED` or `PM_SCHEDULE_GENERATED` enum labels are invented.
- **Side effects (trigger `complete_pm_cycle`):** increments `equipment.maintenance_counter`, stamps `last_maintenance_at` from `actual_date` in Asia/Jakarta, returns equipment to `ACTIVE` if it was `UNDER_MAINTENANCE`, and inserts the successor with `counter + 1` and `due_date = actual_date + category interval` (default 180). The operation is atomic; failed proof, checklist, lifecycle or successor checks roll back the completion.
- **Acceptance:** completing twice does not create two successors; counter increases by one; a completion without registered caller-owned proof or a valid checklist is rejected; direct table DML is denied.

## 10.L Notifications

Module: PRD N.12. Permissions: `notification.read`, `notification.update`. Scope: `own` only. In-app event fan-out is synchronous and persisted by database triggers; no email or WebSocket delivery is claimed.

| # | Endpoint | Status | Permission | Body / query |
|---|---|---|---|---|
| L1 | `GET /notifications` | S | `notification.read` | `is_read`, `type`, `page`, `page_size` |
| L2 | `PATCH /notifications/{id}` | S | `notification.update` | `{ "is_read": true }` only |
| L3 | `POST /notifications/read-all` | S | `notification.update` | none |
| L4 | `PUT /notification-preferences` | D | — | No preference table exists |

- **L1:** returns caller-owned rows only, ordered by `created_at DESC, id DESC`; default page size 25, maximum 100; returns `meta.pagination` and the caller's total `meta.unread_count`; sets `Cache-Control: private, no-store`; `dedupe_key` is never exposed.
- **L2:** another user's id returns `404`; only `is_read: true` is accepted; a repeated request is a no-op; the database guard rejects content changes and any transition back to unread.
- **L3:** marks every unread own row and returns `204`.
- **Implemented event fan-out:** `ticket.created`, `ticket.responded`, `ticket.resolved`, `delivery.arrived`, `handover.completed`, and `pm.completed`. Recipients follow PRD F.1 role/facility/jurisdiction rules.
- **Deferred:** `sla.breached` and `pm.due_soon` require OD-06 scheduler/runtime ownership; email requires OD-09 provider/capacity approval; channel preferences remain L4 deferred.
- **Audit:** none (AUDIT.md §3.3). The notification row is the persisted event record; read-state changes do not create separate audit rows.
- **Acceptance:** one row per recipient/event key; unread count equals the caller's unread rows; a second `PATCH` is a no-op; no other user's notification is readable or mutable.

## 10.M Files

Module: cross-cutting. Permission follows the owning entity. **No public bucket, no client-supplied object path, and no signed upload URL is exposed.**

| # | Endpoint | Status | Permission | Body / query |
|---|---|---|---|---|
| M1 | `POST /files` | S | Entity permission | multipart: `entity_type`, `entity_id`, `document_type`, `file` |
| M2 | `GET /files` | S | Entity read permission | `entity_type`, `entity_id` |
| M3 | `GET /files/{id}/download` | S | Entity read permission | — |
| M4 | `GET /files/{id}` | P | Entity scope | metadata-only endpoint not exposed separately |
| M5 | `DELETE /files/{id}` | P | `PLATFORM_ADMIN` | retention decision OD-08 |

### M1 `POST /files`

- **Headers:** CSRF; `Idempotency-Key` required.
- **Supported entity/document pairs:** `TICKET/TICKET_EVIDENCE` → private `evidence`; `TICKET/TICKET_MESSAGE` → private `evidence`; `TICKET/TICKET_BA_PENYELESAIAN` → private `service-reports`; `PM/PM_PROOF` → private `pm-proofs`.
- **Validation:** entity exists and is visible under caller-JWT/RLS; document type matches entity and current workflow status; permission is checked server-side; exactly one PDF/JPEG/PNG file; filename sanitised; extension, MIME and file signature agree; size 1 byte–5 MiB.
- **Storage:** the server generates the object path and unique filename, uploads through the caller-scoped Storage client, and registers metadata through caller-JWT/RLS. For `TICKET_EVIDENCE`, the same workflow then attaches the registered path to the ticket through a guarded RPC. Upload outcomes that cannot be confirmed are quarantined under the same idempotency key for reconciliation.
- **Success:** `201` with safe file metadata and `Location: /api/v1/files/{id}`. No upload capability or signed URL is returned.
- **Errors:** `400 VALIDATION_ERROR`, `403 FORBIDDEN`, `404 NOT_FOUND`, `409 CONFLICT/INVALID_TRANSITION`, `413 PAYLOAD_TOO_LARGE`, `415 UNSUPPORTED_MEDIA_TYPE`, `503 RECONCILIATION_REQUIRED`.
- **Audit:** one `CREATE` on `file_attachments`; no duplicate manual audit row.
- **Retention:** no automatic object deletion is claimed; OD-08 remains open.

### M2 `GET /files`

- **Query:** `entity_type` and `entity_id` are required. Current read scope is implemented for `TICKET` and `PM`.
- **Validation:** caller holds `ticket.read` or `pm.read`; RLS enforces entity scope.
- **Success:** `200` with safe metadata only; no signed URL.

### M3 `GET /files/{id}/download`

- **Validation:** metadata row is visible under caller-JWT/RLS; entity read permission is required.
- **Success:** `200` with `download_url`, `expires_in_seconds: 300`, filename, MIME type and size. The bucket remains private and the signed URL is not persisted.
- **Audit:** file-download daily aggregation remains deferred; this endpoint does not claim an audit aggregate.
## 10.N Audit

Module: PRD N.13. Application permissions: only super-admin receives `audit.read` and `audit.export`. Database RLS independently permits ordinary PLATFORM_ADMIN and KEMENKES to read only their own `auth` events plus approved shared reference-data rows (`regions`,`equipment_categories`,`roles`); all other roles have no direct audit-log read. Export is super-admin-only.

| # | Endpoint | Status | Permission | Query / body |
|---|---|---|---|---|
| N1 | `GET /audit-events` | S | `audit.read` | `from`, `to`, `actor_id`, `role`, `facility_id`, `table_name`, `record_id`, `action`, `request_id` |
| N2 | `GET /audit-events/{id}` | S | `audit.read` | — |
| N3 | `POST /audit-exports` | P | `audit.export` | `{ "filters": {...} }` |

- **N1 validation:** date range required and ≤366 days; filters validated; pagination 25/100; cursor above 10,000 rows.
- **N1 success:** `200`; before/after values are redacted for password, token, key, and free-text note fields before serialisation.
- **N1 errors:** `400 VALIDATION_ERROR`, `403 FORBIDDEN`.
- **N1 audit:** none; reading the audit log is not itself audited in v1. `AUDIT_EXPORTED` exists for exports.
- **N2 success:** `200` with a redacted diff.
- **N3 blocker:** same durable export store gap as D6 (OD-11). Row cap 50,000; asynchronous above 5,000.
- **Acceptance:** only super-admin receives the application viewer permission; direct database RLS limits ordinary PLATFORM_ADMIN/KEMENKES to own auth events and approved shared reference rows; an `UPDATE` or `DELETE` on `audit_log` is rejected by the database, not by the API.

## 10.O Reference Data and Configuration

Module: PRD N.14. Permissions: `reference.read`, `facility.manage`, `category.manage`, `config.manage`.

| # | Endpoint | Status | Permission | Body / query |
|---|---|---|---|---|
| O1 | `GET /regions` | S | `reference.read` | `province_code`, `city_code`, `q` |
| O2 | `GET /facilities` | S | `reference.read` | `region_id`, `facility_type`, `is_active`, `q`, `sort` (`name`, `facility_code`), `ids` (up to 100 UUIDs) |
| O3 | `GET /facilities/{id}` | S | `reference.read` | — |
| O4 | `POST /facilities` | S | `facility.manage` | facility fields |
| O5 | `PATCH /facilities/{id}` | S | `facility.manage` | `name`, `address`, `phone`, `email`, `aspak_code`, `facility_type`, `region_id`, `is_active` |
| O6 | `GET /equipment-categories` | S | `reference.read` | — |
| O7 | `POST /equipment-categories` | S | `category.manage` | `category_name`, `description`, `maintenance_interval_days`, `default_maintenance_type` |
| O8 | `PATCH /equipment-categories/{id}` | S | `category.manage` | same, partial |
| O9 | `GET /roles` | S | `reference.read` | — |
| O10 | `PUT /settings` | D | `config.manage` | No settings table exists |

- **O1, O2, O3, and O6 implemented:** These endpoints require reference.read and query with the caller's session JWT, never the service role. Region and category RLS expose reference rows to active users; facility RLS limits results to the caller's permitted facilities. No geography completeness is implied (OD-03).
- **O1 response:** paginated rows with `id`, `province_name`, `province_code`, `city_name`, `city_code`, `district_name`, `district_code`. Filters `province_code` and `city_code` require 2 and 4 digits respectively; `q` searches province and city names. Order is `province_name`, then `id`, ascending.
- **O2 response:** paginated rows include id, facility code, name, facility type, region ID, active status, and nullable linked region name/code fields. Region ID must be a UUID; facility type uses the O4 enum; active is true or false. Search covers name and facility code. Sort defaults to name; name and facility code support ascending/descending order with ID ascending as tie-breaker.
- **O2 selected-ID lookup:** optional `ids` accepts a comma-separated list of 1–100 unique UUIDs and applies an `id IN (...)` filter using the same caller-JWT/RLS query. It is intended to restore labels for previously selected facilities when a paginated picker moves to another page. It does not bypass facility RLS, grant access, or permit inactive facilities to be newly assigned.
- **O3 response:** one facility row includes its identity/code/type, region ID, address and contact fields, ASPAK code, active status, timestamps, and linked region summary. The path ID must be a UUID. A row hidden by facility RLS and a nonexistent row both return 404 NOT_FOUND; database dependency errors return 503.
- **O6 response:** paginated rows include id, category name, description, maintenance interval in days, and default maintenance type. Optional q searches category name and description. Page defaults to 1 and page size defaults to 25 (maximum 100); results are ordered by category name then ID, ascending.
- **O1/O2/O6 query rules:** `page` defaults to 1 (maximum 1,000,000); `page_size` defaults to 25 (maximum 100). `q` is trimmed and must contain 1–100 Unicode letters, numbers, spaces, `.`, `+`, or `-`. Unknown parameters, repeated values, and invalid filters return `400 VALIDATION_ERROR`. Database failures return `503 DEPENDENCY_UNAVAILABLE`.

- **O4 validation:** `facility_code` unique; `region_id` required and must exist; `facility_type` in `PUSKESMAS`, `RSUD`, `RSIA`, `RS_RUJUKAN`, `KLINIK`; `aspak_code` unique when present.
- **O5 validation:** deactivating a facility with active dependencies is rejected (`422 BUSINESS_RULE_VIOLATION`) until equipment and users are reassigned; no delete endpoint exists (`ON DELETE RESTRICT`).
- **O7 validation:** `category_name` unique; `maintenance_interval_days > 0`; `default_maintenance_type` defaults to `Overhaul`.
- **Audit:** trigger rows on `facilities` and `equipment_categories`; the PRD names label those rows.
- **Acceptance:** a duplicate code is rejected; a region change is audited; regions cannot be hand-edited through the API (import only, OD-03).

## 10.P Equipment

Module: PRD C (onboarding) and N.5. Permissions: equipment.read, equipment.create, equipment.update, equipment.status.transition.

| # | Endpoint | Status | Permission | Body / query |
|---|---|---|---|---|
| P1 | GET /equipment | S | equipment.read | facility_id, status, category_id, q, sort (serial_number, created_at, last_maintenance_at), page, page_size |
| P2 | POST /equipment | S | equipment.create | equipment fields |
| P3 | GET /equipment/{id} | S | equipment.read | includes five most recent status entries and total count |
| P4 | PATCH /equipment/{id} | S | equipment.update | product_name, manufacturer, manufacture_date, warranty_expiry, category_id, notes |
| P5 | POST /equipment/{id}/status | S | equipment.status.transition | { "to_status", "reason", "reference_type", "reference_id" } |
| P6 | GET /equipment/{id}/history | S | equipment.read | paginated equipment_status_history |
| P7 | GET /equipment/{id}/qr | D | equipment.read | QR PNG generation and signed URL pipeline is not implemented |
| P8 | POST /equipment/import | D | equipment.create | Bulk CSV/Excel needs a job store and a validation report format |

**Read security:** P1, P3 and P6 use the caller session JWT and RLS. The API returns the same 404 response for an absent record and a record hidden by RLS. P1 pagination defaults to 25 and is capped at 100; search is bounded to 100 characters and supports product name, product code and serial number. Sort accepts serial_number, created_at, or last_maintenance_at, optionally prefixed with -.

### P2 POST /equipment

- **Headers:** CSRF; Idempotency-Key required.
- **Body:** product_code, serial_number, product_name, category_id, facility_id, manufacturer, manufacture_date, warranty_expiry and notes.
- **Validation:** product code (1–50), serial number (1–100), product name (1–200), category UUID required; optional facility UUID, manufacturer (≤100), notes (≤5,000), ISO calendar dates; warranty cannot precede manufacture; serial is unique.
- **Server-owned:** status always starts PENDING_DELIVERY; maintenance_counter, qr_code_object_path, last_maintenance_at, aspak_registered and timestamps cannot be supplied.
- **Success:** 201 + Location; repeat of the same key and payload replays the original safe response.
- **Errors:** 409 DUPLICATE_RECORD, 409 CONFLICT, 409 IN_PROGRESS, 409 RECONCILIATION_REQUIRED, 400 VALIDATION_ERROR, 422 BUSINESS_RULE_VIOLATION, 403 FORBIDDEN.
- **Audit:** one CREATE row from the equipment database audit trigger. Do not write a second API audit row.

### P4 PATCH /equipment/{id}

- **Headers:** CSRF; If-Match with the current strong ETag is required.
- **Allowed fields:** product_name, manufacturer, manufacture_date, warranty_expiry, category_id, notes. Unknown fields are rejected. Product code, serial number, facility assignment and status are not editable here.
- **Success:** 200 + updated equipment + new ETag.
- **Errors:** 400 VALIDATION_ERROR, 403 FORBIDDEN, 404 NOT_FOUND, 409 CONFLICT, 422 BUSINESS_RULE_VIOLATION.
- **Concurrency:** compare-and-swap on updated_at; a concurrent update cannot be silently overwritten.

### P5 POST /equipment/{id}/status

- **Headers:** CSRF; If-Match with current equipment ETag is required.
- **Body:** to_status, reason, reference_type and reference_id. Reference fields are both optional, but must be supplied together.
- **Allowed reference types:** DISTRIBUTION, FUNCTIONAL_TEST, TRAINING, HANDOVER, PM, TICKET. When supplied, the referenced record must exist and belong to the equipment.
- **Validation:** only edges in validate_equipment_transition succeed; reason required for UNDER_MAINTENANCE and DECOMMISSIONED; lifecycle gates apply (FUNCTIONAL_TEST needs LULUS, TRAINING needs verified LULUS, HANDOVER needs passed training, ACTIVE from HANDOVER needs completed handover and its three documents).
- **Success:** 200 + equipment + ETag.
- **Errors:** 400 VALIDATION_ERROR, 403 FORBIDDEN, 404 NOT_FOUND, 409 CONFLICT, 409 INVALID_TRANSITION, 422 BUSINESS_RULE_VIOLATION, 503 DEPENDENCY_UNAVAILABLE.
- **Audit/history:** the caller-JWT database RPC performs the ETag compare-and-swap and status update in one transaction. The existing trigger writes one STATUS_CHANGE audit row and exactly one append-only equipment_status_history row. Reference metadata is carried transaction-locally into that trigger. No service-role write or API-side duplicate is used.

### P7 GET /equipment/{id}/qr

Deferred. The private qr-codes bucket exists, but QR generation, integrity validation, signed download and generation-once behavior are not implemented. Do not expose an endpoint that returns a fabricated or empty URL.

## 10.Q Internal Jobs

Module: cross-cutting. Auth: no user session; see §12. **Status: P** for all four until OD-06 names a runtime owner. These routes are not publicly routable and return `404` without a valid job token.

| # | Endpoint | Status | Job | Idempotency key |
|---|---|---|---|---|
| Q1 | `POST /internal/jobs/sla-scan` | P | SLA breach scan | `sla:{ticket_id}:{deadline}` |
| Q2 | `POST /internal/jobs/pm-due` | P | PM due and overdue scan | `pm-due:{schedule_id}:{due_date}` |
| Q3 | `POST /internal/jobs/notifications` | P | Notification fan-out | `notify:{event_id}:{user_id}` |
| Q4 | `POST /internal/jobs/exports` | P | Export generation | `export:{request_id}` |

Each returns `202` with `{ "job_id", "status": "QUEUED" }`, writes `SYSTEM_JOB_EXECUTION`, and never accepts a user cookie or CSRF token.

# 11. File Lifecycle

This is the only permitted flow. It is derived from ARCHITECTURE §7 and `20261207091200_storage_buckets.sql`.

```
authorize → validate → upload → register → audit → authorize download → signed URL
```

| Step | Rule |
|---|---|
| 1. Authorize | Caller must hold the write permission for the owning entity and pass the entity scope predicate |
| 2. Validate | MIME in the allowed list; size ≤5 MB (application) and ≤10 MB (bucket); name sanitised; entity type maps to exactly one bucket |
| 3. Upload | Signed upload URL valid 60 s, scoped to one object path. The object lands in a private bucket |
| 4. Register | `file_attachments` row with bucket, object_path, name, MIME, size, checksum, entity, version |
| 5. Audit | One `CREATE` on `file_attachments`; `FILE_UPLOAD` is its logical label, not a second row |
| 6. Download | Re-check entity scope, then issue a 3600 s signed URL |
| 7. Sensitive download audit | `FILE_DOWNLOAD` aggregated daily per file and user |

| Bucket | Entity type | Allowed MIME (application) | Max |
|---|---|---|---|
| `evidence` | `TICKET` | PDF, JPEG, PNG | 5 MB |
| `pm-proofs` | `PM` | PDF, JPEG, PNG | 5 MB |
| `handover-docs` | `HANDOVER` | PDF | 5 MB |
| `training-docs` | `TRAINING` | PDF, JPEG, PNG | 5 MB |
| `service-reports` | `TICKET` | PDF, JPEG, PNG | 5 MB |
| `qr-codes` | `EQUIPMENT` | PNG (SVG blocked by metadata constraint) | 1 MB |

`file_attachments.mime_type` also allows `application/msword` and `application/vnd.openxmlformats-officedocument.wordprocessingml.document`, but no bucket allows either. The API accepts PDF, JPEG, and PNG only, which is the usable intersection.

Two entity types are allowed by `file_attachments` but have **no bucket**: `DISTRIBUTION` (delivery receipt evidence) and `UJI_FUNGSI` (installation and test documents). `storage_bucket_type_ok` returns false for both, so uploads are refused. Distribution receipt (E7) and functional-test evidence (F4, F5) therefore cannot be implemented until a bucket and policy exist. **OD-13 design (proposed, not applied):** add private buckets `distribution-receipts` and `uji-fungsi-docs` (PDF/JPEG/PNG, 10 MB bucket ceiling; 5 MB app limit), map them in `storage_bucket_type_ok`, and tighten `file_attachments_update` so identity columns cannot be retargeted.

Hard rules:

1. Buckets are private. There is no public URL, ever.
2. Clients send metadata, never `object_path` for attachment fields. The server derives the path. M2 accepts the path only because it echoes the value the server issued in M1, and it must match the intent.
3. Signed URLs are generated at read time and never stored.
4. A rejected file never reaches Storage.
5. A file cannot be attached to an entity the caller cannot access.

# 12. Internal Jobs

Jobs are not user endpoints. They run from Cloudflare Cron or Queue, never from a browser.

| Job | Trigger | Auth mechanism | Idempotency key | Audit |
|---|---|---|---|---|
| SLA scan | Cron every 15 min | Worker binding; no public route | `sla:{ticket_id}:{deadline}` | `SLA_BREACH_DETECTED`, `SYSTEM_JOB_EXECUTION` |
| PM due/overdue | Cron daily 23:00 UTC | Same | `pm-due:{schedule_id}:{due_date}` | `PM_OVERDUE`, `SYSTEM_JOB_EXECUTION` |
| Notification fan-out | Queue event | Same | `notify:{event_id}:{user_id}` | `NOTIFICATION_SENT`, `NOTIFICATION_FAILED` |
| Export generation | Queue event | Same | `export:{request_id}` | `EXPORT_COMPLETED`, `EXPORT_FAILED` |

If a job must be invoked over HTTP (for example a manual replay), the route is `POST /internal/jobs/{job}` and requires all of:

1. A network path that is not publicly routable (Worker-to-Worker binding or Cloudflare Access).
2. `X-IHSS-Job-Token`: HMAC-SHA256 of `{job}:{timestamp}:{nonce}` with the worker secret, compared in constant time.
3. `X-IHSS-Job-Timestamp` within 300 seconds of server time; a replayed nonce is rejected.
4. A body naming the job, the target ids, and the deterministic key.
5. `actor_type = SYSTEM`, `user_id = null`, and a stable `job_id` in `after_data`.

No user session or CSRF token is accepted on `/internal`. A request without a valid token returns `404 NOT_FOUND`, not `401`, so the route is not discoverable. Job ownership and deployment are unresolved (OD-06); the contract is defined, the runtime does not exist.

# 13. RBAC Matrix

Roles are fixed: `FACILITY_ADMIN`, `FIELD_ENGINEER`, `PLATFORM_ADMIN`, `DINAS_KESEHATAN`, `KEMENKES`. `PLATFORM_ADMIN` plus `users.is_super_admin` is the protected super-admin subset (ADR 0009). It is not a sixth role.

| Group | Facility Admin | Field Engineer | Platform Admin | Dinas Kesehatan | Kemenkes |
|---|---|---|---|---|---|
| A Auth and session | own | own | own | own | own |
| B Users | — | — | read/write | — | — |
| C Guidance | read (deferred) | read (deferred) | manage (deferred) | read (deferred) | read (deferred) |
| D Dashboard/reports | own facility; export | assigned; no export | national; export | jurisdiction; export | national; export |
| E Distribution | own facility; confirm receipt | read assigned | national; create/update | read jurisdiction | read national |
| F Functional tests | read own | record assigned | record/verify national | read jurisdiction | read national |
| G Training | read own | schedule/record assigned | schedule/record/verify | read jurisdiction | read national |
| H Handover | read own | read assigned | manage/complete | read jurisdiction | read national |
| I Fault tickets | create/read/message own | — | read/progress/resolve | read jurisdiction | read national |
| J Downtime | read own | read assigned | read national | read jurisdiction | read national |
| K PM | read/complete own | read/complete assigned | read/complete national | read jurisdiction | read national |
| L Notifications | own | own | own | own | own |
| M Files | entity scope | entity scope | all | read entity scope | read national |
| N Audit | — | — | read/export | — | read only |
| O Reference | read | read | read/manage | read | read |
| P Equipment | read own | read assigned | create/update/transition | read jurisdiction | read national |

Every row above is a consequence of a permission key in PRD §P. A role holding `*.read` never gains `*.update`, `*.verify`, `*.resolve`, or `*.complete`. Route middleware blocks the page; the service checks the key and scope; RLS enforces rows; Storage enforces object scope. UI visibility is not a boundary.

Super-admin additions, and only these:

- `PUT /users/{id}/role` may grant or revoke `PLATFORM_ADMIN`.
- `SUPER_ADMIN_GRANTED` can be written.
- MFA is mandatory.

All other Platform Admin permissions are identical. No endpoint may be gated on `is_super_admin` for data access.

# 14. Worked Examples

All examples use real column names and real enum labels. No example is an executed response.

Examples are abridged where a field is not the subject of the example. A real response carries every documented column, with `null` for an empty nullable value.

## 14.1 Login success

Request:

```http
POST /api/v1/auth/login
Content-Type: application/json
Accept-Language: id
```

```json
{
  "identifier": "santi.puskesmas1",
  "password": "correct-horse-battery"
}
```

Response `200`:

```json
{
  "success": true,
  "data": {
    "user": {
      "id": "3f0c2f8e-6d4a-4b0e-9a0f-3c0d6f6a1b22",
      "username": "santi.puskesmas1",
      "full_name": "Santi Rahayu",
      "role_id": "4a8b2c1d-5e6f-4a7b-8c9d-0e1f2a3b4c5d",
      "role_name": "FACILITY_ADMIN",
      "facility_id": "b7f0d2c2-9a1e-4a6e-8b2f-1f6d0f6e2a11",
      "region_id": "a1d4e8b0-3c2f-4f5a-9d7e-2b8c0a1f4e33",
      "is_super_admin": false
    },
    "permissions": ["auth.session", "equipment.read", "ticket.create"],
    "mfa_required": false
  },
  "meta": {
    "request_id": "11111111-1111-4111-8111-111111111111",
    "timestamp": "2026-12-08T09:30:00.000Z"
  }
}
```

`Set-Cookie: ihss_access=...; HttpOnly; Secure; SameSite=Lax; Path=/; Max-Age=3600`.

## 14.2 Create fault ticket — request

```http
POST /api/v1/fault-tickets
Content-Type: application/json
X-CSRF-Token: 8f2c...
Idempotency-Key: 9b1d4c2e-7a3f-4d6b-9c1e-5a2f8b3d7c40
```

```json
{
  "equipment_id": "c2a1f5d0-7b3e-4c9a-8e2d-6f1a0b3c4d55",
  "facility_id": "b7f0d2c2-9a1e-4a6e-8b2f-1f6d0f6e2a11",
  "fault_type": "HARDWARE",
  "description": "Layar tidak menyala saat perangkat dihidupkan. Indikator daya tetap merah.",
  "admin_name": "Santi Rahayu",
  "admin_phone": "081234567890",
  "evidence_file_id": "e9c7b1a2-4d5f-4e6a-9b8c-0d1e2f3a4b5c"
}
```

Response `201`:

```json
{
  "success": true,
  "data": {
    "id": "6f1c8b2a-0d3e-4a7b-9c5d-2e8f1a0b3c44",
    "ticket_number": "#20261208001",
    "equipment_id": "c2a1f5d0-7b3e-4c9a-8e2d-6f1a0b3c4d55",
    "facility_id": "b7f0d2c2-9a1e-4a6e-8b2f-1f6d0f6e2a11",
    "reported_by": "3f0c2f8e-6d4a-4b0e-9a0f-3c0d6f6a1b22",
    "fault_type": "HARDWARE",
    "description": "Layar tidak menyala saat perangkat dihidupkan. Indikator daya tetap merah.",
    "admin_name": "Santi Rahayu",
    "admin_phone": "081234567890",
    "evidence_object_path": "TICKET/6f1c8b2a-0d3e-4a7b-9c5d-2e8f1a0b3c44/e9c7b1a2-4d5f-4e6a-9b8c-0d1e2f3a4b5c-bukti.pdf",
    "status": "PENDING",
    "follow_up_action": null,
    "follow_up_note": null,
    "ba_penyelesaian_object_path": null,
    "assigned_to": null,
    "sla_deadline": "2026-12-09T09:30:00.000Z",
    "responded_at": null,
    "resolved_at": null,
    "created_at": "2026-12-08T09:30:00.000Z",
    "updated_at": "2026-12-08T09:30:00.000Z"
  },
  "meta": {
    "request_id": "11111111-1111-4111-8111-111111111111",
    "timestamp": "2026-12-08T09:30:00.000Z"
  }
}
```

## 14.3 Ticket follow-up — request and response

```http
POST /api/v1/fault-tickets/6f1c8b2a-0d3e-4a7b-9c5d-2e8f1a0b3c44/follow-up
```

```json
{
  "follow_up_action": "SERVICE",
  "follow_up_note": "Teknisi dijadwalkan ke lokasi.",
  "assigned_to": "8a4b1c2d-3e4f-5a6b-7c8d-9e0f1a2b3c4d"
}
```

Response `200`:

```json
{
  "success": true,
  "data": {
    "id": "6f1c8b2a-0d3e-4a7b-9c5d-2e8f1a0b3c44",
    "status": "ON_PROGRESS",
    "follow_up_action": "SERVICE",
    "responded_at": "2026-12-08T10:05:00.000Z",
    "downtime": {
      "record_code": "2026120001",
      "status": "ON_PROGRESS"
    }
  },
  "meta": {
    "request_id": "22222222-2222-4222-8222-222222222222",
    "timestamp": "2026-12-08T10:05:00.000Z"
  }
}
```

## 14.4 Validation error

```json
{
  "success": false,
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "Data yang dikirim tidak valid.",
    "details": [
      { "field": "description", "code": "TOO_SHORT", "message": "Deskripsi minimal 10 karakter." },
      { "field": "evidence_file_id", "code": "REQUIRED", "message": "Bukti wajib untuk jenis gangguan OTHER." }
    ]
  },
  "meta": {
    "request_id": "33333333-3333-4333-8333-333333333333",
    "timestamp": "2026-12-08T10:06:00.000Z"
  }
}
```

## 14.5 Invalid lifecycle transition

```json
{
  "success": false,
  "error": {
    "code": "INVALID_TRANSITION",
    "message": "Perubahan status tidak diizinkan.",
    "details": [
      { "field": "to_status", "code": "INVALID_EDGE", "message": "DELIVERED tidak dapat langsung menjadi ACTIVE." }
    ]
  },
  "meta": {
    "request_id": "44444444-4444-4444-8444-444444444444",
    "timestamp": "2026-12-08T10:07:00.000Z"
  }
}
```

## 14.6 PM completion — response with successor

```json
{
  "success": true,
  "data": {
    "completed": {
      "id": "d1a2b3c4-5e6f-4a7b-8c9d-0e1f2a3b4c5d",
      "status": "SELESAI",
      "counter": 2,
      "actual_date": "2026-12-15"
    },
    "next_schedule": {
      "id": "f2b3c4d5-6e7f-4a8b-9c0d-1e2f3a4b5c6d",
      "due_date": "2027-06-13",
      "counter": 3,
      "status": "BELUM_SELESAI",
      "maintenance_type": "Overhaul"
    }
  },
  "meta": {
    "request_id": "55555555-5555-4555-8555-555555555555",
    "timestamp": "2026-12-15T08:00:00.000Z"
  }
}
```

# 15. Reconciliation

| # | Conflict | Resolution | Authority |
|---|---|---|---|
| R-01 | PRD §K shows `POST /auth/login` returning a JWT and `Authorization: Bearer` on every request | Session cookies only; no JWT in any body; `Authorization` is not accepted for users in v1 | §3, ADR 0004 |
| R-02 | PRD §K envelope `{ success, data, error?: string }` | Canonical success/error envelopes with `meta.request_id` | §5, `Implementation.md` §4 |
| R-03 | PRD §K uses Indonesian paths (`/laporan-kendala`, `/uji-fungsi`, `/pelatihan`, `/serah-terima`) | English resource paths aligned to table names (`/fault-tickets`, `/functional-tests`, `/trainings`, `/handovers`) | §10 |
| R-04 | PRD §K `PATCH /distributions/:id/receipt` | `POST /distributions/{id}/receipt` as a command, not a partial resource update | §10.E |
| R-05 | PRD §L sends `evidence_object_path` and `proof_document_url` containing signed URLs | Clients send `*_file_id`; the server derives paths and never accepts or stores a signed URL | §11 |
| R-06 | PRD §L uses `equipment_id: "eq_IHSS-MP-001234"` and `ticket_id: "tk_20260113_001"` | Both are UUIDs; human codes are display-only | §2 |
| R-07 | PRD §L returns `equipment.product_name` and `facility.name` inline | Detail and create responses return foreign keys; `include` or a nested summary is explicit per endpoint and is not implicit | §9, §10 |
| R-08 | PRD §K exposes `POST /uploads` returning a signed URL | Two-step intent + registration; the upload URL is short-lived and path-scoped | §10.M, §11 |
| R-09 | PRD N.8 lists activation as a separate step after handover completion | Completion sets equipment `ACTIVE` in the same trigger transaction; no activation endpoint exists | §10.H |
| R-10 | PRD §K exposes `PATCH /equipment/:id/status` for Field Engineers "maintenance only, if policy allows" | v1 allows Platform Admin only; the permission matrix marks Field Engineer as no | §10.P, PRD §P |
| R-11 | PRD §K exposes `POST /preventive-maintenance/:id/checklist` | `POST /maintenance-schedules/{id}/completion`; no create endpoint | §10.K |
| R-12 | `Implementation.md` §4 owns the API contract and duplicates envelopes/errors | This document owns the wire contract; `Implementation.md` §4 becomes a pointer | §1 |
| R-13 | ARCHITECTURE §2.3 sends `Bearer JWT`; §2.10 says every audit row carries `request_id`; §11 repeats it | Diagrams and text corrected to cookie session and to the documented audit gap | ARCHITECTURE edits |
| R-14 | `docs/DOCUMENTATION.md` and `README.md` have no API entry | Added | navigation edits |
| R-15 | PRD N.3 guidance has no table, no `GUIDANCE` entity type, no MP4 MIME | Module deferred; recorded as OD-12 | §10.C, §16 |
| R-16 | `qr-codes` bucket allows SVG; `file_attachments.mime_type` does not | API serves PNG only; SVG would violate the metadata constraint | §10.P, §11 |
| R-17 | PRD N.4 requires asynchronous exports above 5,000 rows; no export store exists | Inline export capped at 5,000; asynchronous path proposed and blocked by OD-11 | §10.D, §16 |
| R-18 | The former `Implementation.md` §4.7 promised 24-hour idempotency replay; durable reservation/replay storage is now present but not yet integrated into business endpoints | Phase 4A-01 supplies the private store and service-only RPCs; endpoint-level replay remains unimplemented | §8.1, §16 |
| R-19 | PRD N.1 allows login by facility code; `facility_code` is not unique per user | Username or email only; facility-code login deferred | §3.2, §16 |
| R-20 | AUDIT.md lists `LOGIN_FAILURE`, `EXPORT`, role events; `audit_action` enum has no such labels | Events are written with the closest `audit_action` plus `table_name`; the catalogue stays authoritative | AUDIT.md §9.2 |
| R-21 | The former `Implementation.md` §4.8 listed `Authorization: Bearer` as a request header | Header table marks it as not used for user sessions in v1 | §4, `Implementation.md` edit |
| R-22 | `DISTRIBUTION` and `UJI_FUNGSI` file types require separate lifecycle handlers | Distribution receipt evidence is implemented in Phase 4C-01; functional-test evidence remains deferred to Phase 4C-02 | §10.E, §16 |
| R-23 | `file_attachments` allows DOC/DOCX; every bucket allows PDF/JPEG/PNG only | API accepts the usable intersection: PDF, JPEG, PNG | §11 |

# 16. Dependencies and Unresolved Items

These are recorded, not silently chosen.

| Ref | Item | Effect on the API | Needs |
|---|---|---|---|
| OD-01 | Remote schema divergence | No deploy target; contract cannot be exercised against the remote project | Reset or new project decision |
| OD-02 | Region `ap-northeast-1` | Deployment blocked; no API behaviour change | Residency decision |
| OD-03 | BPS dataset | `GET /regions` returns whatever is seeded; no completeness claim | Approved snapshot |
| OD-04 | Utilization source | `GET /dashboard/summary` returns `available: false` for utilization | Named source |
| OD-06 | Job ownership | §12 has no runtime; SLA and PM jobs do not run | Deployed queue/cron owner |
| OD-07 | Forced password change | A1 returns `mfa_required` but there is no `password_change_required` flag in `users`; the server-side guard is unbuilt | Approved flow |
| OD-08 | File retention | M5 delete stays **Proposed**; no purge job | Retention schedule |
| OD-09 | Email volume | Notification fan-out is contract-only | Provider decision |
| OD-11 | Durable API state store for idempotency keys and export/job state | Idempotency foundation implemented; export/job state and runtime cleanup remain open | §8.1 replay foundation delivered; endpoint integration and export/job state still required |
| OD-12 | **New:** Guidance hub persistence and media types | Blocks all of §10.C | Schema and MIME decision |
| OD-13 | Bucket design and mapping exist in repository migrations; hosted migration application is not authorized by this implementation task | Distribution receipts are implemented and CI-tested in Phase 4C-01; functional-test upload remains deferred | Private `distribution-receipts` and `uji-fungsi-docs` buckets; exact bucket/entity mapping; caller-owned object verification; application-level 5 MiB receipt limit; no remote mutation |
| — | Facility-code login | No unique mapping from facility to user | Product decision |
| — | Personal access tokens for scripts | `Authorization` is unused for users | Future decision |
| — | `settings` table | O10 deferred | Schema decision |
| — | Notification channel preferences | L4 deferred | Schema decision |
| — | Bulk equipment import | P8 deferred | Job store and error-report format |
| — | `users.first_login_password_change` (or equivalent) | Forced change cannot be enforced server-side | OD-07 resolution |

# 17. Contract Checks

`docs/openapi.yaml` is **not** created in this cycle. The contract is not fully settled: OD-11 (endpoint-level idempotency integration and export/job state), OD-12 (Guidance persistence and media), OD-13 (missing `DISTRIBUTION`/`UJI_FUNGSI` buckets), unresolved RLS/request-correlation gaps, and no app route implementation mean a generated spec would encode guesses. Unresolved items are listed in §16. No runtime dependency was added.

Run before merging a change to this document or to the API code.

| Check | Method | Expected |
|---|---|---|
| Every endpoint has a status | `grep -c` per group against the catalogue | No unmarked endpoint |
| Every `S` endpoint has a permission key | Table review | Permission exists in PRD §P verbatim |
| Every enum value in this document exists in `20261207090000_enums.sql` | `grep` each literal | No invented label |
| Every field in an example exists in its table migration | Manual + `grep` | No invented column |
| Envelope shape | Every success example has `success`, `data`, `meta.request_id`, `meta.timestamp` | No bare body |
| Error shape | Every error example has one `error.code`, localised `message`, `meta` | No `errors[]` array |
| No token in a body, URL, or log | Text scan for `Bearer`, `access_token`, `jwt` | Only the explicit prohibition in §3 |
| No signed URL persisted | Text scan for `storage/v1/object/sign` in request bodies | None |
| No public bucket | Text scan for `public: true` | None |
| Permission vocabulary | Compare §10 with PRD §P | Exact match |
| Mermaid fences in linked docs | Fence-parity scan | Balanced |
| Relative links | Link scan | Zero broken |
| Trigger-to-code mapping | Compare §6.2 with `RAISE EXCEPTION` prefixes | Every prefix mapped |


## 18. Phase 4C-02 commissioning and handover endpoints

All mutations require the session CSRF headers and an `Idempotency-Key`. They use the canonical response envelope and caller session. The database RPC remains the authority for role, scope, lifecycle and evidence checks.

| Method | Endpoint | Permission | Purpose |
|---|---|---|---|
| GET | `/api/v1/commissioning/equipment-options?stage=test\|training\|handover` | `equipment.read` | Scoped equipment choices for each commissioning stage |
| GET | `/api/v1/functional-tests` | `test.read` | Scoped, paginated test attempts and equipment summary |
| POST | `/api/v1/functional-tests` | `test.record` | Append a test attempt with checklist and outcome |
| POST | `/api/v1/functional-tests/{id}/verify` | `test.verify` | Verify the latest LULUS attempt after evidence registration |
| GET | `/api/v1/trainings` | `training.read` | Scoped training sessions, participants and attendance |
| POST | `/api/v1/trainings` | `training.schedule` | Schedule a training session and participant roster |
| POST | `/api/v1/trainings/{id}/record` | `training.record` | Record outcome, participant attendance and evidence path |
| POST | `/api/v1/trainings/{id}/verify` | `training.verify` | Verify the latest LULUS session with complete attendance and evidence |
| GET | `/api/v1/handovers` | `handover.read` | Scoped handover directory |
| POST | `/api/v1/handovers` | `handover.manage` | Open a handover after commissioning gates pass |
| POST | `/api/v1/handovers/{id}/complete` | `handover.complete` | Register STTB, BASTO and BA ASPAK paths and atomically activate equipment |
| POST | `/api/v1/commissioning-files` | Entity-specific write permission | Upload private PDF/JPEG/PNG evidence, maximum 5 MiB |
| GET | `/api/v1/commissioning-files/{id}` | Entity-specific read permission | Issue a five-minute private signed download URL |

Functional-test checklist entries use `{key,label,result}`, where result is `PASS`, `FAIL` or `NA`. Training participants use `{name,role?}`; attendance uses `{name,attended}` and must cover every participant exactly once. Handover uploads additionally require a `document_type` field of `STTB`, `BASTO` or `BA_ASPAK`; the server prefixes the registered filename and completion checks that each path matches its required type. Evidence object paths are server-generated and are accepted only when matching a registered `file_attachments` row with the exact entity, bucket and object path.

The workflow retains every functional-test and training attempt. Only the latest attempt can be verified; a later failed or pending attempt invalidates an older pass for lifecycle progression. Handover completion validates the latest verified pass, complete training attendance, registered evidence and all three mandatory handover documents in one database transaction.
