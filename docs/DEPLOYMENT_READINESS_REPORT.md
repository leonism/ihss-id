> **Historical snapshot notice (2026-12-09):** This report was originally written against the earlier `350c225` baseline and contains application findings that have since changed. The authentication/RBAC foundation, request security controls, and Cloudflare rate-limit integration have since been implemented and validated in repository CI. The live Supabase inventory has now been verified read-only. For the current source of truth, see [Phase 3.3 Live Supabase Audit](PHASE_3_3_REMOTE_SUPABASE_AUDIT.md) and [Issue #34](https://github.com/leonism/ihss-id/issues/34). Do not use the stale application or remote-inventory statements below as current facts.

# Deployment Readiness & Production Integration Audit

> **Status:** Audit/report only. **No remote Supabase changes made.**
> **Date:** 2026-12-08
> **Branch audited:** `main` @ `350c225889ae8cc453e7cbf1c026080d27da6030`
> **Working branch for this audit artifact:** `audit/deployment-readiness-20261208` (from `origin/main`)

## 1. Executive Summary

Clean-room CI is green for the canonical DB baseline and the minimal Nuxt shell. That is **not** production-readiness evidence.

- **Ready (repo/CI):** migrations apply cleanly on PostgreSQL 17, lint/pgTAP/schema-contract/seed-idempotency pass in GitHub Actions; app typecheck/unit/build pass.
- **Not ready (application):** only `app/pages/index.vue` and `server/api/health.get.ts` exist. No auth flow, no Supabase client, no middleware, no protected routes, no RBAC guards, no storage integration, no audit correlation path, no env validation.
- **Not ready (remote):** no read-only remote Supabase inspection performed in this session (no credentials/access). Remote migration-history divergence (historical: 51 remote records vs 16 canonical repo migrations) remains unresolved.
- **Overall:** **Not ready for deployment.** Conditionally ready only for a controlled engineering continuation (implement app integration + read-only remote reconciliation + approved reset/backup plan).

## 2. Verified Repository and CI Baseline

| Item | Evidence |
|---|---|
| Main HEAD | `350c225889ae8cc453e7cbf1c026080d27da6030` (`git rev-parse origin/main`) |
| Latest merged PR | PR #5 `Merge pull request #5 from leonism/codex/ihss-specification-completion` (350c225) |
| CI run (green) | https://github.com/leonism/ihss-id/actions/runs/48028547219 (main, 350c225, success) |
| CI run (in progress, same SHA) | https://github.com/leonism/ihss-id/actions/runs/48029666206 |
| App job | typecheck PASS, unit tests PASS, production build PASS |
| DB job | PG17 assertion PASS, db reset PASS, db lint PASS, pgTAP PASS, seed idempotency PASS, schema contract PASS |
| Canonical migrations | 16 files (`supabase/migrations/20261207090000_*`..`20261207091500_*`) |
| pgTAP | 2 files, 49 assertions (`database_contracts.test.sql` plan 26, `security_authorization.test.sql` plan 23) |
| Schema contract | `supabase/scripts/verify_schema_contract.sql` (enforceable) |

## 3. Application and Runtime Audit

### 3.1 Runtime surface (actual)

- `nuxt.config.ts`: minimal Nuxt 4 config, `runtimeConfig.public.appEnv` only. No Supabase runtime config, no security headers, no route rules.
- `server/api/health.get.ts`: returns static `{status,service,timestamp}`. No DB/storage/auth check.
- `app/pages/index.vue`: static shell page. No auth.
- No `server/middleware/`, no `app/middleware/`, no `server/utils/` Supabase client, no API modules.

### 3.2 Environment variables

Source: `.env.example`.

| Variable | Purpose | Public/server | Mandatory (prod) | Consumed | Validated | Finding |
|---|---|---|---|---|---|---|
| `NUXT_PUBLIC_APP_URL` | app URL | public | yes | not referenced in code | no | P2 missing validation/use |
| `NUXT_PUBLIC_APP_ENV` | env label | public | yes | config default only | no | P3 |
| `NUXT_PUBLIC_SUPABASE_URL` | Supabase URL | public | yes | not referenced | no | P1 required for integration |
| `NUXT_PUBLIC_SUPABASE_ANON_KEY` | anon key | public (by design) | yes | not referenced | no | P1 |
| `SUPABASE_SERVICE_ROLE_KEY` | privileged server key | server-only | conditional | not referenced | no | P0 if exposed; currently unused |
| `SUPABASE_DB_URL` | DB connection | server-only | ops only | not referenced | no | P1 secret handling risk |
| `SUPABASE_JWT_SECRET` | JWT secret | server-only | **should not be used by app** | not referenced | no | P1 remove/avoid; ADR 0005 uses `auth.uid()`/JWT via Supabase, not custom secret handling |
| bucket vars | storage bucket names | server/public? | yes | not referenced | no | P2 mismatch risk vs migrations |
| `SIGNED_URL_TTL_SECONDS` | signed URL TTL | server | yes | not referenced | no | P2 |
| Cloudflare/cron/email/sentry vars | ops | mixed | depends | not referenced | no | P2/P3 |

Findings: no runtime env schema validation; no server-only boundary enforcement in code; `.env.example` includes sensitive placeholders that must never be committed with values. No secrets found in tracked files by this audit.

### 3.3 Supabase client architecture

**Not implemented.** No browser/server Supabase client, no cookie/session handling, no middleware auth, no service-role server client boundary. P1 blocker.

### 3.4 Production build behavior

`npm run build` passes in CI. Nitro preset/output not explicitly configured for target deployment; Cloudflare deployment path not wired. No security headers, no CSP, no rate limiting, no structured logging. P2.

## 4. Authentication and RBAC Audit

### 4.1 Application layer

Not implemented. No login/logout, no Google OAuth flow, no session middleware, no route guards, no server-side role/facility checks. P0/P1 for deployment.

### 4.2 DB/RLS layer (canonical migrations)

Implemented in SQL (not runtime-verified in this session): `private` RLS helpers use `auth.uid()`; active-user checks; role/facility/jurisdiction scope; super-admin guard (`is_super_admin`, trigger); append-only audit/history; storage bucket/path policies. Evidence: migrations 909-915, schema contract, pgTAP 49 assertions (CI-green on main).

### 4.3 Role coverage

Roles present in schema/seed model: `FACILITY_ADMIN`, `FIELD_ENGINEER`, `PLATFORM_ADMIN`, `DINAS_KESEHATAN`, `KEMENKES`. Super-admin is protected subset of `PLATFORM_ADMIN` (`users.is_super_admin` + trigger), not a casual role.

### 4.4 Gaps

| Gap | Severity | Notes |
|---|---|---|
| No app authn/authz | P0 | all protected behavior absent |
| No server-side authorization boundary | P0 | cannot trust UI-only controls when built |
| Audit request_id/IP/UA not populated by trigger | P1 | columns exist; `write_audit_log()` does not set them |
| No MFA/bootstrap operational procedure executed | P1 | ADR 0009 requires controlled bootstrap; not implemented/verified |
| Inactive-user enforcement only in DB helpers | P2 | app must also enforce session denial |

## 5. Remote Supabase Inventory

**Blocked / not executed (read-only access unavailable).** No remote API/DB credentials available; no remote inspection performed.

Historical snapshot (from existing repo docs, not re-verified):
- Project ref `uitozuuuvypkqdnslsij`, name `ihss`, region `ap-northeast-1`, PG 17.11.
- ~51 remote migration records, 28 public tables, 22 auth users, 1 storage bucket, 0 objects, custom `audit` schema with partitions.

Required read-only inspection before deployment planning:
- `supabase_migrations.schema_migrations` (or equivalent) rows
- schemas/tables/views/functions/triggers/policies/grants/extensions
- Auth users/providers/config
- Storage buckets/objects/policies
- compare against clean-room schema from 16 canonical migrations

## 6. Migration Reconciliation Findings

| Item | Local | Remote (historical) | Risk | Treatment |
|---|---:|---:|---|---|
| Migration files/records | 16 canonical | 51 records | P0 | No reset/push/repair. Build full reconciliation matrix with read-only evidence. |
| Schema shape | 21 public tables, 16 enums, 8 buckets expected | 28 public tables, 1 bucket, `audit` schema | P0 | Classify legacy/managed/app-owned objects. |
| Auth users | seed/test only | 22 users | P1 | Preserve; do not delete. Data disposable does not authorize auth deletion. |
| `audit` schema | not in canonical migrations | exists (partitioned) | P1 | Treat as managed/legacy until classified; do not drop. |

**Prohibited:** `supabase db push`, `supabase db reset --linked`, `supabase migration repair`, remote SQL DDL/DML destructive ops, bucket/auth changes.

## 7. Storage and Audit Trail Findings

### Storage
- Canonical buckets (migrations 912/914): `evidence`, `pm-proofs`, `handover-docs`, `qr-codes`, `training-docs`, `service-reports`, `distribution-receipts`, `uji-fungsi-docs` (private).
- Remote historical: 1 bucket, 0 objects. P1 mismatch.
- No app upload/download code. No signed URL flow implemented. P1.

### Audit trail
- DB: `audit_log` append-only trigger + deny mutation trigger; trigger captures user/actor/action/table/record/before/after. P1 gap: request_id/ip/user_agent not populated.
- App: no audit middleware/context. P1.

## 8. Backup and Restore Readiness

No backup/restore executed. Required before any remote action:
- DB backup (schema + data) with verified restore test in isolated env.
- Migration history export.
- Auth config/user export (read-only).
- Storage bucket config + object manifest.
- Functions/triggers/policies/extensions/custom schemas (`audit`, `private`) included.
- Restore verification checklist (counts, constraints, RLS, auth, storage metadata).

## 9. Deployment and Rollback Plan (proposed, not executed)

1. Read-only remote inventory + reconciliation matrix approval.
2. Backup + restore verification in isolated environment.
3. Explicit approval gate (project ref, scope, backup proof, maintenance window).
4. Reconcile migration history strategy (reviewed separately) — no blind repair.
5. Apply reviewed migration plan (not `db push`/`reset --linked`).
6. Configure/verify Auth providers and Storage buckets (approved only).
7. Bootstrap super-admin/MFA (controlled procedure).
8. Deploy app with validated env.
9. Run read-only smoke tests first; approved write tests with test accounts only.
10. Rollback: app rollback first; DB rollback only via backup/PITR/forward-fix per change type.

## 10. Production Smoke-Test Matrix (spec)

| ID | Area | Role | Action | Expected | Evidence |
|---|---|---|---|---|---|
| SMK-AUTH-001 | Auth | anon | open protected route | redirect/login required | screenshot/HTTP |
| SMK-AUTH-002 | Auth | valid user | Google login | session created, active user only | session + audit |
| SMK-AUTH-003 | Auth | inactive user | login | denied | HTTP/audit |
| SMK-RBAC-001 | RBAC | FACILITY_ADMIN | read other facility equipment | denied | API/DB result |
| SMK-RBAC-002 | RBAC | PLATFORM_ADMIN | admin action | allowed per matrix | API/audit |
| SMK-RBAC-003 | RBAC | non-super-admin | set is_super_admin | denied | DB error |
| SMK-APP-001 | App | auth user | dashboard/list | loads, scoped | screenshot |
| SMK-FILE-001 | Storage | authorized | upload/download receipt | signed URL, scoped | object+metadata |
| SMK-AUDIT-001 | Audit | admin | privileged mutation | audit row created | DB row |
| SMK-OPS-001 | Ops | anon | /api/health | 200 ok | HTTP |

Read-only-safe now: SMK-OPS-001, unauthenticated route checks once routes exist. All others require implemented app + approved test accounts/data.

## 11. Issues Fixed

Phase 2 safe repo fixes (no remote changes):
- Runtime env validation added (`server/utils/runtime-env.ts`, `server/plugins/env-check.ts`, `tests/runtime-env.test.ts`).
- `.env.example` hardened (removed `SUPABASE_JWT_SECRET`, added missing canonical bucket vars, clarified server-only).
- `nuxt.config.ts` baseline security headers + explicit runtimeConfig keys.
- Manual guarded no-op deploy workflow added (`.github/workflows/production-deploy.yml`).
- Remediation/config/reconciliation/release docs added.

## 12. Outstanding Blockers and Risks

| ID | Sev | Description | Impact |
|---|---|---|---|
| BLK-001 | P0 | Remote Supabase not inspected read-only this session | cannot reconcile/deploy |
| BLK-002 | P0 | Migration history divergence (51 remote vs 16 local, historical) | reset/push unsafe |
| BLK-003 | P0 | App auth/RBAC/storage/audit integration not implemented | no deployable product |
| BLK-004 | P1 | Audit correlation fields not populated by trigger | incomplete audit evidence |
| BLK-005 | P1 | Env validation / secret handling not implemented | runtime/security risk |
| BLK-006 | P1 | Backup/restore not verified | no safe recovery |
| BLK-007 | P2 | Production hardening missing (headers/rate limit/logging/health depth) | ops risk |

## 13. Files Created or Modified

- `docs/DEPLOYMENT_READINESS_REPORT.md`
- `docs/REMEDIATION_REGISTER.md`
- `docs/MIGRATION_RECONCILIATION_MANIFEST.md`
- `docs/PRODUCTION_CONFIG_REFERENCE.md`
- `docs/RELEASE_CANDIDATE_CHECKLIST.md`
- `server/utils/runtime-env.ts`
- `server/plugins/env-check.ts`
- `tests/runtime-env.test.ts`
- `.env.example`
- `nuxt.config.ts`
- `.github/workflows/production-deploy.yml`

## 14. Commits and GitHub Actions Results

- Audit branch: `audit/deployment-readiness-20261208` (no code changes). 
- Baseline verified: main `350c225`, CI run 48028547219 success (PG17/lint/pgTAP/seed/schema-contract/app checks all green).

## 15. Final Deployment Readiness Assessment

**Not ready for deployment.**

Clean-room CI is green for the canonical schema baseline, but remote reconciliation is unverified, app integration is not implemented, and no backup/restore/approval gate exists. Next safe step: read-only remote Supabase inspection + migration reconciliation matrix + backup/restore rehearsal in isolated environment.
