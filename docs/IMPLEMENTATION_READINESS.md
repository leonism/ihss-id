# Implementation Readiness

> **Status:** READY WITH CONDITIONS — the schema and auth foundation are implemented and CI-gated; business modules and hosted reconciliation are not.
> **Date:** 2026-12-09
> **Baseline:** `c0b9f6bbe3e8c11b7ba195a89912068fc5ac6731`
> **Verdict rule:** READY requires executed database evidence and an exact-head green CI run. Do not claim READY from a previous run after code, config, or test changes.

## 1. Verdict

| Area | Status | Evidence |
|---|---|---|
| Documentation set | Reconciled | 37 docs + 10 ADRs; relative links checked |
| Schema baseline (authored) | Ready for validation | 23 migrations, 21 tables, 16 enums, 8 buckets, 104 pgTAP assertions |
| Schema baseline (executed) | CI-gated, not executed on this host | GitHub Actions database job: PG17 assert, reset, lint, pgTAP, seed idempotency, schema contract |
| Auth and session | Implemented | 13 API endpoints (12 under /api/v1 plus health), server RBAC, CSRF/origin guard, audit persistence |
| Rate limiting | Implemented, mock-tested | Service binding, HMAC keys, Durable Object |
| Business modules | **Not implemented** | No equipment, distribution, testing, training, handover, ticket, PM, file, or report route |
| Staging | Specified, not created | [`STAGING_ENVIRONMENT.md`](STAGING_ENVIRONMENT.md) |
| Production | **Blocked** | OD-01/OD-02, no verified backup, no approved reconciliation |

## 2. Executed evidence (this host)

Commands run on 2026-12-09 with Node `v22.23.5`, npm `10.5.0`:

| Check | Command | Result |
|---|---|---|
| Lint | `npm run lint` | pass |
| Type check | `npm run typecheck` | pass |
| Unit tests | `npm run test` | pass, 15 files, 83 tests |
| Production build | `npm run build` | pass |
| Worker dry-run (limiter) | `npm run test:worker` | pass |
| Worker dry-run (app, generated config) | `wrangler deploy --dry-run --config .output/server/wrangler.json` | pass |
| Worker dry-run (staging limiter) | `wrangler deploy --dry-run --config cloudflare/rate-limiter/wrangler.staging.jsonc` | pass |
| Prod dependency audit | `npm audit --omit=dev` | pass, 0 vulnerabilities |

Not executed on this host: `supabase start`, `db reset`, `db lint`, `test db`, seed idempotency, schema contract. Docker is unavailable. These run in the CI database job.

## 3. Schema truth

21 tables:

`regions`, `facilities`, `roles`, `users`, `user_jurisdictions`, `engineer_facility_assignments`, `equipment_categories`, `equipment`, `distributions`, `distribution_items`, `functional_tests`, `trainings`, `handovers`, `fault_tickets`, `ticket_messages`, `downtime_records`, `maintenance_schedules`, `notifications`, `file_attachments`, `equipment_status_history`, `audit_log`.

23 migrations, ordered `20261207090000`–`20261208015000`:

| Range | Contents |
|---|---|
| `20261207090000`–`20261207091300` | 14 baseline migrations: enums through security hardening |
| `20261207091400` | OD-13 buckets, bucket/entity mapping, attachment identity guard |
| `20261207091500` | ADR 0009 super-admin column, helper, guard trigger |
| `20261207091600` | ADR 0005 inactive-user identity guard |
| `20261208010000`–`20261208015000` | Auth audit: anonymous `LOGIN_FAILURE`, read scope, constraint fixes, payload shape |

Behaviour verified by reading SQL only (execution is CI-gated):

- Equipment transitions are gated: `FUNCTIONAL_TEST` needs `LULUS`; `TRAINING` needs verified `LULUS`; `HANDOVER` needs passed training; `ACTIVE` needs a complete handover with three documents.
- `PENDING → ON_PROGRESS` needs a follow-up action; `ON_PROGRESS → SELESAI` needs a BA.
- PM completion creates one successor keyed by `(equipment_id, counter)`.
- Opening ticket work writes downtime; closing the ticket closes downtime once.
- Audit rows are append-only; update and delete are rejected.
- `users.is_super_admin` is guarded by `private.guard_super_admin_flag()`: no self-revoke, no last-super-admin removal, `PLATFORM_ADMIN` role required.
- Anonymous `LOGIN_FAILURE` rows are allowed only with `table_name='auth'`, `action='LOGIN'`, `actor_type='SYSTEM'`, null user/record, a request id, and a three-key payload with an allowed reason and a 64-hex fingerprint.

## 4. Authorization posture

Five roles: `FACILITY_ADMIN`, `FIELD_ENGINEER`, `PLATFORM_ADMIN`, `DINAS_KESEHATAN`, `KEMENKES`. Super-admin is a protected `PLATFORM_ADMIN` subset via `users.is_super_admin`.

