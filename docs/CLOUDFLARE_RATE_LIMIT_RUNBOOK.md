# Cloudflare Rate Limit Runbook

> **Status:** code and configuration verified by dry-run only. No Worker was deployed in this phase.
> Resource inventory: [`STAGING_ENVIRONMENT.md`](STAGING_ENVIRONMENT.md) §3.

## 1. Components

| Component | Location | Notes |
|---|---|---|
| App binding | `server/utils/rate-limit.ts`, `server/utils/cloudflare-env.ts` | Reads `IHSS_RATE_LIMITER` from the request-scoped Cloudflare context |
| App secret | `IHSS_RATE_LIMIT_HMAC_SECRET` | App only; never sent to the limiter |
| Limiter Worker | `cloudflare/rate-limiter/src/index.ts` | Validates payload, forwards to the Durable Object |
| Durable Object | `RateLimitCounter` | SQLite-backed, binding `LIMITERS`, migration tag `v1` |
| Config | `cloudflare/rate-limiter/wrangler.jsonc` (prod), `wrangler.staging.jsonc` (staging) | `workers_dev: false`, observability enabled |

## 2. Request contract

```json
{ "key": "<64 hex chars>", "token": "<16-128 chars>", "max": 5, "windowMs": 900000 }
```

- Exactly four keys; extra or missing keys are rejected with `400 invalid_request`.
- `key` must be a lowercase 64-character HMAC-SHA256 hex digest. Raw identifiers are rejected.
- `max` is an integer 1–1000. `windowMs` is an integer 1 s–1 h.
- Paths: `/reserve` and `/release`. Other paths return `404`.

## 3. Semantics

- `reserve` deletes expired rows, counts live rows, returns `429 {allowed:false,retryAfterSeconds}` when at the limit, otherwise inserts `(token, expires_at)` with `INSERT OR IGNORE`.
- `release` deletes the row for the token. Login releases on success; password recovery deliberately never releases, so attempts are counted even for unknown accounts.
- All SQL for one key runs in one Durable Object turn, so reservations for that key are serialized.
- Cross-key atomicity and global ordering are not claimed.

## 4. Failure behavior

| Condition | Result |
|---|---|
| No Cloudflare context and non-production Node | Allow (local development only) |
| Cloudflare context present, binding missing | `503 DEPENDENCY_UNAVAILABLE` |
| HMAC secret missing or shorter than 32 characters | `503 DEPENDENCY_UNAVAILABLE` |
| Trusted client IP missing in a Worker request | `503 DEPENDENCY_UNAVAILABLE` |
| Limiter returns a non-429 error | `503 DEPENDENCY_UNAVAILABLE` |
| Limiter returns 429 | `429 RATE_LIMITED` with `Retry-After` |

Do not weaken any row in this table to make a test pass. The fail-closed behavior is intentional.

## 5. Provisioning (staging, approval-gated)

1. Deploy the limiter first: `npx wrangler deploy --config cloudflare/rate-limiter/wrangler.staging.jsonc`.
2. Confirm the `v1` Durable Object migration is applied and the `LIMITERS` binding exists.
3. Deploy the app with `IHSS_RATE_LIMITER` bound to `ihss-rate-limiter-staging`.
4. Set `IHSS_RATE_LIMIT_HMAC_SECRET` on the app Worker.
5. Verify with the smoke tests in [`DEPLOYMENT_RUNBOOK.md`](DEPLOYMENT_RUNBOOK.md) §5.

Deploying the app before the limiter leaves auth failing closed. That is the expected, safe state.

## 6. Verification

```bash
npx wrangler deploy --dry-run --config cloudflare/rate-limiter/wrangler.staging.jsonc
npm run test -- tests/rate-limiter-worker.test.ts tests/rate-limit-worker.test.ts
```

Dry-run proves config shape only. Unit tests use an in-memory SQL mock and an injected clock. They do not prove real Durable Object SQLite behavior, isolation, or network semantics. Staging must prove:

- a reserve/release/expiry cycle against the real object;
- a parallel burst for one key does not exceed `max`;
- a stopped or misbound limiter produces `503`, not an allow.

## 7. HMAC rotation

- Rotating `IHSS_RATE_LIMIT_HMAC_SECRET` changes every derived key. Active windows effectively reset.
- Rotate in the app Worker secret; the limiter needs no change.
- Announce during an incident; watch for a short increase in allowed attempts.
- Never log the secret, the raw identifier, or the raw IP. Only hashes cross the service boundary.

## 8. Rollback

1. `npx wrangler rollback --name ihss-rate-limiter-staging`.
2. Keep the Durable Object namespace and its data; deleting it is a separate approved operation.
3. If rollback fails, the app stays fail-closed. Do not bypass the binding check.

## 9. Known limits

- No route or custom domain is declared; staging must disable `workers_dev` or use Cloudflare Access.
- The Durable Object stores one row per reservation token; high-cardinality abuse is bounded by the app-side key policy, not by the object.
- The limiter is not a WAF. It protects authentication and recovery attempts only.
