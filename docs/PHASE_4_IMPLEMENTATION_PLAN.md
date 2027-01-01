# Phase 4 Implementation Plan

**Status:** Active implementation plan for dev and isolated staging. Staging-only Supabase migrations, Auth/Storage operations, Cloudflare Worker deployments and staging secrets are authorized under the project owner's standing authorization and must pass the staging validation gates. Production Supabase/Auth/Storage, production DNS, production secrets, and main remain out of scope.

## 1. Purpose and delivery principle

Phase 4 turns the verified engineering foundation into operational product workflows. It is deliberately workflow-first, AI-later. Predictive models and retrieval features need governed operational data, stable identifiers, clean event histories and approved source datasets. Implementing models before those foundations would create unreliable outputs.

The first delivery stream resumes the dependency order in docs/Implementation.md: super-admin bootstrap and user administration, then reference data, equipment and dependent workflows.

## 1.1 Current implementation status (2026-12-26)

- **4A-01 durable idempotency foundation:** merged to `main` in PR #43 after all six exact-head CI jobs passed. The private Postgres store, service-only claim/complete/reconciliation RPCs, server helper and unit/pgTAP coverage are accepted. User provisioning integrates the foundation; cleanup runtime and export/job state remain separate work.
- **4A-02 user read APIs:** merged to `main` in PR #44 after all six exact-head CI jobs passed. `GET /users`, `GET /users/{id}`, and `GET /users/me` use caller-JWT/RLS reads, safe DTOs, strict filters and pagination.
- **4A-03 profile updates:** merged to `main` in PR #48. Self/admin PATCH routes, column-level grants, RLS, strong ETag compare-and-swap, audit-trigger behavior and a self-service profile page passed exact-head CI and post-merge verification.
- **4A-04 user provisioning:** merged to `main` in PR #49. The durable Auth/Postgres invitation saga, reconciliation quarantine, server-side invite proof exchange into HttpOnly cookies, first-login activation and 22 pgTAP security assertions passed all six exact-head CI jobs. No Auth invitations have been sent by this implementation work.
- **4A-05 backend:** merged to `main` in PR #50 and included in the guarded administration API merge. Role assignment, complete scope replacement, deactivation/reactivation and audit-reason persistence run through database RPCs and API routes.
- **4A-06 administration console:** merged to `main` in PR #53 (merge commit `cfaf8ac3`) after all six exact-head CI gates passed. The Nuxt console provides the server-paginated user directory, invitation form with stable idempotency handling and role-specific scope, safe profile editing, guarded role/scope transitions with ETag conflict handling, deactivation/reactivation with mandatory reasons, and a read-only provisioning reconciliation view. Facility reference selection uses server-side search and pagination; prior selections are retained across pages and labels are restored through a bounded 100-ID lookup using the same caller-JWT/RLS policy. Region rows are traversed page by page without a fixed page cutoff. An uncertain invitation remains locked and directs the operator to reconciliation; the viewer does not invent retry or resolve mutations. The reconciliation view preserves existing records after failed refreshes and identifies offline/stale data.
- **4B-01 reference data read foundation:** merged to `main` in PR #54. Region/facility/category reads use caller-JWT/RLS; the detail route treats RLS-hidden and missing facilities identically. The bilingual read-only UI provides scoped lists, facility detail, pagination and applicable read-only UX states. OD-03 remains blocked; seeded regions are not a national BPS dataset.
- **4B-02 equipment registry:** merged to `main` in PR #55 after exact-head CI passed. The equipment registry provides scoped search/list/detail, controlled metadata edits, lifecycle transitions through guarded RPCs, and paginated status history. Direct caller writes to lifecycle-managed columns remain denied.
- **4C-01 distribution and delivery receipt:** merged to `main` in PR #56 (merge commit `42aa7cc3`). Dispatch batches, guarded shipment updates, private receipt upload/confirmation/download, lifecycle history and audit coverage are implemented. Post-merge CI succeeded.
- **4C-02 commissioning and handover:** merged to `main` in PR #57 (`ddb395a`). Guarded functional-test attempts, checklist capture, training participants/attendance, verification, private evidence, and atomic handover activation are implemented. Six exact-head CI gates passed, including 284 application tests and 313 pgTAP tests. Business-owner UAT for STTB/BASTO/BA ASPAK acceptance remains required; no hosted migration was performed.
- **4D-01 fault tickets and downtime:** merged to `main` in PR #58 (`911c928c`). Guarded ticket creation, evidence, messages, follow-up, resolution, read-only downtime monitoring, shared-downtime serialization and final-ticket reactivation are implemented. All six exact-head CI gates passed.
- **4D-02 preventive maintenance:** merged to `main` in PR #59 (merge commit `274c7bfd`). The workflow includes structured checklist capture, caller-owned private proof verification, guarded/idempotent completion, atomic successor-cycle creation, maintenance-counter/date updates and reactivation from `UNDER_MAINTENANCE`. Exact-head CI #402 passed all six gates: 49 Vitest files / 305 tests; PostgreSQL 17.6 clean-room reset, lint, 15 pgTAP files / 375 assertions, seed idempotency and schema contract; legacy security; clone guards/fixture; and Phase 3.3-D recovery readiness. Post-merge CI #403 passed all six gates on merge commit `274c7bf`. Offline browser queueing remains deferred under OD-17; schedule deferral remains open under OD-18; category-specific checklist templates require approved SOP content. Scheduled reminders remain blocked by OD-06.
- **4E-01 in-app notifications:** merged to `dev` in PR #61 (`a3cb35d`). It adds synchronous, deduplicated event fan-out for ticket create/respond/resolve, delivery receipt, handover completion and PM completion; own-row list/read/read-all APIs; a bilingual notification center and unread navigation count; one-way read-state enforcement and RLS/pgTAP coverage. SLA/PM due reminders remain blocked by OD-06; email remains blocked by OD-09; channel preferences and WebSocket/Realtime delivery are not claimed. See `PHASE_4E_01_IN_APP_NOTIFICATIONS.md`.
- **4E-02 operational dashboard foundation:** merged to `dev` in PR #65 (`61b43a2`). It provides caller-JWT/RLS-scoped record counts for equipment, PM, tickets, distributions, facilities and unread notifications, omitting sections outside the role permission matrix. It explicitly does not calculate service-utilization KPIs (OD-04). CSV/PDF exports and asynchronous job state remain gated by OD-11; email and scheduled reminders remain gated by OD-09/OD-06. See `PHASE_4E_02_OPERATIONAL_DASHBOARD.md`.
- **4F:** AI implementation remains gated by data quality, approved source datasets, KPI definitions, approved guidance corpus and evaluation. Do not invent BPS geography or operational performance labels.
- **Hosted environment boundary:** isolated staging Supabase/Auth/Storage and Cloudflare Worker operations are authorized when they use additive, reviewed migrations and are verified on staging. Production Supabase/Auth/Storage, production DNS, production secrets and main are never modified by this programme. No destructive staging reset, truncate or deletion is permitted without a verified backup and rollback path.

