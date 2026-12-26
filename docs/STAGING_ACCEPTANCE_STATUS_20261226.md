# IHSS-ID Staging Acceptance Status

**Snapshot date:** 2026-12-27  
**Scope:** repository branch dev and isolated staging only. Production resources, production database, production DNS and main are explicitly out of scope.

## Executive status

The application is deployed to the isolated staging Worker and its unauthenticated health/readiness/login route checks pass. Core reference and operational seed data is present. The dashboard foundation and storage-helper search-path hardening are merged to dev.

**Staging acceptance is not complete.** The first super-admin account has not yet been provisioned, so authenticated end-to-end flows, MFA enrollment, RBAC behavior with real users, and user-dependent UAT fixtures remain unverified.

## Merged work

| PR | Status | Result |
|---|---|---|
| #63 | Merged | Allows explicitly opted-in staging bootstrap while keeping production bootstrap separately guarded. |
| #65 | Merged | Adds role-scoped operational dashboard counts using caller JWT and existing RLS. |
| #66 | Merged | Pins search_path on three storage-path helper functions and adds pgTAP coverage. |

PR #64 contains the temporary one-time super-admin bootstrap endpoint and remains open pending secure staging execution and end-to-end verification. It must not be merged.

## Staging resources

- Cloudflare Worker: ihss-id-staging
- Staging URL: https://ihss-id-staging.gerryleonugroho.workers.dev/
- Supabase project: ihss-id-staging
- Supabase project ref: wkrtnuovjgvwjctuilnh
- Supabase region: Singapore (ap-southeast-1)
- Production project ref uitozuuuvypkqdnslsij was not accessed or modified.

## Live staging checks

Latest dedicated staging deployment workflow completed successfully after PR #66:

| Check | Expected | Result |
|---|---:|---|
| /api/ready | HTTP 200 and status ready | Pass |
| /login | HTTP 200 | Pass |
| /dashboard without session | HTTP 302 redirect to /login | Pass |
| /api/v1/auth/session without session | HTTP 401 | Pass |

These are unauthenticated smoke checks. They do not substitute for a real-user login, MFA, role-scope or workflow acceptance run.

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

The Auth-backed user seed and user-dependent UAT fixtures were not imported. Direct insertion into auth.users was rejected by the connector's safety controls and was not bypassed. The current Supabase connection exposes database operations but no supported Auth Admin user-creation action. No user or profile has been fabricated in the database. Ticket, distribution, notification and workflow UAT fixtures that require users remain pending.

## Database and security

- 36 repository migration names and 36 staging migration names match.
- The first 35 staging migration version identifiers differ from their original repository filename versions because earlier migrations were applied through the connected migration tool, which assigned its own timestamps. The latest storage-helper migration is aligned at version 20261226121247.
- Do not run linked supabase db push or automated migration replay until the historical version mapping is repaired using the supported Supabase CLI migration-repair procedure. No direct edits to the internal migration-history table were made.
- Supabase critical security issue check: none reported.
- Three mutable-search-path warnings were removed by migration 20261226121247 and verified on staging.
- 22 authenticated-executable SECURITY DEFINER RPC warnings remain. They were reviewed as intentional caller-JWT RPC entry points with function-level active-user, role, facility/scope, state-transition or super-admin guards and pinned empty search_path. The review is documented in SECURITY_ADVISOR_TRIAGE.md. They should not be indiscriminately revoked because application workflows call these RPCs with caller identity.
- Other performance findings remain separately triaged: 14 unindexed foreign keys, 1 RLS init-plan warning, 9 multiple-permissive-policy warnings and 47 unused-index notices. No bulk index or policy changes were made without query-plan evidence.

## Remaining acceptance work

1. Provision the first staging super-admin through a supported Auth Admin path. Do not insert directly into auth.users or weaken the temporary bootstrap guard.
2. Complete first login, mandatory password change, MFA enrollment and super-admin session validation.
3. Run authenticated RBAC and facility/jurisdiction-scope tests for all five application roles.
4. Import user-dependent UAT fixtures through the supported application/Auth flow.
5. Exercise complete operational workflows end to end: equipment, distribution receipts, commissioning, PM completion, fault tickets, notifications and audit history.
6. Resolve the business/data decisions in OPEN_DECISIONS.md, including authoritative BPS source, utilization KPI definition, scheduled reminders, email delivery, UAT sign-off and export-job behavior.
7. Repair historical migration version divergence before any linked CLI migration push or production promotion.
8. Complete independent security review, backup/restore rehearsal and production release approval.

## Current execution constraint

The user has asked to avoid browser automation and further API-token creation. That preference is being honored. The available connected Supabase tools can query and migrate the database but do not provide Auth Admin account creation; the available Cloudflare API connection does not currently permit the guarded secret mutation needed by PR #64. No attempt will be made to bypass either platform's security controls. No additional credential is requested from the user. Staging work that does not depend on a real authenticated user can continue, but authenticated acceptance remains blocked until a supported Auth Admin execution path is available.

## Explicit non-claims

This snapshot does not claim zero bugs, full UAT acceptance, authenticated UI acceptance, production readiness, production migration readiness or production deployment. No production resources were changed.
