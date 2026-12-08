# Dependency Security Review

**Review date:** 2026-12-08  
**Scope:** npm dependency tree used by the IHSS Nuxt application and its build pipeline  
**Status:** One high-severity transitive dependency remains under explicit review

## Changes made

- Pin Nuxt to the patched 4.6.x line at `~4.6.4`. Nuxt 4.6.4 is the security release that includes fixes for multiple Nuxt/Nitro route-rule and server-rendering advisories.
- Pin Vite to `8.3.5`. Nuxt 4.6.4's declared Vite range permits later 8.x releases, but Vite 8.4.2 caused an SSR build failure (`INVALID_EXTERNAL_ID` involving `unctx`) in this repository. Vite 8.3.5 passes the current production build.
- Upgrade Vitest to `5.1.2` and happy-dom to `21.0.4`.
- Remove unused `@vue/test-utils`; the current test suite does not import it.
- Remove the direct `vue-router` dependency because Nuxt provides and manages the router dependency.
- Remove the unused `shadcn-vue` CLI package from the permanent dependency tree. The project configuration and shadcn-vue component-system direction are unchanged. Install a reviewed CLI version only when component generation is actually required.
- Override the vulnerable `readdir-glob` minimatch range to `minimatch@^11.0.8`, resolving to patched `11.0.11`.
- Pin the project Node baseline to `22.22.3`, matching the Nuxt package engine requirement.

## Verification

The regenerated lockfile was produced with lifecycle scripts disabled during lock generation, followed by a clean `npm ci`.

On the final reviewed PR head:

- Full npm audit: 1 high, 0 critical, 0 moderate, 0 low.
- Production-only npm audit (`npm audit --omit=dev`): 1 high, 0 critical, 0 moderate, 0 low.
- App CI: lint, typecheck, 14 unit-test files / 79 tests, Nuxt production build, and Wrangler dry-run passed.
- Database CI: PostgreSQL 17 clean reset, database lint, 4 pgTAP files / 104 assertions, seed idempotency, and schema-contract verification passed.

## Remaining high-severity dependency

The remaining finding is `tar@7.5.24`, pulled through:

```text
nuxt
└─ nitropack
   └─ @vercel/nft
      └─ @mapbox/node-pre-gyp@2.0.3
         └─ tar@7.5.24
```

The current `@mapbox/node-pre-gyp@2.0.3` manifest declares `tar: ^7.4.0`. Its implementation uses the Node stream interface from `tar.extract(...)`, piping streams and attaching stream events. The patched tar 8.x line changes the extraction API to promises and web streams and no longer provides the same Node stream interface.

For that reason, forcing `tar@8.x` through an npm override is not accepted as a safe remediation. It could break binary extraction and create a dependency tree that passes the audit but fails in actual install/runtime paths.

Relevant references:

- [node-tar advisory GHSA-mhqm-9wj8-w7r4](https://github.com/advisories/GHSA-mhqm-9wj8-w7r4)
- [node-tar advisory GHSA-25mm-r35j-6hgm](https://github.com/advisories/GHSA-25mm-r35j-6hgm)
- [@mapbox/node-pre-gyp v2.0.3 package manifest](https://github.com/mapbox/node-pre-gyp/blob/v2.0.3/package.json)
- [@mapbox/node-pre-gyp v2.0.3 extraction implementation](https://github.com/mapbox/node-pre-gyp/blob/v2.0.3/lib/install.js)

## Follow-up required

1. Determine whether the `@vercel/nft` / `@mapbox/node-pre-gyp` path is required for the project's selected Cloudflare deployment preset or is an unnecessary framework dependency for this deployment.
2. Track upstream support for a patched tar 7-compatible release or a compatible `@mapbox/node-pre-gyp` update.
3. If no upstream-compatible fix exists, evaluate replacing or excluding the dependency path with a reproducible Nuxt build and deployment test.
4. Keep the high finding visible in CI until a compatible fix is proven. Do not suppress it, downgrade the audit threshold, or force an incompatible major override.

No production deployment, hosted Supabase modification, Cloudflare binding change, secret update, or DNS change was performed as part of this review.
