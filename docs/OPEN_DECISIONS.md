# Open Decisions

Items here are tracked until closed by evidence or explicit approved deferral. Do not implement a workaround that silently chooses an answer. No remote Supabase project was modified during this review.

## Status summary

| ID | Decision | Status | Owner | Impact if unresolved | Evidence needed to close |
|---|---|---|---|---|---|
| OD-01 | Remote Supabase schema divergence (reported 51 remote records/prototype schema vs 23 repo migrations; counts unverified in this phase) | **Confirmed direction; execution pending** | Engineering lead | No safe deployment target until reconciled | Project-owner confirmed: keep existing remote project (no deletion/replacement), app data disposable. Still needs inventory, backup verification, reset manifest, explicit execution approval. |
| OD-02 | Data residency / project region (`ap-northeast-1` reported) | **Region approved by project owner; verify actual config** | Kemenkes + engineering lead | Wrong documented assumption if actual region differs | Verify and record actual configured region in target project; do not create replacement project. |
| OD-03 | Official BPS geography dataset | **Blocked; external data required** | Data owner | Facility/region reference data cannot be authoritative | Approved BPS release, checksum, version/date, owner sign-off, import validation report |
| OD-04 | Service-utilization measurement source | **Recommended defer (KPI) ; approval required** | Kemenkes programme owner | +15% utilization KPI unmeasurable | Named source, period, numerator/denominator, aggregation, missing-data rule |
| OD-05 | Realtime transport (Supabase Realtime) | **Recommended; validation required** | Architecture | Rework of live updates/notifications | Spike/proof in approved env: auth+RLS, reconnect, load, fallback |
| OD-06 | Background job ownership/runtime | **Recommended; owner required** | Platform/engineering owner | SLA/PM/notification/export jobs have no runtime owner | Deployed worker/queue/scheduler names, secrets, alerting, runbook owner |
| OD-07 | First-login forced password change | **Implemented in application; runtime proof pending** | Product + security + engineering | User can bypass forced change if only frontend | Staging proof: provisioned user blocked from business endpoints until password change, then allowed |
| OD-08 | Storage retention | **Blocked; compliance approval required** | Compliance/legal owner | Unbounded retention or unlawful purge risk | Retention schedule by document class, legal-hold rule, purge authority, audit/reporting |
| OD-09 | Email delivery capacity/provider | **Recommended; validation required** | Platform owner | Auth/notification email failure at scale | Verified quota/rate-limit docs or provider decision, volume estimate, retry policy |
| OD-10 | UAT schedule/participants/sign-off | **Blocked; external scheduling required** | Kemenkes UAT coordinator | UAT cannot start | Named participants, dates, environment, sign-off authority |
| OD-11 | Durable idempotency/export/job state store | **Recommended; schema decision required** | Engineering lead | No safe replay/async export claim | Approved store design (DB table first), migration, RLS, API/ERD updates |
| OD-12 | Guidance hub scope/persistence | **Recommended defer from v1; product approval required** | Product + engineering lead | Incomplete module blocks contract/implementation | Product decision: defer v1 or approve schema/media/versioning model |
| OD-13 | Storage coverage for `DISTRIBUTION` and `UJI_FUNGSI` evidence | **Closed — migration applied to baseline, contract test present** | Engineering lead | Mandatory receipt/test evidence cannot be uploaded | Closed by migration `20261207091400`; remaining proof is staging upload/download authorization |

---

## Decision-by-decision closure

### OD-01 — Remote Supabase schema divergence

