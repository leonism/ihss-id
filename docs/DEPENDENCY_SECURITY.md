# Dependency Security Review

**Review date:** 2026-12-09  
**Scope:** npm dependency tree used by the IHSS Nuxt application and its build pipeline  
**Status:** Production dependency tree clean (`npm audit --omit=dev` = 0). One high-severity build-time transitive dependency remains visible in full audit.

## Changes made

- Pin Nuxt to the patched 4.6.x line at `~4.6.4` (security release line for Nuxt/Nitro route-rule and server-rendering advisories).
- Move `nuxt` from `dependencies` to `devDependencies`. The app is built with Nuxt/Nitro (`nitro.preset=cloudflare_module`) and deployed as generated Cloudflare Worker output; Nuxt CLI is not a production runtime dependency.
- Pin Vite to `8.3.5` (dev). Vite 8.4.2 caused SSR build failure (`INVALID_EXTERNAL_ID` involving `unctx`) in this repo; 8.3.5 passes build.
- Upgrade Vitest to `5.1.2` and happy-dom to `21.0.4` (dev/test).
- Remove unused `@vue/test-utils` and direct `vue-router` (Nuxt manages router).
- Remove unused `shadcn-vue` CLI package from permanent dependency tree (project shadcn-vue config/components direction unchanged).
- Override vulnerable `readdir-glob` minimatch range to `minimatch@^11.0.8` (resolves patched `11.0.11`).
- Pin project Node baseline to `22.22.3` (`.nvmrc`, engines `>=22.22.3`).

## Dependency classification (current)

- **dependencies (runtime/bundled):** `@supabase/ssr`, `@supabase/supabase-js`, `class-variance-authority`, `clsx`, `lucide-vue-next`, `reka-ui`, `tailwind-merge`.
- **devDependencies (build/test/tooling):** `nuxt`, `@tailwindcss/vite`, `tailwindcss`, `vite`, `typescript`, `vue-tsc`, `eslint`, `vitest`, `happy-dom`, `wrangler`.

## Verification (this branch)

Lockfile regenerated with lifecycle scripts disabled (`npm install --package-lock-only --ignore-scripts`), then clean `npm ci` (Node v22.23.5 / npm 10.5.0 local; CI uses `.nvmrc` 22.22.3).

- `npm ls nuxt nitropack @vercel/nft @mapbox/node-pre-gyp tar`: confirms tar chain under nuxt/nitropack/@vercel/nft/@mapbox/node-pre-gyp.
- Full npm audit (`npm audit --json`): **1 high, 0 critical, 0 moderate, 0 low** (tar only).
- Production-only npm audit (`npm audit --omit=dev`): **0 vulnerabilities** (exit code 0).
- CI: blocking production audit + report-only full audit artifacts (`npm-audit-prod-report`, `npm-audit-full-report`).

## Remaining high-severity dependency (build-time)

Remaining finding: `tar@7.5.24`, pulled through:

```text
nuxt
└─ nitropack
   └─ @vercel/nft
      └─ @mapbox/node-pre-gyp@2.0.3
         └─ tar@7.5.24
```

`@mapbox/node-pre-gyp@2.0.3` declares `tar: ^7.4.0` and uses tar 7 Node-stream extraction API (`tar.extract(...)` with pipe/events). Patched tar 8.x uses promises/web streams (incompatible). Forcing `tar@8.x` override is **not** accepted (risk: broken binary extraction / false-green audit).

References:
- [node-tar GHSA-mhqm-9wj8-w7r4](https://github.com/advisories/GHSA-mhqm-9wj8-w7r4)
- [node-tar GHSA-25mm-r35j-6hgm](https://github.com/advisories/GHSA-25mm-r35j-6hgm)
- [@mapbox/node-pre-gyp v2.0.3 manifest](https://github.com/mapbox/node-pre-gyp/blob/v2.0.3/package.json)
- [@mapbox/node-pre-gyp v2.0.3 install implementation](https://github.com/mapbox/node-pre-gyp/blob/v2.0.3/lib/install.js)

## Cloudflare/Nitro reachability investigation

Repo uses Nuxt 4 + Nitro `cloudflare_module` preset. Nitro v2.14 source review:
- Rollup externals plugin imports/calls `nodeFileTrace` from `@vercel/nft` in build-end unless tracing disabled.
- Cloudflare module preset uses same Nitro Rollup build pipeline; `@vercel/nft` is build-time for this target. Removing/disabling tracing only to clear audit is not acceptable without proof bundled Worker remains complete.

Vulnerable extraction API is not in reviewed normal NFT analysis path:
- NFT binary locator imports `@mapbox/node-pre-gyp/lib/util/versioning.js` and `lib/util/napi.js`.
- NFT analyzer statically evaluates `find`; node-pre-gyp main registers command handlers and loads install command only when invoked.
- `tar.extract()` calls are in `@mapbox/node-pre-gyp/lib/install.js` (install command). Reviewed NFT path does not import/invoke it.

Source-level reachability assessment only; not a claim dependency is patched or tree risk-free. `tar@7.5.24` remains in full dependency graph and must remain visible in full audit.

Reviewed upstream source:
- [Nitro v2.14 Rollup externals plugin](https://github.com/nitrojs/nitro-v2/blob/main/src/rollup/plugins/externals.ts)
- [Nitro v2.14 Rollup config](https://github.com/nitrojs/nitro-v2/blob/main/src/rollup/config.ts)
- [Nitro v2.14 Cloudflare preset](https://github.com/nitrojs/nitro-v2/blob/main/src/presets/cloudflare/preset.ts)
- [NFT binary locators](https://github.com/vercel/nft/blob/main/src/utils/binary-locators.ts)
- [NFT analyzer](https://github.com/vercel/nft/blob/main/src/analyze.ts)
- [node-pre-gyp command registration](https://github.com/mapbox/node-pre-gyp/blob/v2.0.3/lib/node-pre-gyp.js)
- [node-pre-gyp install implementation](https://github.com/mapbox/node-pre-gyp/blob/v2.0.3/lib/install.js)

## Phase 5 release treatment

- The full-tree high severity `tar@7.5.24` finding remains visible as a build-time/transitive risk; the production-only audit is a separate zero-finding gate.
- Do not suppress the finding, lower audit severity, remove the full audit artifact, or force a major `tar` override without verified `@mapbox/node-pre-gyp` and Nitro/Cloudflare build compatibility.
- Phase 5 security assurance and release exit requirements are recorded in [`PHASE_5_SECURITY_ASSURANCE.md`](PHASE_5_SECURITY_ASSURANCE.md).

## Follow-up required

1. Track upstream tar 7-compatible fix or compatible `@mapbox/node-pre-gyp` update.
2. Re-evaluate only with reproducible Nuxt Cloudflare build + deployment proof if replacing/excluding tracing path.
3. Keep high finding visible in full audit until compatible fix proven. Do not suppress, lower threshold, or force incompatible major override.

No production deployment, hosted Supabase modification, Cloudflare binding/secret/DNS change, or hosted DB migration/reset was performed.
