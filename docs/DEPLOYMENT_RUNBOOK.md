# Deployment and Rollback Runbook

> **Scope:** isolated staging deployment and rollback. Production deployment is explicitly out of scope and remains blocked.
> **Prerequisites:** [`STAGING_ENVIRONMENT.md`](STAGING_ENVIRONMENT.md) §7 is complete; the `staging` GitHub Environment exists with required reviewers.
> **No production action is authorised by this document.**

## 1. What can be deployed

| Target | Worker | Config | Gate |
|---|---|---|---|
| Staging rate limiter | `ihss-rate-limiter-staging` | `cloudflare/rate-limiter/wrangler.staging.jsonc` | GitHub `staging` Environment |
| Staging application | `ihss-staging` | generated `.output/server/wrangler.json`, rewritten by `scripts/prepare-staging-worker-config.mjs` | GitHub `staging` Environment |
| Production application | `ihss` | `wrangler.jsonc` | **Blocked.** No production deployment in this phase. |
| Production rate limiter | `ihss-rate-limiter` | `cloudflare/rate-limiter/wrangler.jsonc` | **Blocked.** |

## 2. Staging deployment (manual workflow)

Workflow: `.github/workflows/staging-deploy.yml` (`workflow_dispatch` only).

1. Confirm the staging Supabase project exists, migrations are applied, and its ref is not `uitozuuuvypkqdnslsij`.
2. Confirm GitHub Environment `staging` has:
   - variables: `STAGING_APP_URL`, `STAGING_SUPABASE_URL`, `STAGING_SUPABASE_ANON_KEY`
   - secrets: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `STAGING_SUPABASE_SECRET_KEY`, `STAGING_RATE_LIMIT_HMAC_SECRET`
3. Run the workflow with `confirm_target=STAGING`.
4. The workflow performs, in order: guard, install, lint, typecheck, tests, build, staging config rewrite, both dry-runs, rate-limiter deploy, application deploy, secret set, smoke tests.

### 2.1 What the config rewrite enforces

`scripts/prepare-staging-worker-config.mjs`:

- requires `NUXT_PUBLIC_APP_ENV=staging`;
- requires an `https` app URL;
- requires a hosted `*.supabase.co` URL that does **not** contain the production project ref;
- rewrites the Worker name to `ihss-staging`;
- rewrites the `IHSS_RATE_LIMITER` service binding to `ihss-rate-limiter-staging`;
- injects the public staging vars;
- refuses to write a config containing the production project ref.

### 2.2 Order matters

Deploy the rate limiter **before** the application. The application's Durable Object namespace is created by the rate-limiter Worker's `v1` migration. If the application deploys first, auth requests fail closed with `503 DEPENDENCY_UNAVAILABLE` until the binding resolves.

### 2.3 Secrets

`wrangler secret put` requires the Worker to exist. The workflow deploys the application first, then sets `SUPABASE_SECRET_KEY` and `IHSS_RATE_LIMIT_HMAC_SECRET`. Until both secrets are set, protected auth routes fail closed. This is expected.

## 3. Manual equivalent (no CI)

Use only with staging credentials in the shell, never production.

```bash
export CLOUDFLARE_API_TOKEN=...        # staging-scoped
export CLOUDFLARE_ACCOUNT_ID=...
export STAGING_APP_URL=https://...
export STAGING_SUPABASE_URL=https://<staging-ref>.supabase.co
export STAGING_SUPABASE_ANON_KEY=...

npm ci
npm run build
node scripts/prepare-staging-worker-config.mjs
npx wrangler deploy --dry-run --config .output/server/wrangler.json
npx wrangler deploy --config cloudflare/rate-limiter/wrangler.staging.jsonc
npx wrangler deploy --config .output/server/wrangler.json
printf '%s' "$SUPABASE_SECRET_KEY" | npx wrangler secret put SUPABASE_SECRET_KEY --name ihss-staging
printf '%s' "$HMAC_SECRET" | npx wrangler secret put IHSS_RATE_LIMIT_HMAC_SECRET --name ihss-staging
```

