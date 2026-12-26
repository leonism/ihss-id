# Implementation Readiness

> **Current snapshot (2026-12-26):** Phase 4A through Phase 4D are implemented and merged to `main` through PR #59 (merge commit `274c7bfde7f372db79df9bc5c436f8c82805cdfb`). PR #59 exact-head CI #402 passed all six gates: 49 Vitest files / 305 tests; clean-room PostgreSQL 17.6 reset, lint, 15 pgTAP files / 375 assertions, seed idempotency and schema contract; legacy database security; clone-verification guards and fixture; and Phase 3.3-D recovery readiness. Post-merge CI #403 is the final verification for the merged main commit. Phase 4E and 4F remain incomplete or gated by owner decisions and approved data. Production remains **NO-GO**: hosted Supabase reconciliation and security remediation (OD-01/14), trusted owner signing key (OD-15), recovery objectives (OD-16), approved BPS/KPI sources (OD-03/04), background runtime (OD-06), retention (OD-08), email capacity (OD-09), and UAT sign-off (OD-10) remain unresolved. PR #59 made no hosted Supabase, Auth/Storage, Cloudflare, DNS, secret, backup, restore or production deployment changes.

> The detailed readiness evidence below includes a historical 2026-12-09 snapshot. It is retained as historical context and must not be treated as current evidence where superseded by this snapshot.

> **Phase 3.3-D implementation update (2026-12-09):** Ed25519 approval/provenance verification, backup inventory integrity checks, fail-closed clone authorization, and a synthetic PostgreSQL 17 backup/restore fixture have been added. Exact-head CI is the acceptance gate. No owner trust anchor is configured, so real hosted operations remain **MANUAL_REQUIRED / NOT_VERIFIED**. No production backup, clone, restore, hosted DB operation, Auth/Storage change, or deployment has been performed. See the Phase 3.3-D documents in [DOCUMENTATION.md](DOCUMENTATION.md).

> **Phase 3.3-B update (2026-12-09):** Live-project investigation is complete at object level. Verified remote state: **52** migration records, 28 public tables, 2 views, 12 enums, 15 functions, 35 triggers, 50 foreign keys (42 unindexed), 22 Auth users, 1 private Storage bucket with 0 objects, 24 `audit.logs` partitions, 1427 `audit.logs` rows, 3696 `public.audit_logs` rows. Canonical baseline is **23** migrations, 21 tables, 16 enums. Evidence and strategy: [Phase 3.3-B design](PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md), [object reconciliation](REMOTE_OBJECT_RECONCILIATION.md), [security plan](REMOTE_SECURITY_REMEDIATION_PLAN.md), [backup plan](REMOTE_BACKUP_RESTORE_PLAN.md). Verified live exposures: `anon` reads `system_settings` and `products`; any authenticated user can write catalog tables and read all `public.audit_logs`; 9 `SECURITY DEFINER` functions are RPC-callable by `anon`/`authenticated`. **No remote change was made.** Production deployment remains blocked pending backup rehearsal and Strategy A approval (OD-14).

> **Historical status (2026-12-09):** READY WITH CONDITIONS — spec complete; Phase 3.3-B reconciliation and security design complete; production blocked by remote reconciliation (OD-14).
> **Date:** 2026-12-09
> **Branch:** `codex/ihss-phase-3-3-b-security-remediation`
> **Verdict rule:** READY requires executed database evidence. Do not claim READY from a previous run after code/config/test changes.

## 1. Verdict

The repository engineering foundation is implemented and CI-verified, but it is not production ready. The Nuxt authentication/session foundation and canonical database baseline pass GitHub Actions. The latest merged main clean-room run, #48215447610, passed all six jobs, including App typecheck/test/build, clean-room Supabase reset/lint/pgTAP/seed idempotency/schema contract, legacy PostgreSQL 17 security, clone-verification guards/fixture and Phase 3.3-D recovery controls. The current Phase 3.3-E branch adds a 24th migration and additional super-admin/role authorization tests; its exact-head CI is required before merge. The hosted project remains a legacy prototype.

