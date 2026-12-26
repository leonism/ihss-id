# Open Decisions

Items here are tracked until closed by evidence or explicit approved deferral. Do not implement a workaround that silently chooses an answer. No remote Supabase project was modified during this review.

## Status summary

| ID | Decision | Status | Owner | Impact if unresolved | Evidence needed to close |
|---|---|---|---|---|---|
| OD-01 | Remote Supabase schema divergence (52 remote migrations/prototype schema vs 24 repo migrations) | **Confirmed direction; reconciliation designed, execution pending** | Engineering lead | No safe deployment target until reconciled | Project-owner confirmed: keep existing remote project (no deletion/replacement), app data disposable. Inventory complete; object matrix, security design, backup/restore plan, and migration inventory written; needs verified backup, clone rehearsal, explicit execution approval. |
| OD-02 | Data residency / project region (`ap-northeast-1` reported) | **Region approved by project owner; verify actual config** | Kemenkes + engineering lead | Wrong documented assumption if actual region differs | Verify and record actual configured region in target project; do not create replacement project. |
| OD-03 | Official BPS geography dataset | **Blocked; external data required** | Data owner | Facility/region reference data cannot be authoritative | Approved BPS release, checksum, version/date, owner sign-off, import validation report |
| OD-04 | Service-utilization measurement source | **Recommended defer (KPI) ; approval required** | Kemenkes programme owner | +15% utilization KPI unmeasurable | Named source, period, numerator/denominator, aggregation, missing-data rule |
| OD-05 | Realtime transport (Supabase Realtime) | **Recommended; validation required** | Architecture | Rework of live updates/notifications | Spike/proof in approved env: auth+RLS, reconnect, load, fallback |
| OD-06 | Background job ownership/runtime | **Recommended; owner required** | Platform/engineering owner | SLA/PM/notification/export jobs have no runtime owner | Deployed worker/queue/scheduler names, secrets, alerting, runbook owner |
| OD-07 | First-login forced password change | **Implemented in repository; UAT acceptance pending** | Product + security + engineering | User can bypass forced change if only frontend | Server-side identity guard, `is_first_login` state, password change route and regression/UAT evidence |
| OD-08 | Storage retention | **Blocked; compliance approval required** | Compliance/legal owner | Unbounded retention or unlawful purge risk | Retention schedule by document class, legal-hold rule, purge authority, audit/reporting |
| OD-09 | Email delivery capacity/provider | **Recommended; validation required** | Platform owner | Auth/notification email failure at scale | Verified quota/rate-limit docs or provider decision, volume estimate, retry policy |
| OD-10 | UAT schedule/participants/sign-off | **Blocked; external scheduling required** | Kemenkes UAT coordinator | UAT cannot start | Named participants, dates, environment, sign-off authority |
| OD-11 | Durable idempotency/export/job state store | **Idempotency foundation merged; endpoint integration, export/job state and cleanup runtime open** | Engineering lead | No endpoint-level replay or async export claim until integrated | PR #43 six-job CI accepted the private store and RPC foundation; each mutation must still add endpoint integration, replay/conflict tests, saga reconciliation and approved cleanup runtime |
| OD-12 | Guidance hub scope/persistence | **Recommended defer from v1; product approval required** | Product + engineering lead | Incomplete module blocks contract/implementation | Product decision: defer v1 or approve schema/media/versioning model |
| OD-13 | Storage coverage for `DISTRIBUTION` and `UJI_FUNGSI` evidence | **Canonical repository implementation complete; hosted application gated by OD-14** | Engineering lead | Legacy live project remains unchanged until approved reconciliation | Migration and clean-room Storage authorization tests pass; hosted application remains gated by backup, clone, owner approval and rollback evidence |
| OD-14 | Remote reconciliation and security-remediation strategy | **Recommended (Strategy A); approval required** | Engineering lead + security owner | Remote project cannot be safely migrated or hardened | Approve Strategy A, backup set, clone rehearsal evidence, and exact SQL; name rollback authority |
| OD-15 | Owner signing key, trusted public-key fingerprint, custody, rotation, and revocation process | **Open; live operations MANUAL_REQUIRED** | Project owner + security owner | A synthetic or substituted key could be mistaken for owner approval | Out-of-band verification of the real Ed25519 public key/fingerprint, custody and rotation procedure, compromise/revocation response, and protected distribution to operators |
| OD-16 | Recovery objectives and backup lifecycle (RPO, RTO, cadence, retention, rehearsal frequency) | **Open; no values assumed** | Product/data owner + engineering + security | Recovery capability and cost cannot be accepted or measured | Written RPO/RTO targets, backup frequency, retention/deletion/legal-hold rules, restore-test cadence, and named service owners |
| OD-17 | Offline preventive-maintenance queue: local storage protection, encryption/key lifecycle, cache limits, expiry, logout cleanup and shared-device policy | **Open; offline queue not implemented** | Product/data owner + security/privacy owner | PM checklists and proof documents could persist on a shared or unmanaged device; retries could create uncertain duplicate work | Approved device/data classification, at-rest protection and key lifecycle, maximum queue size/file size, TTL, logout/expiry cleanup, conflict/retry behavior and UAT on shared devices |
| OD-18 | Preventive-maintenance schedule deferral policy and workflow | **Open; no defer endpoint** | Equipment operations owner + product owner + technical/SOP owner | Rescheduling may affect safety, maintenance intervals, overdue reporting and the next recurring cycle | Allowed roles, acceptable deferral window, reason taxonomy and mandatory evidence, approval requirements, maximum deferrals, audit mapping and whether deferral shifts only the current due date or the recurring interval |

