# IHSS-ID Staging Acceptance Status

**Snapshot date:** 2027-01-01  
**Architecture update:** PR #72 is consolidating staging onto the existing `ihss-id` Worker with an embedded Durable Object. This change is not yet deployed or merged.
**Scope:** repository branch `dev` and isolated staging only. Production resources, production database, production DNS and `main` are explicitly out of scope.

## Executive status

The currently deployed legacy staging topology still consists of `ihss-id-staging` plus the private `ihss-rate-limiter-staging` helper. PR #72 is being updated to use the existing, currently empty `ihss-id` Worker as the staging application Worker and embed the rate limiter as a SQLite Durable Object. The old Workers are being retained only for rollback until the new Worker passes live validation.

**Staging acceptance is not complete.** The target `ihss-id` Worker has not yet been deployed with the application. The Supabase server key is absent from that Worker and from the deployment workflow's available secrets. The first super-admin has not been provisioned. Authenticated end-to-end flows, MFA enrollment, RBAC with real users and user-dependent UAT fixtures remain unverified.

## Merged work

| PR | Status | Result |
|---|---|---|
| #63 | Merged | Allows explicitly opted-in staging bootstrap while keeping production bootstrap separately guarded. |
| #65 | Merged | Adds role-scoped operational dashboard counts using caller JWT and existing RLS. |
| #66 | Merged | Pins `search_path` on three storage-path helper functions and adds pgTAP coverage. |
| #67 | Merged | Records staging acceptance status and remaining blockers. |
| #68 | Merged | Deploys the private `ihss-rate-limiter-staging` Worker before the application Worker and provisions its isolated SQLite Durable Object namespace. |
| #69 | Merged | Reuses existing runtime secrets from Worker/GitHub configuration and fails closed if the Supabase server key is absent. |
| #70 | Merged | Generates and persists the staging-only HMAC secret before the server-key gate. |

PR #64, the temporary one-time bootstrap endpoint, was closed without merging. The active staging Worker was redeployed from `dev`, so that temporary endpoint is no longer part of the deployed application.

## Staging resources

- Current legacy staging application Worker: `ihss-id-staging` (temporary rollback only)
- Current legacy helper Worker: `ihss-rate-limiter-staging` (temporary rollback only)
- Target staging application Worker: `ihss-id` (currently an empty placeholder; not yet deployed with the application)
- Target staging URL: https://ihss-id.gerryleonugroho.workers.dev/
- Supabase project: `ihss-id-staging`
- Supabase project ref: `wkrtnuovjgvwjctuilnh`
- Supabase region: Singapore (ap-southeast-1)
- Production project ref `uitozuuuvypkqdnslsij` was not accessed or modified.

## Latest deployment and smoke checks

The latest staging deployment successfully:
- Built and uploaded the application Worker.
- Deployed the separate staging rate-limiter Worker and its Durable Object namespace.
- Verified that the application service binding targets `ihss-rate-limiter-staging`.
- Verified the staging HMAC secret binding by name only.

The application health endpoint returned HTTP 200. The readiness gate did not pass because the Supabase server key is missing. The latest workflow stopped before running the remaining login, session and dashboard smoke checks.

The previous post-PR-66 baseline passed `/api/ready`, `/login`, unauthenticated dashboard redirect and unauthenticated session checks. Those results are historical and are not claimed as the latest deployment result.

## Staging data

Verified counts after the safe seed imports:

| Dataset | Rows |
|---|---:|
| Regions | 5 |
| Roles | 5 |
| Equipment categories | 3 |
| Facilities | 10 |
| Equipment | 20 |
| Maintenance schedules | 12 |
| Auth users | 0 |
| Application users | 0 |

The Auth-backed user seed and user-dependent UAT fixtures were not imported. Direct insertion into `auth.users` was rejected by connector safety controls and was not bypassed. The connected Supabase tools expose database operations but no supported Auth Admin user-creation action. No user or profile has been fabricated. Ticket, distribution, notification and workflow UAT fixtures that require users remain pending.

## Runtime secrets

- `IHSS_RATE_LIMIT_HMAC_SECRET` is configured on the legacy `ihss-id-staging` Worker. The new `ihss-id` target has no secrets yet; its deployment workflow can generate a fresh HMAC secret.
- Neither `SUPABASE_SECRET_KEY` nor `SUPABASE_SERVICE_ROLE_KEY` is present on the target `ihss-id` Worker.
- Neither server-key value is available as a GitHub Actions secret.
- No API token was created or rotated.

The deployment workflow will reuse an existing `SUPABASE_SECRET_KEY` or `SUPABASE_SERVICE_ROLE_KEY` if it is already configured on `ihss-id` or supplied as an existing GitHub Actions secret. Until then, the workflow fails closed before replacing the current application deployment.

## Database and security

- 36 repository migration names and 36 staging migration names match.
- The first 35 staging migration version identifiers differ from their original repository filename versions because earlier migrations were applied through the connected migration tool, which assigned its own timestamps. The latest storage-helper migration is aligned at version `20261226121247`.
- Do not run linked `supabase db push` or automated migration replay until the historical version mapping is repaired using the supported Supabase CLI migration-repair procedure. No direct edits to the internal migration-history table were made.
- Supabase critical security issue check: none reported.
- Three mutable-search-path warnings were removed by migration `20261226121247` and verified on staging.
- 22 authenticated-executable SECURITY DEFINER RPC warnings remain. They were reviewed as intentional caller-JWT RPC entry points with function-level active-user, role, facility/scope, state-transition or super-admin guards and pinned empty `search_path`. The review is documented in `SECURITY_ADVISOR_TRIAGE.md`. They should not be indiscriminately revoked because application workflows call these RPCs with caller identity.
- Other performance findings remain separately triaged: 14 unindexed foreign keys, 1 RLS init-plan warning, 9 multiple-permissive-policy warnings and 47 unused-index notices. No bulk index or policy changes were made without query-plan evidence.

## Remaining acceptance work

1. Make the existing Supabase server key available to the `ihss-id` staging deployment as `SUPABASE_SECRET_KEY` or `SUPABASE_SERVICE_ROLE_KEY`. This does not require creating an API token. The deployment workflow will detect it automatically.
2. Provision the first staging super-admin through a supported Auth Admin path. Do not insert directly into `auth.users` or weaken the bootstrap guard.
3. Complete first login, mandatory password change, MFA enrollment and super-admin session validation.
4. Run authenticated RBAC and facility/jurisdiction-scope tests for all five application roles.
5. Import user-dependent UAT fixtures through the supported application/Auth flow.
6. Exercise complete operational workflows: equipment, distribution receipts, commissioning, PM completion, fault tickets, notifications and audit history.
7. Resolve the business/data decisions in `OPEN_DECISIONS.md`, including authoritative BPS source, utilization KPI definition, scheduled reminders, email delivery, UAT sign-off and export-job behavior.
8. Repair historical migration version divergence before any linked CLI migration push or production promotion.
9. Complete independent security review, backup/restore rehearsal and production release approval.

## Execution constraints

The user has asked to avoid browser automation and further API-token creation. That preference is being honored. No API token was created, no secret value was requested in chat, and no direct Auth-table insert was attempted. Authenticated acceptance remains blocked until a supported Auth Admin path and the staging Supabase server key are available.

## Explicit non-claims

This snapshot does not claim zero bugs, full UAT acceptance, authenticated UI acceptance, production readiness, production migration readiness or production deployment. No production resources were changed.