## 2. Workstreams and sequence

| Workstream | Scope | Dependencies | Exit evidence |
|---|---|---|---|
| **4A. Identity and user administration** | B1-B9 user list/detail/create/update/profile/role/scope/deactivate/reactivate; safe Auth invitation and profile linking; durable idempotency; admin UI | Phase 3 Auth/RBAC, ADR 0009, OD-11 store decision | API contract tests, service tests, pgTAP authorization/last-admin tests, idempotent replay tests, UAT workflow |
| **4B. Reference data and equipment registry** | Regions/facilities/categories reads; equipment registry, search, detail, create/update, QR identity and status history | 4A identity/scope; approved reference-data source | Positive/negative RLS tests, lifecycle-transition pgTAP, empty/loading/error/forbidden UI states |
| **4C. Equipment deployment workflows** | Distribution batches/receipt evidence; functional-test attempts/verification; training; handover with STTB/BASTO/BA ASPAK evidence | 4B equipment and approved Storage policies | End-to-end workflow from distribution to active equipment, evidence upload/download authorization, trigger/audit tests |
| **4D. Service and maintenance workflows** | Fault tickets/messages, downtime coupling, SLA rules/jobs, preventive maintenance/checklists/proofs and next-cycle generation | 4B equipment, 4A identity, OD-06 job runtime | Idempotent job execution, no duplicate downtime/PM cycles, role-scoped workflow tests |
| **4E. Notifications, dashboard and reporting** | 4E-01 implements synchronous in-app notification fan-out, own-row read APIs and bilingual notification center. Remaining: scheduled SLA/PM reminders, email, role-scoped KPIs, reports and CSV/PDF exports. | 4C/4D operational records; OD-06 scheduler; OD-09 email; OD-11 export/job state; OD-04 KPI sources | 4E-01 event-recipient/RLS/read-state tests; remaining KPI denominator tests, RLS aggregate isolation, export idempotency and audit trail |
| **4F. AI and decision support readiness** | Downtime anomaly detection, ASPAK compliance prediction, maintenance failure-risk scoring, spare-parts forecast and Panduan RAG chatbot | Stable operational data from 4B-4E; OD-03 BPS dataset; approved KPI definitions; approved corpus; OD-06 jobs; privacy/security review | Data-quality scorecard, baseline model evaluation, false-positive/false-negative analysis, human review and rollback, grounded RAG citations and access isolation |

## 3. Phase 4A execution order