---

## Decision-by-decision closure

### OD-01 — Remote Supabase schema divergence

- **Existing problem.** Remote project observed at **52** applied migrations, 28 public tables, 2 views, 12 enums, 15 functions, 35 triggers, PG17, 22 Auth users, 1 private bucket/0 objects, legacy prototype objects (`distribution_logs`, `products`, etc.) and `audit.logs` partitioned into 24 children. Repo baseline is **23** migrations (`20261207090000`–`20261208015000`, 21 tables, 16 enums). `supabase/README.md` stale sequence was reconciled.
- **Implications.** Technical: migration-history drift, enum/type/table conflict, RLS/policy mismatch, non-deterministic deploy. Business: no trustworthy deployment target until reconciled.
- **Confirmed decision (project owner).** Use **existing remote Supabase project** as target. Existing application data is **disposable** within an approved scope. Project deletion **not permitted**. Replacement project **not required**.
- **Engineering treatment.** Controlled reconciliation on the existing project: inventory (complete) -> object-level reconciliation matrix (complete) -> security remediation design (complete) -> verified backup -> clone rehearsal -> explicit approval -> Strategy A (in-place additive then contract) -> verify. Do not migrate to a replacement project. Do not delete the project.
- **Required approval/evidence.** Verified encrypted backup with restore rehearsal, object/data mapping sign-off, clone test evidence, explicit execution approval, maintenance window, named rollback authority, Auth/Storage retention choices within the "app data disposable" scope.
- **Affected.** remote migration history, public/audit objects, Auth users/app profiles, Storage app objects (per manifest), `docs/SUPABASE_RESET_RUNBOOK.md`, `MIGRATION.md`, `IMPLEMENTATION_READINESS.md`.
- **Tasks.** Inventory remote (done); write reconciliation matrix, security design, backup plan, migration inventory (done); map values; back up and rehearse restore; obtain execution approval; reconcile; verify.
- **Acceptance.** Existing project retained; app schema matches 23 repo migrations; managed Supabase schemas intact; smoke/lint/tests pass on target.
- **Status.** Confirmed direction; reconciliation designed; execution pending (no destructive action taken).

