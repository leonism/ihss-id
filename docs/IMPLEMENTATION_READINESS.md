# Implementation Readiness

> **Status:** CONDITIONALLY READY — foundation verified locally; database validation blocked.
> **Date:** 2026-12-07
> **Branch:** `codex/ihss-documentation-and-engineering-reconciliation`

## 1. Verdict

The documentation, schema baseline, and application shell are internally consistent and build cleanly. The database baseline **has not been executed**, because Docker and the Supabase CLI are not installed on the build host. The remote Supabase project also holds a different prototype schema. Until both are resolved, the platform is not deployable.

| Area | Status |
|---|---|
| Documentation reconciliation | Ready |
| Schema baseline (authored) | Ready for validation |
| Schema baseline (executed) | **Blocked** |
| RLS/audit/trigger regression tests | **Blocked** (authored, not run) |
| Nuxt application shell | Ready |
| CI pipeline | Authored; app job verified locally; DB job unverified |
| Deployment target | **Blocked** (open decision OD-01) |

## 2. Verification Evidence

Executed on the build host (Node `v22.23.5`, npm `10.5.0`):

| Check | Command | Result |
|---|---|---|
| Dependency install | `npm install` | 857 packages installed |
| Type check | `npm run typecheck` | exit `0` |
| Unit tests | `npm run test` | 1 file, 2 tests passed |
| Production build | `npm run build` | build complete |
| Health endpoint | `node .output/server/index.mjs` + `curl /api/health` | `{"status":"ok","service":"ihss","timestamp":"..."}` |
| Root route | `curl /` | HTTP `200` |
| Migration table order | static scan of `supabase/migrations/*.sql` | 21 tables, 0 undefined FK targets |
| RLS coverage | static scan | 21/21 tables have `ENABLE ROW LEVEL SECURITY` |

Not executed (no Docker, no Supabase CLI):

- `supabase start`
- `supabase db reset`
- `supabase db lint`
- `supabase test db` (18 pgTAP contract assertions)

No claim is made that these pass. They must run before any schema change is considered verified.

## 3. Delivered in This Iteration

1. **Ordered migration baseline** (`supabase/migrations/20261207090000`–`20261207091300`) replacing 12 unapplied drafts:
   - enums separated per concept,
   - regions/facilities, roles/users/jurisdictions,
   - equipment, distributions, testing/training/handover,
   - tickets/downtime/PM/notifications,
   - files/history/assignments, immutable audit log,
   - JWT-based RLS helpers and a full read/write policy matrix,
   - lifecycle/ticket/downtime/PM/audit triggers,
   - private Storage buckets and hardening.
2. **pgTAP contract tests** covering enum separation, RLS coverage, absence of `app.*`, `SECURITY DEFINER` hygiene, lifecycle gates, duplicate-downtime protection, PM idempotency, and audit immutability.
3. **Local/UAT seeds**: 5 regions, 5 roles, equipment categories, 10 facilities, 9 users, and fixtures (20 equipment, 6 distributions, 5 tickets, 10 PM schedules).
4. **Nuxt 4 shell**: app layout, home page, `/api/health`, Tailwind v4 tokens, shadcn-vue config, `cn()` utility and its unit test.
5. **CI workflow**: typecheck, unit tests, and build; separate job for `supabase db lint` and `supabase test db`.
6. **Documentation reconciliation**: BRD estimates labeled, 38 provinces, RPJMN update; PRD ADR links fixed; ERD RLS rewritten to JWT identity; MIGRATION bootstrap rewritten to Supabase CLI; UAT account inventory corrected to 9; DESIGN converted to Vue/Tailwind v4; ENV/.env.example synced; ADR 0002 marked superseded for identity; ADRs 0006/0007 added; `OPEN_DECISIONS.md` created.

## 4. Traceability

`Business Requirement → Product Requirement → User Journey → DB Entity → API → RBAC → Acceptance Criterion → UAT`

