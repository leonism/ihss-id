# Cloudflare Rate Limit Runbook

No production deployment performed.

## Components

- Secret: IHSS_RATE_LIMIT_HMAC_SECRET (application Worker only; never sent to the Durable Object).
- Staging: IHSS_RATE_LIMIT_COUNTER Durable Object binding inside ihss-id-staging; class exported from the custom Nitro preset entry at cloudflare/ihss-preset/entry.ts.
- Production: existing IHSS_RATE_LIMITER service binding to ihss-rate-limiter; unchanged by staging work.

## Verify staging

- IHSS_DEPLOY_ENV=staging npm run build
- Confirm generated .output/server/wrangler.json names ihss-id-staging, has IHSS_RATE_LIMIT_COUNTER, and contains the v3 SQLite class migration.
- npx wrangler deploy --dry-run --config .output/server/wrangler.json
- npm run test -- tests/rate-limiter-worker.test.ts

## Verify production package without deploying

- npm run test:worker performs a Wrangler dry-run against the production rate-limiter Worker config only.

## Rollback

- Revert the staging app binding and rate-limit routing changes.
- Keep Durable Object migrations; do not delete a namespace with active data without explicit approval.
- Do not change the production Worker or production Durable Object as part of a staging rollback.

## Notes

- Keys sent to the Durable Object are HMAC-SHA256 hashes; raw identifiers/IPs are not sent.
- HMAC key rotation changes derived keys and effectively resets the limiter window.
- The separate staging rate-limiter Worker is retained temporarily until the embedded binding is deployed and verified; only then may it be retired.