### OD-02 — Data residency

- **Existing problem.** Docs previously mixed "approved region required" with reported `ap-northeast-1` (Tokyo).
- **Confirmed decision (project owner).** Hosting region is **approved**. Existing project is the target; no replacement project.
- **Engineering treatment.** Verify actual configured region in Supabase project metadata and record it in deployment docs. Do not block on creating different project. Do not claim Indonesia-residency/legal compliance beyond owner approval.
- **Required evidence.** Screenshot/API metadata of actual project region; record in readiness/runbook.
- **Affected.** `TECH_STACK.md`, `ARCHITECTURE.md`, `MIGRATION.md`, `SUPABASE_RESET_RUNBOOK.md`.
- **Acceptance.** Actual region documented; docs consistent; no replacement-project instruction.
- **Status.** Region approved by project owner; actual config verification pending.

### OD-03 — Official BPS geography dataset

- **Existing problem.** No authoritative BPS release artifact in repo; seeds contain UAT fixtures, not national geography.
- **Implications.** Technical: FK/validation for regions/facilities unreliable. Business: wrong jurisdiction mapping, wrong Dinas scope, reporting errors.
- **Options.** (A) Import official BPS release with manifest/checksum. (B) Defer national import; use approved pilot subset. (C) Manual curated list (not recommended).
- **Recommendation.** A for national rollout; B only for bounded pilot with explicit label.
- **Required approval/evidence.** BPS source file, release/version/date, checksum, columns/IDs (province_code/city_code/name/level), owner sign-off, row counts, duplicate/ref-integrity validation report.
- **Affected.** `regions` seed/import path, `facilities.region_id`, RLS jurisdiction checks, onboarding docs, `MIGRATION.md`.
- **Tasks.** Define import schema; build validator; load to staging; verify province/city uniqueness and hierarchy; sign-off.
- **Acceptance.** Imported rows match approved manifest checksum/count; no duplicate codes; sample provinces/cities verified; sign-off recorded.
- **Status.** Blocked; external data required.

### OD-04 — Service-utilization measurement

- **Existing problem.** ADR 0007 fixes formula direction but no approved source/period/denominator.
- **Implications.** Technical: dashboard can compute wrong KPI. Business: +15% target cannot be audited.
- **Options.** (A) Defer KPI display/calculation until source approved. (B) Implement with provisional source (risky). (C) Show "not available" with data-contract placeholder.
- **Recommendation.** A/C. Keep KPI deferred/unavailable until source contract approved; expose no numeric claim.
- **Required approval/evidence.** Named report/feed, measurement period, numerator/denominator, facility/national aggregation, update frequency, missing-data rule, owner.
- **Affected.** `PRD.md`, `API.md` dashboard summary (`utilization.available=false`), `IMPLEMENTATION_READINESS.md`, ADR 0007 references.
- **Tasks.** Approve data contract; add ingestion/aggregation design; add tests with fixture data; only then enable KPI.
- **Acceptance.** KPI shown only when source+period+denominator present; missing data returns unavailable, not zero.
- **Status.** Recommended defer; approval required.

### OD-05 — Realtime transport

- **Existing problem.** PRD says WebSocket; stack defaults to Supabase Realtime. No proof recorded.
- **Implications.** Technical: subscription auth/RLS/filtering/reconnect behavior may not fit. Business: stale dashboard/notifications.
- **Options.** (A) Supabase Realtime (Postgres changes/presence/broadcast as needed). (B) Custom WebSocket worker. (C) Polling fallback.
- **Recommendation.** A as primary candidate, with polling fallback for degraded/offline paths. Supabase Realtime aligns with existing stack and RLS model but must be proven.
- **Required approval/evidence.** Spike in approved env showing: JWT-authenticated subscription, RLS-filtered rows only, reconnect/backoff, notification/dashboard event latency, connection limits.
- **Affected.** `ARCHITECTURE.md`, `TECH_STACK.md`, notification/dashboard API design, frontend subscription layer.
- **Tasks.** Define channels/tables/events; run spike; document limits/fallback; add observability.
- **Acceptance.** Authorized user receives only scoped events; unauthorized subscription denied; reconnect restores stream; fallback poll works.
- **Status.** Recommended; validation required.

