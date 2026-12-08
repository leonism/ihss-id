# Production Config Reference

## Public (client-safe)
- `NUXT_PUBLIC_APP_URL`
- `NUXT_PUBLIC_APP_ENV` (`development|staging|production`)
- `NUXT_PUBLIC_SUPABASE_URL`
- `NUXT_PUBLIC_SUPABASE_ANON_KEY`

## Server-only (never NUXT_PUBLIC_)
- `SUPABASE_SERVICE_ROLE_KEY` (privileged; server only)
- `SUPABASE_DB_URL` (ops/migrations only; never runtime client)

## Storage (canonical bucket names)
- `evidence`, `pm-proofs`, `handover-docs`, `qr-codes`, `training-docs`, `service-reports`, `distribution-receipts`, `uji-fungsi-docs`

## Rules
- No secrets in git/logs/client bundles.
- Missing required prod vars fail startup (`server/plugins/env-check.ts`).
- Supabase service-role key must not be imported by app/client code.
- DB auth model uses Supabase Auth/JWT + `auth.uid()` (ADR 0005); do not add custom JWT secret flow.

## Auth runtime notes (Phase 3 continuation)
- CSRF: `ihss_csrf` cookie + `X-CSRF-Token` required for unsafe `/api/v1/*` (exceptions: login/forgot/reset).
- Rate limiting: current implementation is in-memory (`server/utils/rate-limit.ts`) and NOT production-grade for distributed Workers. Requires Cloudflare binding/strategy before production claim.
- Super-admin normal access requires MFA AAL2 (server-enforced).