| Area | Status | Evidence |
|---|---|---|
| Documentation set | Ready | 21 docs (including `API.md`) and 10 ADR files; 0 broken relative links |
| Schema baseline (authored) | Ready for validation | 23 migrations, 21 tables, 16 enums, 8 storage buckets |
| Schema baseline (executed) | Clean-room CI verified; **remote not reconciled** | Canonical schema runs on PostgreSQL 17 in GitHub CI. No local Docker/Supabase CLI in this session. Remote project remains legacy. |
| RLS and trigger tests | Authored; **remote not validated** | 115 assertions across 5 files (26 + 30 + 42 + 6 + 11), 0 executed in this session |
| Nuxt application shell | Locally verified (this pass) | `npm run typecheck` exit 0; `npm run test` 2/2 passed; `npm run build` complete (2026-12-08 run, local) |
| CI pipeline | Updated: PG17 config/assertion, enforceable schema contract script, pgTAP + seed idempotency. Not executed in this session (no local Docker; GitHub API rate-limited for polling). | `.github/workflows/ci.yml` |
| API contract | Ready; 2 endpoint groups deferred | `API.md`: 17 groups A–Q, 98 endpoint rows (83 settled, 8 proposed, 7 deferred), 13 valid JSON examples; no `openapi.yaml` (OD-11/12/13 and unexecuted contract block a settled spec) |
| Deployment target | **Blocked** | OD-01 schema divergence, OD-02 region mismatch |

## 2. Executed Evidence

Commands run on the build host on 2026-12-08 (Node `v22.23.5`, npm `10.5.0`):

| Check | Command | Result |
|---|---|---|
| Type check | `npm run typecheck` | exit `0`, no diagnostics |
| Unit tests | `npm run test` | 1 file, 2 tests passed |
| Production build | `npm run build` | build complete, 24.3 s |
| Migration inventory | static scan | 16 files, 21 tables, 16 enums |
| Table order | static scan | 0 forward foreign-key references |
| RLS enablement | static scan | 21/21 public tables |
| Policy coverage | static scan | 21/21 public tables have at least one policy |
| pgTAP assertions | `grep` count | 49 planned/written across 2 files (`database_contracts.test.sql` plan 26, `security_authorization.test.sql` plan 23); not executed this session |
| Documentation links | relative-link scan (31 Markdown files) | 0 broken links |
| Markdown fences | fence-parity scan | 0 unbalanced files |
| Mermaid blocks | `ARCHITECTURE.md` fence count | 11 diagrams, 22 balanced fences |
| JSON examples | parse every `json` block in `API.md` | 13 blocks, 0 invalid |
| Success/error envelopes | field check on every JSON example | all carry `success`, `meta.request_id`, `meta.timestamp` |

Not executed, and therefore not claimed:

- `supabase start`
- `supabase db reset`
- `supabase db lint`
- `supabase test db`
- Seed double-run idempotency
- Storage policy behavior
- Any RLS negative test at runtime

## 3. Delivered in This Iteration

### 3.1 New specification documents

| Document | Contents |
|---|---|
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | 11 Mermaid diagrams, layers, request lifecycle, identity and RLS propagation, data access, files, jobs, offline, verified Cloudflare/Nuxt/Supabase facts |
| [`Implementation.md`](Implementation.md) | Repository layout, coding standards, canonical API envelope, error catalogue, pagination, idempotency, versioning, 16-slice delivery order, testing gates |
| [`AUDIT.md`](AUDIT.md) | Record structure, trigger vs service capture catalogue, no-duplicate rule, immutability, access, UI, retention, tests, gaps |
| [`SEEDS.md`](SEEDS.md) | Reference/UAT groups, environment matrix, idempotency, Auth-compatible provisioning, verification |
| [`KPI.md`](KPI.md) | 12 KPI definitions, event-time model, exclusions, overlap handling, unavailable utilization and national coverage |
| [`RLS_MATRIX.md`](RLS_MATRIX.md) | Table-by-table policies, `SECURITY DEFINER` review, service-role boundary, Storage policies, 24-case matrix + 48 written assertions (2 files) |
| [`RECONCILIATION.md`](RECONCILIATION.md) | ERD-vs-SQL discrepancy matrix (D-01..D-24), enum and migration inventory |