### OD-06 — Background job ownership

- **Existing problem.** SLA/PM/notification/export jobs defined in contract only; no runtime owner.
- **Implications.** Technical: no scheduler/queue/retry/idempotency runtime. Business: missed SLA breaches, PM reminders, notifications, exports.
- **Options.** (A) Cloudflare Workers Cron + Queues (aligns with edge stack) with DB idempotency keys/job rows. (B) Supabase scheduled functions/pg_cron + queue table. (C) Mixed (not recommended).
- **Recommendation.** A for HTTP/job orchestration, with durable DB job state for idempotency/audit (OD-11). Use one system: Cloudflare scheduled trigger enqueues work; Workers consume; DB stores job/run/idempotency state.
- **Required approval/evidence.** Worker/queue names, schedules, secrets, alerting owner, DLQ/retry policy, runbook.
- **Affected.** `ARCHITECTURE.md`, `API.md` §12, `MIGRATION.md` (job/idempotency tables), `IMPLEMENTATION_READINESS.md`, infra config.
- **Tasks.** Approve runtime; add job tables; implement idempotent handlers; add monitoring; document on-call owner.
- **Acceptance.** Duplicate delivery does not duplicate side effects; failed job retries with backoff; DLQ/alert visible; audit row `SYSTEM` written.
- **Status.** Recommended; owner/runtime approval required.

### OD-07 — First-login forced password change

- **Existing problem.** Supabase Auth can update password, but mandatory interception/bypass rules not enforced in schema/API.
- **Implications.** Technical: direct API calls bypass UI-only redirect. Business/security: compromised initial password remains usable.
- **Options.** (A) Add `users.must_change_password` (or equivalent state) + server middleware guard + restricted session scope. (B) Use Auth-only flag without app DB state (insufficient for app authorization). (C) Frontend-only redirect (reject).
- **Recommendation.** A. Server-side guard blocks all non-auth/password-change endpoints until password changed; frontend shows mandatory screen.
- **Required approval/evidence.** Approved UX, password policy, MFA interaction, recovery/logout rules, migration approval.
- **Affected.** `users` schema, auth middleware/API, `API.md`, `ERD.md`, `RLS_MATRIX.md`, `AUDIT.md`, tests.
- **Tasks.** Migration for state field; login response includes `password_change_required`; guard in server middleware; allow only session/read-self + password change endpoints; audit `PASSWORD_CHANGE`; tests.
- **Acceptance.** New/provisioned user cannot call business endpoints before change; direct API bypass returns 403/409 per contract; logout/recovery works; audit recorded.
- **Status.** Recommended; schema+implementation required.

### OD-08 — Storage retention

- **Existing problem.** No retention schedule or purge procedure.
- **Implications.** Technical: unbounded storage growth; deletion risks audit/legal evidence. Business/compliance: privacy and records-retention exposure.
- **Options.** (A) Approved retention schedule + legal hold + audited purge job. (B) Keep forever (cost/risk). (C) Manual ad hoc deletion (reject).
- **Recommendation.** A, but no automatic purge until compliance owner approves periods.
- **Required approval/evidence.** Retention period by class (distribution/functional-test/training/handover/ticket/PM), legal-hold rules, purge authority, deletion approval workflow.
- **Affected.** `file_attachments`, Storage buckets/objects, audit log, `API.md` M5, `RLS_MATRIX.md`, ops runbook.
- **Tasks.** Define policy; add retention metadata/legal-hold fields if approved; build dry-run report; require authorized purge action; audit every deletion; verify object+metadata consistency.
- **Acceptance.** No file deleted before retention eligibility; legal hold blocks purge; deletion emits audit record; storage object and metadata row consistent.
- **Status.** Blocked; compliance approval required. No auto-delete.