| BR | PRD FR | Journey stage | DB entities | API | RBAC (write) | AC | UAT |
|---|---|---|---|---|---|---|---|
| BR-EQ-01, BR-EQ-03 | FR-EQ-01, FR-EQ-03 | J2 asset registry | `equipment`, `equipment_categories`, `equipment_status_history` | `GET/POST /api/equipment` | Platform Admin | FR-EQ-01/03 | TC-EQ-* |
| BR-EQ-02, BR-DIST-01 | FR-DIST-01 | J3 distribution | `distributions`, `distribution_items` | `POST /api/distributions` | Platform Admin | FR-DIST-01 | TC-DIST-01/02 |
| BR-EQ-03 | PRD D.4 lifecycle | J3–J6 lifecycle | `equipment.status` + trigger gates | `PATCH /api/equipment/:id/status` | Platform Admin / gated transitions | FR-EQ-03, D.4 | TC-EQ-* |
| BR-DIST-02, BR-DIST-05 | FR-DIST-02 | J3 receipt | `distributions`, `file_attachments` | `POST /api/distributions/:id/confirm` | Facility Admin (own facility) | FR-DIST-02 | TC-DIST-04/05/06 |
| BR-DIST-03, BR-ST-01 | FR-ST-01 | J6 handover | `handovers`, `file_attachments`, Storage `handover-docs` | `POST /api/handovers/:id/complete` | Platform Admin | FR-ST-01 | TC-ST-* |
| BR-UFT-01/02 | FR-UFT-01/02 | J4 test | `functional_tests`, `file_attachments`, `evidence` | `POST /api/equipment/:id/tests` | Field Engineer (assigned) | FR-UFT-01/02 | TC-UFT-* |
| BR-PLT-01/02/03 | FR-PLT-01 | J5 training | `trainings`, `file_attachments`, `training-docs` | `POST /api/equipment/:id/trainings` | Field Engineer / Platform Admin | FR-PLT-01 | TC-PLT-* |
| BR-LK-01..06 | FR-LK-01/02/03 | J7 fault | `fault_tickets`, `ticket_messages`, `downtime_records`, `evidence` | `POST /api/tickets`, `PATCH /api/tickets/:id` | Facility Admin (create), Platform Admin (progress/close) | FR-LK-01/02/03 | TC-TIX-* |
| BR-LK-05, BR-DT-01 | FR-SLA-01 | J7 SLA | `fault_tickets`, `downtime_records`, `notifications` | `POST /api/jobs/sla-scan` (system) | `service_role` / system actor | FR-SLA-01 | TC-SLA-* |
| BR-MNT-01..05 | FR-PM-01/02 | J8 PM | `maintenance_schedules`, `pm-proofs` | `POST /api/pm/:id/complete` | Platform Admin, Facility Admin, Field Engineer | FR-PM-01/02 | TC-PM-* |
| BR-RPT-01..05 | FR-DASH-01 | J9 dashboard | read-only aggregate queries | `GET /api/dashboard` | role-scoped read | FR-DASH-01 | TC-DASH-* |
| BR-LK-04, BR-DIST-04 | FR-NOT-01 | all | `notifications` | Supabase Realtime + `GET /api/notifications` | own rows | FR-NOT-01 | TC-NOT-* |
| BR-ST-03, BR-RPT-05 | PRD G audit | all | `audit_log`, `equipment_status_history` | none (read only) | append-only trigger | FR-DIST-02, FR-LK-03 (audit logged) | TC-AUD-* |
| BR-DIST-03, BR-UFT-02, BR-PLT-03 | FR-FILE-01 | all | `file_attachments` + private buckets | `POST /api/files` | scope per owning entity | FR-FILE-01 | TC-FILE-* |
| Service utilization | BRD A.3, ADR 0007 | J10 reporting | `service_reports` (aggregate import) | `POST /api/reports/import` | Platform Admin | ADR 0007 | TC-REPORT-* |

`FR-AUTH-01/02` map to ADR 0004, `users` + `auth.users`, `/api/auth/*`, and TC-AUTH-01–06.

## 5. Blocking Issues

| ID | Severity | Issue | Unblock |
|---|---|---|---|
| B-01 | **P0** | Remote Supabase project `ihss` (`uitozuuuvypkqdnslsij`) runs a different prototype schema (55 applied migrations; `products`, `distribution_logs`, …). Local baseline has never been applied there. | Close `OPEN_DECISIONS.md` OD-01; take a backup; choose reset or new project. Do not apply the baseline to the remote project before this. |
| B-02 | **P0** | Database migrations, pgTAP tests, and RLS policies have not been executed on any environment. | Install Docker + Supabase CLI; run `supabase db reset`, `supabase db lint`, `supabase test db`; attach output here. |
| B-03 | P1 | Data residency: project region is `ap-northeast-1`, while `TECH_STACK` describes Indonesian locality requirements. | Close OD-02 with a written requirement or accepted exception. |
| B-04 | P1 | National BPS geography dataset, service-utilization source, and UAT schedule are unresolved. | Close OD-03, OD-04, OD-10. |
| B-05 | P1 | The CI database job has never run. GitHub-hosted runners normally include Docker, but the workflow is unverified until the first push. | Run the workflow once on GitHub Actions and record the result. |

## 6. Known Gaps (Intentional)

- No business modules: no dashboards, forms, ticket workflow, equipment UI, or authentication screens. Only the shell and `/api/health` exist.
- No REST endpoints beyond health. The API column in the traceability table names the planned contract; it is not implemented.
- `shadcn-vue` components are configured but not generated. UI primitives are added when the first real screen is built.
- No production credentials exist in the repository.

## 7. Pre-Merge Checklist

- [x] Type check passes.
- [x] Unit tests pass.
- [x] Production build passes.
- [x] Health endpoint responds.
- [x] Migration table order and RLS coverage checked statically.
- [ ] `supabase db reset` passes (blocked: B-02).
- [ ] `supabase db lint` passes (blocked: B-02).
- [ ] `supabase test db` passes 18 assertions (blocked: B-02).
- [ ] Remote schema decision recorded (blocked: B-01).
- [ ] Data-residency decision recorded (blocked: B-03).
- [ ] UAT participants and dates confirmed (blocked: B-04).

## 8. Final Status

**CONDITIONALLY READY.** The code and documentation foundation is complete and locally verified. Production readiness requires B-01 and B-02 to be closed, with the database test output attached as evidence. No P0 issue is silently accepted; both are recorded here and in `OPEN_DECISIONS.md`.