### 3.2 Extended documents

| Document | Change |
|---|---|
| [`PRD.md`](PRD.md) | Module catalogue (14 modules), 12 end-to-end workflows, permission catalogue, authorization dimensions, enforcement layers, admin self-escalation safeguards, positive/negative tests |
| [`UXDS.md`](UXDS.md) | Ten mandatory UI states and precedence, five validation layers, validation timing, form lifecycle, safeguards, upload rules, accessibility and localization contracts, 26-form inventory |
| [`ERD.md`](ERD.md) | Added `user_jurisdictions`; corrected functional-test cardinality, role/equipment/distribution/audit columns, enum types, trigger truth |
| [`MIGRATION.md`](MIGRATION.md) | Real 14-migration layout, expand/contract, safe NOT NULL, PITR, seed split, Auth-based onboarding |
| [`TECH_STACK.md`](TECH_STACK.md) | Drizzle, Nuxt 4 on `cloudflare_module`, super-admin model, honest deployment state |
| [`DOCUMENTATION.md`](DOCUMENTATION.md) | Index covers all new documents |
| [`README.md`](../README.md) | Current stack, status, and document links |

### 3.3 API contract

| Change | Detail |
|---|---|
| New document | [`API.md`](API.md) — canonical wire contract: cookie session, CSRF, headers, envelopes, error mapping, pagination, idempotency, file lifecycle, 17 endpoint groups (A–Q), endpoint RBAC, worked examples, reconciliation |
| Contract ownership | `Implementation.md` §4 shrinks to implementation notes pointing at `API.md`; envelope and error catalogue are no longer duplicated |
| Deferred groups | Guidance (no table, no entity type, no MP4 MIME — OD-12); asynchronous exports (no state store — OD-11); bulk import; settings; notification preferences |
| Blocking schema gaps found | No bucket for `DISTRIBUTION` or `UJI_FUNGSI` documents (OD-13); no idempotency or export store (OD-11); QR SVG allowed by bucket but rejected by metadata MIME constraint |

### 3.4 Decisions

| ADR | Decision |
|---|---|
| [0008](adr/0008-orm-drizzle.md) | Drizzle ORM; Supabase CLI SQL remains the only migration owner; no Prisma |
| [0009](adr/0009-super-admin-bootstrap.md) | Super-admin is `PLATFORM_ADMIN` plus `users.is_super_admin`; offline bootstrap; MFA; no sixth role |

### 3.5 SQL changes

| Change | Reason |
|---|---|
| RLS helpers moved to non-exposed `private` schema with `search_path = ''` | Prevent definer helpers from being callable through the Data API |
| `can_view_ticket` moved to `private` | Same |
| `users_read` narrowed to own profile or Platform Admin | Stop same-facility peers reading emails and phone numbers |
| `FUNCTIONAL_TEST_VERIFIED_IMMUTABLE`, `TRAINING_VERIFIED_IMMUTABLE` guards | A verified record was documented as locked but was mutable |
| `storage_bucket_type_ok` policy predicate | Stop a caller using an allowed bucket with a broader entity path prefix |
| `_prisma_migrations` reference removed from pgTAP | No Prisma in the project |

## 4. Schema Truth

21 tables:

`regions`, `facilities`, `roles`, `users`, `user_jurisdictions`, `engineer_facility_assignments`, `equipment_categories`, `equipment`, `distributions`, `distribution_items`, `functional_tests`, `trainings`, `handovers`, `fault_tickets`, `ticket_messages`, `downtime_records`, `maintenance_schedules`, `notifications`, `audit_log`, `file_attachments`, `equipment_status_history`.

24 migrations, ordered `20261207090000` to `20261209010000` (includes OD-13 storage/identity guard, ADR 0009 super-admin, and the audit login-failure hardening set). No table references a table created later.

Behaviour verified by reading SQL only:

- Equipment transitions are gated: `FUNCTIONAL_TEST` needs `LULUS`; `TRAINING` needs verified `LULUS`; `HANDOVER` needs passed training; `ACTIVE` needs a complete handover with three documents.
- `PENDING → ON_PROGRESS` needs a follow-up action; `ON_PROGRESS → SELESAI` needs a BA.
- PM completion creates one successor keyed by `(equipment_id, counter)`.
- Opening ticket work writes downtime; closing the ticket closes downtime once.
- Audit rows are append-only; update and delete are rejected.

## 5. Authorization Posture

Five roles only: `FACILITY_ADMIN`, `FIELD_ENGINEER`, `PLATFORM_ADMIN`, `DINAS_KESEHATAN`, `KEMENKES`.

| Layer | Control |
|---|---|
| UI | Hides unavailable actions; not a security boundary |
| Route middleware | Session and role gate; not a security boundary alone |
| API | Permission check plus scope check; canonical error envelope |
| RLS | Per-table predicates from `auth.uid()` |
| Storage | Bucket/entity-type check plus owning-entity scope |
| Jobs | Service role, explicit ids, `SYSTEM` audit |

Positive and negative tests are enumerated in [`RLS_MATRIX.md`](RLS_MATRIX.md) §7. Twenty-two assertions exist; most negative cases are planned, not written.

## 6. Seed Status

| Table | Authored expected rows |
|---|---|
| `roles` | 5 |
| `regions` | 5 |
| `facilities` | 10 |
| `users` | 9 |
| `equipment` | 20 |
| `distributions` | 6 |
| `distribution_items` | 6 |
| `fault_tickets` | 5 |
| `maintenance_schedules` | 12 |

No count is verified. Seeds have never run. The national BPS dataset is absent (OD-03).

## 7. KPI Status

| KPI | State |
|---|---|
| Availability, MTTR, downtime events/hours, SLA compliance, PM compliance, overdue PM, open tickets, status mix, handover completion | Defined; query not implemented |
| Service utilization | **Unavailable**; no approved source (OD-04) |
| National coverage | **Unavailable**; no approved national facility master (OD-03) |

No dashboard may render an unavailable KPI as zero.

## 8. Traceability

`Business Requirement → Product Requirement → Journey → DB Entity → API → RBAC → Acceptance Criterion → UAT`

| BR | PRD FR | DB entities | API | Write permission | AC | UAT |
|---|---|---|---|---|---|---|
| BR-EQ-01/03 | FR-EQ-01/03 | `equipment`, `equipment_categories`, `equipment_status_history` | `/api/v1/equipment` | Platform Admin | FR-EQ-01/03 | TC-EQ-* |
| BR-EQ-02, BR-DIST-01 | FR-DIST-01 | `distributions`, `distribution_items` | `/api/v1/distributions` | Platform Admin | FR-DIST-01 | TC-DIST-01/02 |
| BR-EQ-03 | PRD D.4 | `equipment.status` + trigger | `POST /api/v1/equipment/{id}/status` | Platform Admin, gated | FR-EQ-03 | TC-EQ-* |
| BR-DIST-02/05 | FR-DIST-02 | `distributions`, `file_attachments` | `POST /api/v1/distributions/{id}/receipt` | Facility Admin, own facility | FR-DIST-02 | TC-DIST-04/05/06 |
| BR-DIST-03, BR-ST-01 | FR-ST-01 | `handovers`, Storage `handover-docs` | `POST /api/v1/handovers/{id}/complete` | Platform Admin | FR-ST-01 | TC-ST-* |
| BR-UFT-01/02 | FR-UFT-01/02 | `functional_tests`, `evidence` | `GET/POST /api/v1/functional-tests` | Field Engineer, assigned | FR-UFT-01/02 | TC-UFT-* |
| BR-PLT-01/02/03 | FR-PLT-01 | `trainings`, `training-docs` | `GET/POST /api/v1/trainings` | Field Engineer, assigned | FR-PLT-01 | TC-PLT-* |
| BR-LK-01..06 | FR-LK-01/02/03 | `fault_tickets`, `ticket_messages`, `downtime_records` | `GET/POST /api/v1/fault-tickets` | Facility Admin create; Platform Admin progress | FR-LK-01/02/03 | TC-TIX-* |
| BR-LK-05, BR-DT-01 | FR-SLA-01 | `fault_tickets`, `downtime_records`, `notifications` | Internal cron job; no public route (`API.md` §12) | System | FR-SLA-01 | TC-SLA-* |
| BR-MNT-01..05 | FR-PM-01/02 | `maintenance_schedules`, `pm-proofs` | `POST /api/v1/maintenance-schedules/{id}/completion` | Platform Admin, Facility Admin, Field Engineer | FR-PM-01/02 | TC-PM-* |
| BR-RPT-01..05 | FR-DASH-01 | aggregate reads | `GET /api/v1/dashboard/summary` | Role scope | FR-DASH-01 | TC-DASH-* |
| BR-LK-04, BR-DIST-04 | FR-NOT-01 | `notifications` | Realtime, `/api/v1/notifications` | Own rows | FR-NOT-01 | TC-NOT-* |
| BR-ST-03, BR-RPT-05 | PRD G | `audit_log`, `equipment_status_history` | read only | Append-only trigger | FR-DIST-02, FR-LK-03 | TC-AUD-* |