### OD-09 — Email delivery

- **Existing problem.** Supabase built-in email suitability for national auth+notification volume unverified.
- **Implications.** Technical: rate limits/bounce handling. Business: failed OTP/reset/notifications.
- **Options.** (A) Supabase built-in email (if quotas verified). (B) External provider (Resend/SES/etc.) via Supabase SMTP/custom integration. (C) Hybrid: auth via Supabase, bulk notifications external.
- **Recommendation.** Validate Supabase quotas first; choose B/C if volume or deliverability requires. No quota numbers invented here.
- **Required approval/evidence.** Current Supabase email quota/rate-limit docs, expected daily/monthly volume, auth vs notification split, bounce/complaint handling, provider decision.
- **Affected.** `TECH_STACK.md`, `ARCHITECTURE.md`, notification job design, secrets/config.
- **Tasks.** Capture volume assumptions; verify provider docs; load-test non-production where allowed; define retry/backoff and dead-letter.
- **Acceptance.** Auth email SLA/limits confirmed; notification send path has retry/backoff and failure audit.
- **Status.** Recommended; validation required.

### OD-10 — UAT

- **Existing problem.** No confirmed participants/dates/sign-off.
- **Implications.** Business: no acceptance gate.
- **Options.** (A) Formal UAT wave with sign-off. (B) Pilot-only (insufficient for national rollout).
- **Recommendation.** A. Use the template below; dates/people remain pending.
- **Required approval/evidence.** Named participants, schedule, environment, sign-off authority.
- **Affected.** `IMPLEMENTATION_READINESS.md`, UAT plan/docs, release gate.
- **Tasks.** Confirm roles; prepare data/env; execute scenarios; classify defects; sign off.
- **Acceptance.** All critical scenarios pass or accepted with waiver; sign-off recorded.

UAT plan template (pending confirmation):

| Item | Template |
|---|---|
| Roles | Kemenkes UAT coordinator, Platform Admin, Facility Admin, Field Engineer, Dinas Kesehatan observer, Engineering support, Security observer |
| Environment | Staging/approved UAT project with seeded UAT data, no production data |
| Scenarios | Auth/MFA/password change, facility/equipment CRUD scope, distribution+receipt evidence, uji fungsi, training, handover, ticket lifecycle, downtime, PM, notifications, audit viewer/export, RBAC negative paths |
| Data | UAT regions/facilities/users/equipment; no real patient data |
| Defect classes | Blocker/Critical/Major/Minor/Cosmetic; security defect = blocker |
| Exit criteria | No open blocker/critical; majors have approved workaround/date; audit/RBAC negative tests pass |
| Sign-off | UAT coordinator + product owner + engineering lead; security sign-off for auth/RBAC |

- **Status.** Blocked; external scheduling required.

### OD-11 — Durable idempotency and export state