The first implementation slice is user administration. It is split to avoid making an Auth account, app profile, role grant and scope assignment appear atomic when Supabase Auth and Postgres are separate service boundaries.

1. **4A-01: durable idempotency foundation.** Close the technical design for OD-11, define actor/method/route/key/request-hash scope, atomic reservation/replay/conflict semantics, retention and service-only database access. Add concurrency and retry tests before any create endpoint depends on it.
2. **4A-02: user read APIs.** Implement GET /users, GET /users/{id} and GET /users/me with explicit permission checks, RLS-backed caller reads, validated filters, pagination, and safe DTOs that never expose Auth secrets.
3. **4A-03: user profile updates.** Implement PATCH /users/{id} and PATCH /users/me with separate self/admin allowlists, identity/email synchronization policy, CSRF, audit and concurrency behavior.
4. **4A-04: safe user provisioning.** Implement POST /users with required idempotency, preflight uniqueness/role/scope validation, Auth invitation, a transactional profile/scope commit, and durable reconciliation quarantine for uncertain external outcomes. Do not blindly retry invitations or delete an Auth identity whose outcome is uncertain. Do not set passwords in app database rows.
5. **4A-05: role/scope administration.** Implement role and jurisdiction/assignment replacement through a single guarded service path; keep database triggers as a second line of defense; reason and audit evidence are mandatory.
6. **4A-06: deactivate/reactivate and admin UI.** Prevent self-deactivation and last-super-admin removal; verify access is denied immediately and recovery/reactivation is auditable.

## 4. Architecture and implementation rules

- Supabase Auth remains the identity/password provider. Do not introduce local password storage.
- Business reads/writes use the caller JWT and existing RLS by default. Service-role access is restricted to operations that require Auth Admin APIs or a documented compensating workflow.
- Route handlers validate inputs and call one service. Multi-step workflows live in services, not route files.
- Use the canonical response/error envelope and API contracts in docs/API.md.
- Mutations must be auditable once, with no duplicate manual row for an already-triggered row change.
- Use the repository-approved validation library at trust boundaries; do not add an unreviewed validation library.
- Database changes are forward migrations with pgTAP positive/negative tests; no editing applied migration history.
- The UI must include loading, empty, error, forbidden and validation states, and must not rely on hidden buttons as authorization.
- Every PR must preserve the six existing CI gates and pass on its exact head before merge.

## 5. Data and decision prerequisites

- OD-03: do not invent unofficial BPS geography as authoritative seed data.
- OD-04: do not calculate service-utilization KPIs without a named approved numerator/denominator source.
- OD-06: no scheduled SLA/PM/export job until runtime owner, scheduler, secret handling, alerting and runbook are settled.
- OD-17: no persistent offline PM completion queue until local data protection, encryption/key lifecycle, cache limits, expiry, logout cleanup and device-sharing policy are approved. Online PM completion is implemented; offline queued completion is not claimed.
- OD-18: no PM schedule deferral endpoint until allowed roles, permitted deferral window, mandatory reason/evidence, approval rules, maximum deferrals, audit mapping and successor-interval behavior are approved.
- OD-08: no automatic Storage deletion without an approved retention schedule and legal-hold handling.
- OD-09: no bulk email rollout until provider capacity, throttling, retries and deliverability are tested.
- OD-10: business acceptance requires scheduled UAT and named sign-off.
- OD-11: durable idempotency/export state must be implemented before create/replay or async export claims.
- OD-14/15/16: no hosted remediation, backup/restore or privileged operation without required owner approvals, real trust anchor and recovery objectives.

## 6. AI readiness gates

AI work is not the first Phase 4 deliverable. Before pilot:
- enough representative operational observations exist across facilities, equipment categories, lifecycle transitions and failure outcomes;
- data completeness, missingness, duplicate events, label quality and temporal leakage are measured;
- evaluation splits are time-based and stratified by facility/region where appropriate;
- a deterministic baseline exists before a learned model;
- predictions are calibrated and evaluated for false negatives, false positives and subgroup impact;
- humans retain the decision and there is a documented override/rollback path;
- RAG answers cite approved, versioned documents and enforce the caller's access scope;
- no patient/health-identifiable data is added without explicit data-protection approval.

AI pilot candidates should be sequenced as:
1. Downtime anomaly detection and ASPAK compliance signal (requires validated event/KPI sources).
2. Predictive maintenance failure-risk scoring and spare-parts forecasts (requires sufficient longitudinal repair/parts outcomes).
3. Panduan RAG assistant (requires approved corpus, versioning, citation and access-control model).

## 7. Definition of done for Phase 4

A workstream is done only when the API contract, UI workflow, server-side permission checks, RLS, database constraints/triggers, audit behavior, idempotency/concurrency behavior, bilingual UX states, automated tests and UAT evidence all agree. Passing build alone is not feature acceptance.