- **Existing problem.** A historical snapshot reported 51 applied remote migrations, 28 public tables, PG17, 22 auth users, 1 bucket/0 objects, legacy prototype objects (`distribution_logs`, `products`, etc.) and `audit.logs` partitioned table. Those remote counts were not re-verified in this phase. The repo baseline is now 23 migrations (`20261207090000`–`20261208015000`, 21 tables). `supabase/README.md` was reconciled to the repository inventory.
- **Implications.** Technical: migration-history drift, enum/type/table conflict, RLS/policy mismatch, non-deterministic deploy. Business: no trustworthy deployment target until reconciled.
- **Confirmed decision (project owner).** Use **existing remote Supabase project** as target. Existing application data is **disposable**. Project deletion **not permitted**. Replacement project **not required**.
- **Engineering treatment.** Perform controlled reconciliation on existing project: inventory -> verified backup -> object-level reset manifest -> explicit approval -> remove/reconcile application-owned conflicting objects -> apply canonical 23 migrations -> verify. Do not migrate to replacement project. Do not delete project.
- **Required approval/evidence.** Verified backup, reset manifest review, explicit execution approval, maintenance window, Auth/Storage retention choices within "app data disposable" scope.
- **Affected.** remote migration history, public/private app objects, Auth users/app profiles, Storage app objects (per manifest), `docs/SUPABASE_RESET_RUNBOOK.md`, `MIGRATION.md`, `IMPLEMENTATION_READINESS.md`.
- **Tasks.** Inventory remote; backup/verify; classify managed vs app objects; build manifest; obtain execution approval; reconcile; verify.
- **Acceptance.** Existing project retained; app schema matches 14 repo migrations; managed Supabase schemas intact; smoke/lint/tests pass on target.
- **Status.** Confirmed direction; execution pending (no destructive action taken).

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
- **Status.** Implemented: `users.is_first_login` exists, login allows the first-login session, and `requireIdentity()` rejects every other endpoint with `403 FIRST_LOGIN_REQUIRED` until the password changes. Staging proof pending.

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

- **Existing problem.** API contract defines idempotency/export semantics but no durable store exists.
- **Implications.** Technical: replay unsafe across instances/restarts; duplicate mutations/exports. Business: duplicate records, inconsistent user experience.
- **Options.** (A) Postgres tables (`idempotency_keys`, `export_jobs`) — transactional, auditable, simple. (B) Cloudflare KV/Durable Object. (C) Queue-only state.
- **Recommendation.** A for source of truth. DB table gives atomicity with business transaction, easy RLS/admin visibility, backup/restore. KV/DO may cache but not be sole source.
- **Required approval/evidence.** Schema approval, retention (24h keys), export ownership rules, migration review.
- **Affected.** New tables/migration, `API.md`, `ERD.md`, `ARCHITECTURE.md`, `RLS_MATRIX.md`, tests.
- **Tasks.** Design schema; unique key `(actor_id, route, idempotency_key)`; store request hash + response status/body metadata + expiry; export job table with owner/status/object path; RLS admin/owner; cleanup job.
- **Acceptance.** Same key+same body returns stored response; same key+different body 409; expired keys cleaned; export job status authorized.

Proposed minimal schema (not applied):

```sql
CREATE TABLE idempotency_keys (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID NOT NULL REFERENCES users(id),
  route TEXT NOT NULL,
  idem_key TEXT NOT NULL,
  request_hash TEXT NOT NULL,
  response_status INTEGER NOT NULL,
  response_body JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL,
  UNIQUE (actor_user_id, route, idem_key)
);
```

- **Status.** Recommended; schema decision required.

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
- **Status.** **Closed.** Migration `20261207091400_od13_storage_evidence_buckets.sql` adds both buckets, the bucket/entity mapping, and the attachment identity guard. `verify_schema_contract.sql` and pgTAP assert the buckets. Remaining proof is a staging upload/download authorization test.

SQL as applied (kept for reference):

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

---

## Additional reconciliation findings (this review)

1. **`supabase/README.md` stale.** It described 14 migrations, PostgreSQL 15, and 22 assertions. Reconciled to 23 migrations, PG17, 104 assertions, 8 buckets.
2. **Test count mismatch.** Readiness text mixed assertions, cases, and files. Current truth: 4 pgTAP files, 104 planned assertions. The `RLS_MATRIX.md` negative-case list is still the coverage target.
3. **`file_attachments` identity retargeting.** Fixed by migration `20261207091400`: `public.guard_file_attachment_identity()` rejects changes to bucket, path, entity type/id, uploader, file name, MIME type, size, checksum, and creation time.
4. **Settled endpoint vs runtime deps.** Most `API.md` endpoints remain contract-settled but unimplemented. Auth and session routes are implemented; business routes are not.
5. **Audit correlation.** Auth service events now carry `request_id`, IP, and user agent. Row-trigger audit rows still do not. No end-to-end correlation claim.
6. **Super-admin bootstrap.** `users.is_super_admin`, `private.current_is_super_admin()`, and `private.guard_super_admin_flag()` exist in migration `20261207091500`. The bootstrap script is manual and offline. Runtime proof is pending.

## Closed decisions

See [`adr/`](adr/README.md). OD-13 is closed by migration and contract test. Do not move other ODs to closed without the required approval/evidence.