- **Existing problem.** The API contract defines idempotency and export semantics. Before Phase 4A-01, no durable idempotency store existed. Export/job state is still not implemented.
- **Decision direction.** PostgreSQL is the durable source of truth for request idempotency. Cloudflare KV/Durable Objects may support coordination or caching but are not the sole record of mutation outcomes. This is consistent with the earlier DB-first recommendation; it does not approve any hosted migration.
- **Implemented in the canonical repository (Phase 4A-01).** Migration `20261209020000_phase4a_idempotency_store.sql` adds private `private.api_idempotency_records`, unique on `(actor_user_id, operation_key, idempotency_key)`. It stores a SHA-256 request fingerprint, state, fenced claim token, bounded lease, successful response DTO/status, failure code and expiry.
- **State semantics.** `IN_PROGRESS` claims have a 30–900 second lease; `COMPLETED` records replay a 2xx response for 24 hours; `RETRYABLE` can be reclaimed only after a proven no-side-effect failure; `RECONCILIATION_REQUIRED` is retained and never automatically retried. An expired in-progress lease is quarantined for reconciliation.
- **Security boundary.** The table is in the private schema with RLS enabled and no table privileges for `anon` or `authenticated`. Claim/complete/release/purge RPCs are executable only by `service_role`. Server-side helpers derive the actor from a verified `AppIdentity`, canonicalize JSON and hash it with SHA-256. Saved response DTOs are capped at 64 KiB.
- **Key contract.** Idempotency keys are 8–64 safe ASCII characters, matching `docs/API.md` and the server helper. Operation identifiers are stable lowercase versioned identifiers, not arbitrary request URLs.
- **Not implemented.** No business endpoint currently consumes the helper; no `export_jobs` table or durable queue/job state exists; no scheduled cleanup worker is configured. The purge RPC is a bounded primitive, not an operational schedule.
- **Correctness boundary.** Database-only mutation + reservation + completion must share one transaction boundary. Supabase Auth Admin side effects require a saga with explicit compensation and reconciliation because they cannot participate in the Postgres transaction.
- **Affected.** `supabase/migrations/20261209020000_phase4a_idempotency_store.sql`, `supabase/tests/idempotency.test.sql`, `server/utils/idempotency.ts`, `tests/idempotency.test.ts`, `API.md`, `ERD.md`, `RLS_MATRIX.md`, `ARCHITECTURE.md`.
- **Acceptance.** Exact-head CI passes; key bounds agree across API/TypeScript/SQL; pgTAP proves service-only access and state transitions; unit tests prove canonicalization and safe helper behavior; each consuming endpoint later proves its transaction/saga semantics. Export/job state remains a separate acceptance item.
- **Status.** Idempotency foundation implemented in the repository branch; exact-head CI and review remain pending. OD-11 remains partially open for endpoint integration, export/job state and cleanup runtime.

### OD-12 — Guidance hub

- **Existing problem.** PRD includes Guidance hub, but no table/entity type/media support in baseline; API marks deferred.
- **Implications.** Technical: incomplete feature would require schema/storage/API/RLS/audit work. Business: not core to equipment lifecycle controls.
- **Options.** (A) Defer from v1 (recommended). (B) Implement minimal v1 (metadata + PDF/PNG/MP4 + version + publish state).
- **Recommendation.** A. Defer from v1. Core lifecycle (distribution/receipt/test/training/handover/ticket/PM/audit) is higher risk/value; Guidance is content management.
- **Required approval/evidence.** Product decision to defer or approve full v1 scope.
- **Affected.** `PRD.md`, `API.md` §10.C, `ERD.md` (no change if deferred), `IMPLEMENTATION_READINESS.md`, roadmap.
- **Tasks.** If deferred: mark roadmap-only. If retained: add schema, `GUIDANCE` entity type, buckets/MIME, RLS, audit, API, tests.
- **Acceptance.** Deferred: no v1 commitment/endpoint claimed as settled. Retained: full schema/RLS/API/tests present.
- **Status.** Recommended defer from v1; product approval required.

### OD-13 — Distribution and functional-test evidence

