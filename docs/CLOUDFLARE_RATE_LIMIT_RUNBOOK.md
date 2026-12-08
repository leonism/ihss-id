# Cloudflare Rate Limit Runbook (docs only)

No production deployment performed.

## Components
- App binding: `IHSS_RATE_LIMITER` service binding (`server/utils/rate-limit.ts`).
- Secret: `IHSS_RATE_LIMIT_HMAC_SECRET` (app only; never sent to limiter worker).
- Worker: `cloudflare/rate-limiter/` (`RateLimitCounter` Durable Object, SQLite migration `v1`).

## Prerequisites
- Wrangler authenticated for target Cloudflare account.
- Durable Object migration applied by Wrangler deploy.
- App Worker configured with service binding to `ihss-rate-limiter`.
- App secret `IHSS_RATE_LIMIT_HMAC_SECRET` set (same value across app instances).

## Verify (non-prod / dry-run)
- `npm run test -- tests/rate-limiter-worker.test.ts`
- `npm run test:worker` (pins Wrangler `4.171.1`; performs a local dry-run bundle only, no deployment)

## Rollback
- Revert app binding/secret config change.
- Keep DO migration; do not delete DO namespace with active data without approval.

## Notes
- Keys sent to limiter are HMAC-SHA256 hashes; raw identifiers/IPs are not sent.
- HMAC key rotation changes derived keys (effective limiter reset window).
