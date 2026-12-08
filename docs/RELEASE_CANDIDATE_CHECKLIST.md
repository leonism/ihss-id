# Release Candidate Checklist

> **Current verdict:** NOT a production release candidate. Staging candidate only.
> **Baseline:** `c0b9f6bbe3e8c11b7ba195a89912068fc5ac6731`

## 1. Automated (CI, exact SHA)

- [ ] `npm ci` pass
- [ ] full dependency audit report uploaded (report-only)
- [ ] production dependency audit pass (`npm audit --omit=dev`, blocking)
- [ ] lint pass
- [ ] typecheck pass
- [ ] unit tests pass (15 files, 83 tests)
- [ ] production build pass
- [ ] rate-limiter Worker dry-run pass
- [ ] Supabase PG17 clean-room reset pass
- [ ] `supabase db lint` pass
- [ ] pgTAP pass (4 files, 104 assertions)
- [ ] seed idempotency pass (seed applied twice)
- [ ] schema contract pass (21 tables, 16 enums, 8 buckets, 11 functions, 8 triggers)

CI run URL for the exact SHA: ______________________ (must be filled by someone with repository access; do not claim green without it)

## 2. Staging environment

- [ ] Staging Supabase project exists and is not `uitozuuuvypkqdnslsij`
- [ ] Staging project region recorded (OD-02)
- [ ] PostgreSQL 17 verified
- [ ] All 23 migrations applied to staging only
- [ ] `supabase db lint`, pgTAP, schema contract, seed idempotency pass on staging
- [ ] Staging Auth: signup disabled, redirect URLs set, MFA enabled for the super-admin test
- [ ] Staging email provider and quota recorded (OD-09)
- [ ] `ihss-rate-limiter-staging` deployed with Durable Object migration `v1`
- [ ] `ihss-staging` deployed with `IHSS_RATE_LIMITER` → `ihss-rate-limiter-staging`
- [ ] Worker secrets set: `SUPABASE_SECRET_KEY`, `IHSS_RATE_LIMIT_HMAC_SECRET`
- [ ] `workers_dev` disabled or behind Cloudflare Access
- [ ] No production secret, project ref, bucket, route, or DNS used

## 3. Staging smoke tests

- [ ] `GET /api/health` → 200
- [ ] `GET /api/v1/auth/session` unauthenticated → 401
- [ ] Login with a test user → 200 and audit row
- [ ] Wrong password → 401 generic and `LOGIN_FAILURE` audit row
- [ ] Six rapid failures → 429 with `Retry-After`
- [ ] Cross-facility read denied
- [ ] Ordinary admin cannot read another user's audit rows
- [ ] Super admin can read audit rows
- [ ] In-scope upload/download allowed; out-of-scope denied
- [ ] Forged Origin on a POST → 403

## 4. Security isolation

- [ ] Staging secrets are environment-scoped, not repository-scoped
- [ ] PR workflows receive no staging or production secrets
- [ ] Staging deploy workflow requires the `staging` Environment and a manual `STAGING` confirmation
- [ ] Staging config transform refuses the production project ref
- [ ] No production Cloudflare resource was created or modified
- [ ] No hosted production Supabase action was executed

## 5. Backup and recovery

- [ ] Staging backup taken and checksum recorded
- [ ] Restore rehearsal in a disposable target passed
- [ ] Verification checklist in [`BACKUP_RESTORE_RUNBOOK.md`](BACKUP_RESTORE_RUNBOOK.md) §4 complete
- [ ] Production backup/rehearsal remains a separate approval gate

## 6. Approval gates

- [ ] Gate A: migration reconciliation and read-only production inventory
- [ ] Gate B: verified backup and restore rehearsal
- [ ] Gate C: staging environment approved and provisioned
- [ ] Gate D: staging smoke tests passed
- [ ] Gate E: production deployment approval (not requested in this phase)

No production deploy or migration without all gates and explicit owner approval.
