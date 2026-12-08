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

## Cloudflare/Nitro reachability investigation

The repository uses Nuxt 4 with Nitro's `cloudflare_module` preset. The Nitro v2.14.0 source review confirms that:

- Nitro's Rollup external-dependency plugin imports `nodeFileTrace` from `@vercel/nft`.
- The plugin calls `nodeFileTrace` in its build-end hook unless external tracing is explicitly disabled.
- The Cloudflare module preset uses the same Nitro Rollup build pipeline. Therefore, `@vercel/nft` is a build-time dependency for this deployment target. Removing it or disabling tracing solely to clear the audit is not an acceptable workaround without a separate proof that the produced Worker bundle remains complete.

The vulnerable archive extraction API is not part of the normal NFT binary metadata lookup path inspected:

- NFT's binary locator imports `@mapbox/node-pre-gyp/lib/util/versioning.js` and `lib/util/napi.js`.
- NFT's analyzer statically evaluates the `find` helper. The `@mapbox/node-pre-gyp` main module registers command handlers and loads a command implementation only when a command is invoked.
- The `tar.extract()` calls are in `@mapbox/node-pre-gyp/lib/install.js`, the install-command implementation. The reviewed NFT analysis path does not import or invoke that command implementation.

This is a source-level reachability assessment, not a claim that the dependency is patched or that the entire build dependency tree is risk-free. The vulnerable `tar@7.5.24` package remains present in the full dependency graph and must remain visible in the full npm audit report.

Reviewed upstream source:
- [Nitro v2.14 Rollup externals plugin](https://github.com/nitrojs/nitro-v2/blob/main/src/rollup/plugins/externals.ts)
- [Nitro v2.14 Rollup configuration](https://github.com/nitrojs/nitro-v2/blob/main/src/rollup/config.ts)
- [Nitro v2.14 Cloudflare preset](https://github.com/nitrojs/nitro-v2/blob/main/src/presets/cloudflare/preset.ts)
- [NFT binary locators](https://github.com/vercel/nft/blob/main/src/utils/binary-locators.ts)
- [NFT analyzer](https://github.com/vercel/nft/blob/main/src/analyze.ts)
- [node-pre-gyp command registration](https://github.com/mapbox/node-pre-gyp/blob/v2.0.3/lib/node-pre-gyp.js)
- [node-pre-gyp install implementation](https://github.com/mapbox/node-pre-gyp/blob/v2.0.3/lib/install.js)

## Production dependency classification follow-up

Nuxt is currently declared under `dependencies`, but this repository builds a Cloudflare Worker with Nuxt/Nitro and deploys the generated Worker output rather than running the Nuxt CLI in production. The official Nuxt 4 starter template places `nuxt` under `devDependencies`.

A separate lockfile-backed change should evaluate moving Nuxt to `devDependencies`, regenerate `package-lock.json` using the pinned Node/npm toolchain, and add a blocking `npm audit --omit=dev` CI step. This should reduce the production dependency surface without removing the NFT tracing dependency from the build toolchain. The full audit must still report the remaining high-severity build dependency until an upstream-compatible fix is available.

## Follow-up required

1. Determine whether the `@vercel/nft` / `@mapbox/node-pre-gyp` path is required for the project's selected Cloudflare deployment preset or is an unnecessary framework dependency for this deployment.
2. Track upstream support for a patched tar 7-compatible release or a compatible `@mapbox/node-pre-gyp` update.
3. If no upstream-compatible fix exists, evaluate replacing or excluding the dependency path with a reproducible Nuxt build and deployment test.
4. Keep the high finding visible in CI until a compatible fix is proven. Do not suppress it, downgrade the audit threshold, or force an incompatible major override.

No production deployment, hosted Supabase modification, Cloudflare binding change, secret update, or DNS change was performed as part of this review.