- **Existing problem.** `file_attachments.entity_type` allows `DISTRIBUTION` and `UJI_FUNGSI`; `storage_bucket_type_ok` maps neither; no buckets exist. Uploads are refused by DB/storage policy.
- **Implications.** Technical: E7 receipt and F4/F5 evidence cannot be stored; lifecycle gates blocked. Business: mandatory evidence cannot be captured.
- **Options.** (A) Add dedicated buckets + bucket-type mapping + RLS/storage tests. (B) Reuse existing buckets (confusing, weak boundary). (C) Defer evidence (breaks operations; reject).
- **Recommendation.** A. Add two private buckets: `distribution-receipts` (PDF/JPG/PNG) and `uji-fungsi-docs` (PDF/JPG/PNG). Map `DISTRIBUTION -> distribution-receipts`, `UJI_FUNGSI -> uji-fungsi-docs`. Keep `file_attachments` constraints; fix object_path immutability.
- **Required approval/evidence.** Migration review, storage policy review, pgTAP negative tests, API doc sync.
- **Affected.** migration 012/013/014 (or new migration), `storage_bucket_type_ok`, storage policies, `file_attachments` update policy, `API.md`, `ERD.md`, `RLS_MATRIX.md`, `AUDIT.md`, `MIGRATION.md`.
- **Tasks.** New migration to insert buckets, replace `storage_bucket_type_ok`, tighten `file_attachments_update` to forbid `bucket/object_path/entity_type/entity_id/mime_type/size_bytes` mutation; add tests.
- **Acceptance.** Authorized facility/platform actor can upload/download distribution receipt and uji-fungsi docs for in-scope entity; out-of-scope denied; wrong bucket/entity mapping denied; object_path cannot be retargeted by uploader.
- **Implementation.** Migration 20261207091400 creates private distribution-receipts and uji-fungsi-docs buckets, maps the entity types, tightens Storage RLS and prevents attachment identity retargeting. Disposable clean-room pgTAP covers allowed and denied Storage paths.
- **Status.** Canonical repository implementation is complete. The legacy hosted project has not received this migration; hosted application remains gated by OD-14.

Proposed SQL (not applied):

```sql
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
  ('distribution-receipts', 'distribution-receipts', false, 10485760, ARRAY['application/pdf','image/jpeg','image/png']),
  ('uji-fungsi-docs', 'uji-fungsi-docs', false, 10485760, ARRAY['application/pdf','image/jpeg','image/png'])
ON CONFLICT (id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.storage_bucket_type_ok(p_bucket text, p_entity_type text)
RETURNS boolean
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_bucket
    WHEN 'evidence' THEN p_entity_type = 'TICKET'
    WHEN 'pm-proofs' THEN p_entity_type = 'PM'
    WHEN 'handover-docs' THEN p_entity_type = 'HANDOVER'
    WHEN 'training-docs' THEN p_entity_type = 'TRAINING'
    WHEN 'service-reports' THEN p_entity_type = 'TICKET'
    WHEN 'qr-codes' THEN p_entity_type = 'EQUIPMENT'
    WHEN 'distribution-receipts' THEN p_entity_type = 'DISTRIBUTION'
    WHEN 'uji-fungsi-docs' THEN p_entity_type = 'UJI_FUNGSI'
    ELSE false
  END;
$$;
```

Also tighten `file_attachments_update` (see § "Additional reconciliation findings").

### OD-14 — Remote reconciliation and security-remediation strategy

- **Existing problem.** The live project holds a legacy prototype schema with verified exposures: `anon` reads `system_settings` and `products`; any authenticated user can write the catalog tables; any authenticated user can read all `public.audit_logs`; 24 audit partitions have RLS disabled; 9 `SECURITY DEFINER` functions are RPC-callable by `anon`/`authenticated`; 9 functions have mutable `search_path`; Auth leaked-password protection is reported disabled. Full detail: [Phase 3.3-B design](PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md).
- **Options.** (A) In-place additive reconcile then contract. (B) Parallel schema build and cutover. (C) Clean rebuild in the existing project.
- **Recommendation.** Strategy A remains the preferred design direction because it preserves the existing project and avoids a parallel exposed schema. It is **not approved or executable yet**: no production backup exists, no clone restore has been completed, and there is no tested rollback path. Strategy B remains an alternative requiring separate design review. Strategy C must not be considered until a disposable clone proves the required database, Auth, Storage, and application recovery properties.
- **Required approval/evidence.** Signed approval of Strategy A, encrypted backup with checksum manifest, clone restore log with all checks green, clone probe matrix green, named rollback authority, maintenance window.
- **Affected.** `docs/PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md`, `docs/REMOTE_OBJECT_RECONCILIATION.md`, `docs/REMOTE_SECURITY_REMEDIATION_PLAN.md`, `docs/REMOTE_BACKUP_RESTORE_PLAN.md`, `docs/SUPABASE_RESET_RUNBOOK.md`, `docs/IMPLEMENTATION_READINESS.md`, remote policies/grants/functions.
- **Acceptance.** A disposable clone rehearsal verifies the application schema, supported Auth recovery, Storage bucket metadata and object bytes, and the complete security probe matrix. No production execution until the backup is restored and verified, approvals are recorded, and the design §11 stop conditions are satisfied.
- **Status.** Design recommendation only; not approved; backup and clone verification not performed.