| Layer | Control | Implemented |
|---|---|---|
| UI | Hides unavailable actions; not a security boundary | Partially (auth pages only) |
| Route middleware | Session, first-login, MFA gate | Yes |
| API | Session, permission, scope, canonical envelope | Yes for auth routes |
| RLS | Per-table predicates from `auth.uid()` | Yes (SQL, CI-gated) |
| Storage | Bucket/entity mapping plus owning-entity scope | Yes (SQL, CI-gated) |
| Rate limit | HMAC keys, service binding, Durable Object | Yes |
| Audit | Mandatory persistence for auth events; fail closed | Yes |

`audit.read` and `audit.export` are super-admin-only in the application, which is stricter than the database scope. Ordinary `PLATFORM_ADMIN` and `KEMENKES` can read their own `auth` audit rows plus approved shared reference rows; super admins read all.

## 5. Test coverage

| File | Assertions | Scope |
|---|---:|---|
| `supabase/tests/database_contracts.test.sql` | 26 | Tables, enums, buckets, grants, functions, triggers |
| `supabase/tests/security_authorization.test.sql` | 30 | Role/scope authorization, super-admin guard, append-only |
| `supabase/tests/audit_security.test.sql` | 42 | Audit constraints, payload shape, read scope, anonymous denial |
| `supabase/tests/rls_scope.test.sql` | 6 | Seeded facility/jurisdiction scope |
| **Total** | **104** | |

104 assertions are not proof of full RLS coverage. The negative-case matrix in [`RLS_MATRIX.md`](RLS_MATRIX.md) remains the coverage target.

## 6. Seed status

| Table | Authored expected rows |
|---|---:|
| `roles` | 5 |
| `regions` | 5 |
| `facilities` | 10 |
| `users` | 9 |
| `equipment` | 20 |
| `distributions` | 6 |
| `distribution_items` | 6 |
| `fault_tickets` | 5 |
| `maintenance_schedules` | 12 |

No count is verified on this host. Seeds run twice in CI for idempotency. They are UAT fixtures, not national BPS data (OD-03).

## 7. Blockers

| ID | Blocker | Unblock | Owner |
|---|---|---|---|
| B-01 | Hosted schema divergence (OD-01) | Read-only inventory, verified backup, restore rehearsal, reviewed manifest, explicit approval | Engineering + project owner |
| B-02 | Data residency verification (OD-02) | Record actual project region metadata | Project owner |
| B-03 | National BPS dataset absent (OD-03) | Approved release with checksum and sign-off | Data owner |
| B-04 | Utilization source absent (OD-04) | Approved source contract or defer KPI | Programme owner |
| B-05 | Business modules not implemented | Feature delivery against `API.md` | Engineering |
| B-06 | No staging environment | [`STAGING_ENVIRONMENT.md`](STAGING_ENVIRONMENT.md) §7 | Platform owner |
| B-07 | Audit row-trigger correlation (`request_id`/IP/UA) | Add enrichment or accept documented gap | Engineering |
| B-08 | SLA job and `AUTO_SLA` not implemented | Build idempotent job | Engineering |
| B-09 | No durable idempotency/export store (OD-11) | Schema decision and migration | Engineering |
| B-10 | Guidance hub has no persistence (OD-12) | Defer from v1 or approve schema | Product |
| B-11 | CI evidence unreadable in this session | Repository admin supplies exact-head run links | Repository admin |

OD-13 (distribution and functional-test evidence buckets) is **closed**: the migration and contract test exist.

## 8. Claims explicitly not made

1. No migration has run against a hosted Supabase project in this phase.
2. No RLS policy has been tested at runtime on this host.
3. No seeded count is verified on this host.
4. No KPI query exists.
5. No business feature module exists.
6. No production Auth user exists.
7. No deployment has occurred.
8. No load, performance, or penetration test has run.
9. No remote CI run is claimed green without a link.
10. No OpenAPI spec was generated.

## 9. Exit criteria for READY

1. CI database job passes on the exact release SHA (PG17, reset, lint, pgTAP, seed idempotency, schema contract).
2. CI application job passes on the same SHA.
3. Staging deployment completes and the smoke matrix in [`DEPLOYMENT_RUNBOOK.md`](DEPLOYMENT_RUNBOOK.md) §5 passes.
4. Durable Object reserve/expire/release and concurrency behaviour is proven in the Cloudflare runtime.
5. Auth MFA, recovery, and email flows are proven in staging.
6. Hosted production reconciliation is approved and executed per [`SUPABASE_RESET_RUNBOOK.md`](SUPABASE_RESET_RUNBOOK.md), with a verified backup and restore rehearsal.
7. Business modules ship behind the `API.md` contract with acceptance and security tests.
8. OD-01, OD-02, OD-03, OD-04, OD-09, OD-10, OD-11, and OD-12 are closed or explicitly deferred with owner sign-off.

Until then: **NOT READY for production; READY WITH CONDITIONS for staging provisioning.**