## 9. Blockers

| ID | Blocker | Unblock | Owner |
|---|---|---|---|
| B-01 | Local Docker unavailable on workstation | GitHub-hosted clean-room Supabase/PostgreSQL CI is the supported migration/test environment and has passed | Engineering |
| B-02 | Remote prototype schema differs from baseline (OD-01) | Choose fresh project or approved cutover; never apply baseline over prototype | Product + Engineering |
| B-03 | Region `ap-northeast-1` mismatches data-residency expectation (OD-02) | Approve region or move project | Product |
| B-04 | National BPS dataset absent (OD-03) | Import approved snapshot; no invented rows | Product |
| B-05 | Utilization source absent (OD-04) | Approve source and import contract, or defer KPI-11 | Product |
| B-06 | UAT dates and participants unset (OD-10) | Schedule and name participants | Product |
| B-07 | CI database job never executed | **Resolved on merged main**: reset, lint, pgTAP, seed idempotency and schema contract passed in run #48215447610 | Engineering |
| B-08 | Super-admin lifecycle and role assignment require direct database enforcement | ADR 0009 schema/bootstrap exists; Phase 3.3-E adds lifecycle and role guard with pgTAP regression tests | Engineering |
| B-09 | Audit `request_id`, IP, user agent not populated by row triggers | Add enrichment path or accept documented gap | Engineering |
| B-10 | SLA job and `AUTO_SLA` not implemented | Build job with idempotency key | Engineering |
| B-11 | No durable store for idempotency keys or export job state (OD-11) | Choose and add the store; then implement replay and async export | Engineering |
| B-12 | Guidance hub has no table, entity type, or MP4 MIME (OD-12) | Approve schema and MIME list, or drop the module from v1 | Product + Engineering |
| B-13 | OD-13 Storage buckets and policies | **Resolved in canonical repository** by migration 20261207091400 and clean-room Storage authorization tests; hosted application remains gated by OD-14 | Engineering |
| B-14 | Live project has verified security exposures and a legacy schema (OD-14) | Approve Strategy A; produce verified backup; rehearse restore and probe matrix on a clone; execute after sign-off | Engineering + Security |

## 10. Claims Explicitly Not Made

1. Migrations have executed in GitHub-hosted disposable clean-room Supabase CI; no migration has been applied to the live hosted project.
2. RLS and trigger policies have runtime pgTAP coverage in disposable CI; no live-project or production-clone behavior is claimed.
3. Canonical seed and seed-idempotency checks have run successfully in disposable clean-room CI.
4. No KPI query exists.
5. Business-resource modules are not yet implemented; Phase 4 begins with user administration.
6. No production super-admin bootstrap has been executed by this work.
7. No deployment has occurred.
8. No load, performance, or penetration test has run.
9. Authentication endpoints are implemented; business-resource endpoints in `API.md` remain to be delivered in Phase 4.
10. No remote Supabase reset/cleanup was executed.
11. No OpenAPI spec was generated; unresolved contract dependencies remain (OD-11/12/13).