---

## Additional reconciliation findings (this review)

1. **`supabase/README.md` stale.** It referenced 23 migrations `202604...`; the actual baseline is 23 migrations `20261207...`–`20261208...`. Fixed.
2. **Test count mismatch.** Canonical pgTAP is 104 assertions in 4 files (26 + 30 + 42 + 6); `security_invariants.test.sql` adds 11, for 115. `RLS_MATRIX.md` lists 24 negative-test *cases* (some planned/unwritten). Readiness previously mixed terms. Fixed to distinguish assertions/cases/written/passing.
3. **`file_attachments` update policy risk.** Resolved in migration 20261207091400: guard_file_attachment_identity rejects changes to bucket, object path, entity identity, uploader, filename, MIME, size, checksum and creation timestamp after insert. The clean-room authorization suite contains retargeting-denial tests. No equivalent live-project migration has been applied.
4. **Settled endpoint vs runtime deps.** API endpoints remain contract-settled but not implemented; several are runtime/schema blocked (OD-11/12/13, request correlation, auth runtime, jobs). `API.md` and readiness updated.
5. **Audit correlation gap.** `request_id`/IP/UA columns exist but trigger path does not populate them (AUDIT.md §2.1). No end-to-end correlation claim.
6. **Super-admin bootstrap and lifecycle.** The canonical schema includes users.is_super_admin, protected helper/trigger and a guarded bootstrap script. Phase 3.3-E adds last-active-super-admin lifecycle protection and database-enforced role-assignment authorization. Disposable pgTAP tests cover these rules. The bootstrap has not been executed against the hosted project; that remains gated by OD-14 and owner recovery/authorization decisions.

## Closed decisions

See [`adr/`](adr/README.md). Do not move OD-01..OD-16 to closed without required approval/evidence.


## Phase 3.3-C and 3.3-D recovery evidence

- Phase 3.3-C remains synthetic-only; no real clone was created or verified.
- Phase 3.3-D adds signed evidence verification and a synthetic PostgreSQL 17 backup/restore rehearsal. It does not establish a real owner trust anchor or authorize hosted operations.
- The owner signing key and fingerprint remain OD-15. RPO/RTO, backup cadence, retention, and rehearsal frequency remain OD-16. Synthetic CI evidence is not production backup or recovery proof.


## Phase 3 repository completion (2026-12-09)

The canonical repository now includes OD-13 evidence buckets and Storage policy coverage, ADR 0009 super-admin schema/bootstrap safeguards, and Phase 3.3-E lifecycle/role authorization hardening. The latest merged main baseline passed all six GitHub Actions jobs in [run #48215447610](https://github.com/leonism/ihss-id/actions/runs/48215447610). The current Phase 3.3-E branch adds a forward migration and additional pgTAP coverage; exact-head CI remains its merge gate.

This closes the repository implementation gaps for OD-13 and the super-admin schema/guard portion of B-08. It does not close hosted-project blockers OD-01/OD-14/OD-15/OD-16. The existing project remains unmodified; no production backup, clone, restore, migration, Auth/Storage mutation or deployment has been run.
