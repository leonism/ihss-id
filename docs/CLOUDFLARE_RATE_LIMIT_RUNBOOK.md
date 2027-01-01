# Cloudflare Rate Limit Runbook

No production deployment performed.

## Components

- Secret: IHSS_RATE_LIMIT_HMAC_SECRET (application Worker only; never sent to the Durable Object).
- Staging: `ihss-id` hosts `IHSSRateLimitCounter` as a SQLite Durable Object and points only to staging Supabase.
- Production: `ihss` will host the same Durable Object alongside the application when production deployment is separately authorized.
- Both app Workers export the class through `cloudflare/ihss-preset/entry.ts`; the binding is `IHSS_RATE_LIMIT_COUNTER`.

## Verify staging

- IHSS_DEPLOY_ENV=staging npm run build
- Confirm generated .output/server/wrangler.json names ihss-id, has IHSS_RATE_LIMIT_COUNTER, and contains the clean v1 SQLite class migration.
- npx wrangler deploy --dry-run --config .output/server/wrangler.json
- npm run test -- tests/rate-limiter-worker.test.ts

## Verify production package without deploying

- `npm run test:worker` builds the staging application Worker and runs a Wrangler dry-run against its embedded Durable Object configuration.

## Rollback

- Revert the staging app binding and rate-limit routing changes.
- Keep Durable Object migrations; do not delete a namespace with active data without explicit approval.
- Do not deploy to production or change production data as part of a staging rollback.

## Notes

- Keys sent to the Durable Object are HMAC-SHA256 hashes; raw identifiers/IPs are not sent.
- HMAC key rotation changes derived keys and effectively resets the limiter window.
- The previous staging app and helper Workers are retained temporarily for rollback until `ihss-id` passes live validation.