## 11. Exit Criteria for READY

1. `supabase db reset` completes from the 23 migrations on the approved clean target.
2. `supabase db lint` passes.
3. `supabase test db` passes all written assertions and added negative cases (RLS matrix §7, OD-13 storage mapping, file-attachment identity immutability).
4. Seeds run twice with unchanged row counts (UAT only where appropriate; no fake national BPS data).
5. CI database job passes on a clean runner.
6. OD-01/OD-02 confirmed direction is reflected; actual remote project ref/region verified and recorded; reset manifest + backup verified; explicit remote execution approval obtained.
7. ADR 0009 super-admin bootstrap (`is_super_admin` + guard) is implemented and tested against a disposable project.
8. OD-13 migration applied and evidence upload/download authorization tests pass.
9. Audit request correlation implemented and verified (no correlation claim before then).
10. First feature slice ships behind `API.md` contract and passes acceptance/security tests.

When all hold, verdict can move to READY for scoped release. Until then: **NOT READY / READY WITH CONDITIONS (docs only)**.


## Phase 3.3-C (clone verification harness, not executed against real clone)
- Fail-closed runner + guards + read-only SQL evidence collector + JSON/Markdown renderer implemented.
- Synthetic disposable-PG17 fixture tests baseline + remediated states in CI.
- No real clone created/accessed. No hosted SQL. No backup/export/restore. No production remediation.
- F-10 MANUAL_REQUIRED. F-11 NOT_VERIFIED (DBA/perf review). F-12 row correlation unresolved.


## Phase 3.3-C corrective implementation status (2026-12-09)

The clone-verification harness and its TLS integration, fail-closed guards, disposable PostgreSQL 17 baseline/remediated fixture, report sanitization and read-only transaction checks passed in merged main CI run #48215447610. This accepts the synthetic harness only. It does not prove a real clone exists or that the live project is remediated. F-10 remains MANUAL_REQUIRED, F-11 requires DBA/performance review and F-12 row-level correlation remains NOT_VERIFIED. No hosted SQL, clone, backup/export/restore, Auth/Storage change or deployment was performed.


## Phase 3.3-D signed authorization and recovery readiness

- Ed25519 detached approval/provenance verification and SHA-256 public-key fingerprint binding use Node.js built-in crypto.
- The public clone-verification entry point requires signed pre-operation approval and signed post-operation provenance before invoking the internal read-only runner. Its operation scope is fixed to clone:read-only-verify.
- The versioned backup manifest inventories database, roles/grants/config, Auth identities, Storage metadata, Storage object bytes, migrations/seeds, project settings, Edge Functions, and external integrations separately.
- Synthetic CI creates ephemeral keys and disposable PostgreSQL 17 containers, destroys the source before restoring to a separate target, validates schema/data, exercises negative cases, and verifies cleanup.
- The owner trust anchor is not present. Synthetic signatures do not authorize live actions. Real operations remain MANUAL_REQUIRED.
- No centralized single-use approval registry, online revocation check, or cross-operator lock is implemented. These remain blockers for privileged hosted automation.
- RPO, RTO, backup cadence, and retention periods remain owner decisions. No live operation or production readiness is claimed.


## Phase 3.3-E super-admin lifecycle and role authorization

Migration 20261209010000 strengthens ADR 0009. It protects the last eligible active super-admin against flag revocation, deactivation or role removal; disallows self-deactivation and self-role changes; serializes eligibility-loss checks; restricts direct role assignment and PLATFORM_ADMIN profile creation to a super-admin actor; and prevents is_super_admin on a non-PLATFORM_ADMIN role. The authorization pgTAP suite now declares 39 assertions. The new branch must pass exact-head CI before this status is considered merged. The hosted project has not received the migration.
