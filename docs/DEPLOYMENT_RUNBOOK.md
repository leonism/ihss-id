# Deployment Runbook

**Status: controlled-runbook template; production deployment is not authorized by this document.**  
**Current workflow:** `.github/workflows/production-deploy.yml` is a manual confirmation guard that intentionally performs no deployment and no hosted Supabase changes.

## 1. Scope and topology

The application runtime is Nuxt/Nitro on Cloudflare Workers. Supabase provides PostgreSQL/Auth/Storage. Authentication rate limiting runs as a SQLite-backed Durable Object embedded in each application Worker. Staging uses the existing `ihss-id` Worker; the production application Worker will use the same embedded design when production deployment is separately authorized.

Repository target references:
- `wrangler.jsonc` for the application Worker;
- `docs/PRODUCTION_CONFIG_REFERENCE.md` for runtime bindings and secret names;
- `docs/ENV_REFERENCE.md` for the environment variable inventory.

These files define the target topology. They do not prove that production resources, secrets, routes, Durable Object namespaces or service bindings exist.

For IHSS staging, the deployment path is the repository's `.github/workflows/staging-deploy.yml`: it builds the application Worker, validates the embedded Durable Object configuration, performs a Wrangler dry-run, provisions only already-available runtime secrets, and then deploys and smoke-tests `ihss-id`. The legacy Cloudflare Workers Builds trigger on `ihss-id` was removed because it referenced a build token belonging to another project. No replacement token or trigger is required. Production remains on its separately guarded no-op workflow.

## 2. Environment separation

| Environment | Purpose | Data and credentials |
|---|---|---|
| Development | Local engineering | Synthetic/local Supabase only; no production service key |
| CI | Automated validation | Disposable PostgreSQL 17/Supabase fixtures and synthetic credentials |
| Staging/UAT | Integration and business acceptance | Separate project/resources, approved synthetic or masked UAT data, distinct credentials |
| Production | Approved service delivery | Existing approved Supabase project and production Cloudflare resources only after gates |

Never reuse production service-role keys, DB passwords, owner signing keys, or Cloudflare deploy tokens in development or CI. Do not put secrets in `NUXT_PUBLIC_*` variables, logs, artifacts, pull-request comments, or this repository.

## 3. Preconditions before any real deployment

A deployment operator must have all of the following recorded:

- Accepted Phase 4 product scope, or an explicit product-approved deferral for every incomplete module.
- Approved release commit SHA and successful exact-head CI run.
- Reviewed dependency audit and production build artifact.
- Separate staging and production Cloudflare environments and named resource owners.
- Least-privilege Cloudflare deployment identity, stored as a protected environment secret.
- Verified application Worker configuration, embedded Durable Object export, and environment-specific Durable Object migration history.
- Verified runtime configuration per `PRODUCTION_CONFIG_REFERENCE.md`, without revealing secret values.
- Supabase remote migration reconciliation approved under OD-01/OD-14. No blind `db push`, linked reset, migration repair, or destructive SQL.
- Approved backup, restore evidence, rollback authority and recovery objectives under OD-15/OD-16.
- UAT/pilot sign-off, operational support contacts, alert routing and change window.
- Security and privacy approval, including Storage retention and legal-hold requirements.

If any item is missing, deployment status is **NO-GO**.

## 4. Pre-deployment verification

1. Confirm the target environment and exact Git commit independently.
2. Confirm the associated GitHub Actions run is complete and all required jobs succeeded.
3. Confirm the application Worker configuration exports and binds `IHSSRateLimitCounter` directly; no separate service Worker is required.
5. Confirm required runtime secret names are configured through the platform secret mechanism. Verify presence without printing values.
6. Confirm the deployed Supabase project reference and actual region through an approved read-only check.
7. Confirm hosted schema and migration state match the approved reconciliation manifest.
8. Confirm the backup set, manifest hashes and restore evidence are available to the authorized recovery owner.
9. Confirm smoke tests target only approved staging or test identities and synthetic records.
10. Record operator, reviewer, change ID, start time, planned verification, rollback authority and communications channel.

## 5. Deployment execution

The repository does not yet contain an approved, executable production promotion pipeline. The current workflow is deliberately a no-op. No production deployment command is provided here until the target account, protected environment, deploy permissions, resource identifiers, and owner approval are verified.

For the current workflow, the manual inputs are guard acknowledgements only. Passing them does not deploy code or authorize database changes.

## 6. Post-deployment verification (staging first)

Record each result, timestamp and commit/environment pair:

- Application route and asset delivery.
- `GET /api/health` liveness behavior.
- `GET /api/ready` configuration-readiness behavior: it checks required URL/configuration values and Cloudflare binding presence, returns only ready/not-ready, and never returns secret values or missing-key details.
- Remember that `/api/ready` performs no network calls and does not prove that Supabase or the rate-limiter service is reachable. Perform separate approved staging smoke tests for dependency connectivity.
- Login/logout/session refresh with a designated staging account.
- MFA enforcement for super-admin test identity.
- Positive and negative RBAC/RLS cases across roles and facility/jurisdiction scopes.
- Rate-limiter binding behavior, including allowed, limited and dependency-unavailable paths.
- Storage upload/download authorization using synthetic evidence.
- Audit event creation and request correlation for approved test mutations.
- Notification/job processing where the relevant workstream has been implemented.
- Error rate, latency, Worker exceptions and resource consumption.
- No secrets, tokens, credentials or personal data in logs or artifacts.

A health endpoint returning HTTP 200 alone is not acceptance of the application or its dependencies.

## 7. Rollback and abort

Abort immediately on wrong target, configuration drift, failed migrations, RLS/auth regression, missing rate-limit service, secret exposure, unexpected data mutation, failed smoke test, or loss of observability.

The change owner decides whether to stop traffic, revert the application Worker version, pause rollout, or invoke the approved recovery procedure. Database rollback must follow the reviewed change-specific recovery plan; do not assume reversing an application deployment reverses database changes.

Record the incident/change identifier, exact before/after commit and Worker version identifiers, observed failure and time, decision-maker and rollback authority, actions taken, verification evidence, data-integrity follow-up and communications.

Do not perform remote data restore or schema repair outside the separately approved backup/recovery runbook.

## 8. Required release record

| Field | Value |
|---|---|
| Change/release ID | To be assigned by change owner |
| Environment | Development / CI / Staging / Production |
| Git commit SHA | Exact SHA |
| CI run URL | Exact run |
| App Worker version | Record after approved deploy |
| Embedded Durable Object migration | Record after approved deploy |
| Supabase project ref/region | Verify independently; no secrets |
| Operator/reviewer | Named and approved |
| Backup manifest reference | Restricted artifact reference, not a public link |
| UAT/pilot sign-off | Approval record |
| Rollback authority | Named owner |
| Outcome | GO / NO-GO / ROLLED BACK |