## 4. Pre-deploy checks

- [ ] `npm run lint` passes.
- [ ] `npm run typecheck` passes.
- [ ] `npm run test` passes.
- [ ] `npm run build` passes.
- [ ] `npm run test:worker` passes.
- [ ] `npx wrangler deploy --dry-run --config .output/server/wrangler.json` passes.
- [ ] `npx wrangler deploy --dry-run --config cloudflare/rate-limiter/wrangler.staging.jsonc` passes.
- [ ] Staging Supabase migrations, lint, pgTAP, schema contract, and seed idempotency pass.
- [ ] `STAGING_SUPABASE_URL` does not contain `uitozuuuvypkqdnslsij`.

## 5. Post-deploy smoke tests

| ID | Request | Expected | Notes |
|---|---|---|---|
| SMK-OPS-001 | `GET /api/health` | `200 {"status":"ok","service":"ihss"}` | No auth required |
| SMK-AUTH-001 | `GET /api/v1/auth/session` without cookies | `401` | Confirms the API is live and not leaking a session |
| SMK-AUTH-002 | Login with a staging test user | `200`, session cookie, audit row | Manual |
| SMK-AUTH-003 | Login with a wrong password | `401`, generic message, `LOGIN_FAILURE` audit row | Manual |
| SMK-AUTH-004 | 6 rapid failed logins | `429` with `Retry-After` | Proves the service binding and DO |
| SMK-RBAC-001 | Facility Admin reads another facility's equipment | Denied | Manual |
| SMK-AUDIT-001 | Ordinary Platform Admin reads another user's audit rows | Denied | Manual |
| SMK-AUDIT-002 | Super admin reads audit rows | Allowed | Manual |
| SMK-FILE-001 | Upload and signed download in `evidence` | Allowed in scope, denied out of scope | Manual |
| SMK-SEC-001 | `GET /api/v1/auth/session` with a forged Origin on POST | `403` | CSRF/origin guard |

If Cloudflare Access protects the staging hostname, `curl` smoke tests need an Access service token (`CF-Access-Client-Id` / `CF-Access-Client-Secret`). Without those headers, the checks return the Access login response, not the application. Record which mode was used.

## 6. Rollback

### 6.1 Application Worker

1. Identify the last good version: `npx wrangler deployments list --name ihss-staging`.
2. Roll back: `npx wrangler rollback --name ihss-staging` (or redeploy the previous commit with the same staging config transform).
3. Re-run SMK-OPS-001 and SMK-AUTH-001.

### 6.2 Rate-limiter Worker

1. Roll back the Worker code with `npx wrangler rollback --name ihss-rate-limiter-staging`.
2. **Do not delete the Durable Object namespace.** It holds live rate-limit windows. Deletion is a separate, approved operation.
3. If the limiter is unavailable, the application fails closed with `503`. Do not disable fail-closed behaviour to restore traffic.

### 6.3 Database

- Staging schema fixes are forward-only migrations.
- A destructive rollback requires a verified staging backup and an explicit owner approval.
- Never run `supabase migration repair`, `db reset --linked`, or destructive SQL against a shared environment as a rollback shortcut.

### 6.4 Secret rotation during an incident

Rotating `IHSS_RATE_LIMIT_HMAC_SECRET` changes all derived limiter keys and effectively resets active windows. Announce it, rotate in the Worker, and watch for a short spike in allowed attempts.

## 7. Production boundary

The repository's production workflow (`.github/workflows/production-deploy.yml`) is a guarded no-op. It validates two confirmation inputs and performs no deployment and no remote Supabase change.

Do not:

- run `wrangler deploy` with `wrangler.jsonc` or `cloudflare/rate-limiter/wrangler.jsonc`;
- use production `CLOUDFLARE_API_TOKEN`, `SUPABASE_SECRET_KEY`, or `IHSS_RATE_LIMIT_HMAC_SECRET`;
- create production routes, DNS records, service bindings, or Durable Object migrations;
- run `supabase db push`, `db reset --linked`, or `migration repair` against the production project.
