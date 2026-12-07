# Environment Variable Reference

> Canonical runtime configuration reference. Keep `.env.example` in sync. Never commit secrets.

## Conventions
- **Public (client-safe):** `NUXT_PUBLIC_*` only.
- **Server-only:** all secrets/keys without `NUXT_PUBLIC_`.
- **Environments:** `.env.local` (dev), CI/Cloudflare secrets (staging/prod), Supabase project secrets where applicable.
- **Rotation:** service role keys, DB passwords, API tokens; document owner and rotation cadence in ops runbook.

## App / Nuxt
| Variable | Scope | Required | Notes |
|---|---|---:|---|
| `NUXT_PUBLIC_APP_URL` | public | yes | Canonical app URL, e.g. `https://ihss.example.org` |
| `NUXT_PUBLIC_APP_ENV` | public | yes | `development` / `staging` / `production` |
| `NUXT_PUBLIC_DEFAULT_LOCALE` | public | no | Default `id` |
| `NUXT_PUBLIC_SUPPORTED_LOCALES` | public | no | `id,en` |
| `NODE_ENV` | server | yes | Runtime mode |

## Supabase (Backend/Auth/DB/Storage/Realtime)
| Variable | Scope | Required | Notes |
|---|---|---:|---|
| `NUXT_PUBLIC_SUPABASE_URL` | public | yes | Supabase project URL |
| `NUXT_PUBLIC_SUPABASE_ANON_KEY` | public | yes | Publishable/anon key; RLS must enforce access. Newer Supabase projects issue `sb_publishable_...` keys for the same purpose. |
| `SUPABASE_SERVICE_ROLE_KEY` | server | yes | Server-only; never expose to client. Used only by trusted jobs that must bypass RLS. |
| `SUPABASE_DB_URL` | server | for migrations/admin | Direct/Postgres connection string; CI/migrations only |
| `SUPABASE_JWT_SECRET` | server | if verifying JWT locally | Prefer Supabase JWKS/JWT verification config |
| `SUPABASE_STORAGE_BUCKET_EVIDENCE` | server | yes | Private bucket name for evidence |
| `SUPABASE_STORAGE_BUCKET_PM_PROOFS` | server | yes | Private bucket for PM proofs |
| `SUPABASE_STORAGE_BUCKET_HANDOVER_DOCS` | server | yes | Private bucket for handover docs |
| `SUPABASE_STORAGE_BUCKET_TRAINING_DOCS` | server | yes | Private bucket for training documents |
| `SUPABASE_STORAGE_BUCKET_SERVICE_REPORTS` | server | yes | Private bucket for BA Penyelesaian Keluhan |
| `SUPABASE_STORAGE_BUCKET_QR_CODES` | server | yes | Private bucket for QR codes |
| `SIGNED_URL_TTL_SECONDS` | server | no | Default 3600 |

## Cloudflare (Workers/Pages/Queues/Cron)
| Variable | Scope | Required | Notes |
|---|---|---:|---|
| `CLOUDFLARE_ACCOUNT_ID` | CI/deploy | yes | Deploy target |
| `CLOUDFLARE_API_TOKEN` | CI/deploy | yes | Least-privilege deploy token |
| `CLOUDFLARE_WORKER_NAME` | CI/deploy | yes | Worker/service name |
| `CLOUDFLARE_QUEUE_NAME` | server | as needed | Background job queue |
| `CRON_SLA_SCAN` | ops/config | as needed | `*/15 * * * *` (UTC) |
| `CRON_PM_DUE` | ops/config | as needed | `0 23 * * *` (UTC = 06:00 WIB) |

## Email / Notifications
| Variable | Scope | Required | Notes |
|---|---|---:|---|
| `SUPABASE_EMAIL_ENABLED` | server | baseline | Supabase Email transactional notifications/auth |
| `EMAIL_FROM` | server | if configured | Sender identity |
| `SMS_PROVIDER_API_KEY` | server | Phase 3 optional | Only if SMS/external campaigns enabled |

## Observability / Security
| Variable | Scope | Required | Notes |
|---|---|---:|---|
| `SENTRY_DSN` | server/public as per SDK | recommended | Error monitoring |
| `SENTRY_ENVIRONMENT` | server | recommended | dev/staging/prod |
| `LOG_LEVEL` | server | no | `info` default |
| `RATE_LIMIT_LOGIN_MAX` | server | recommended | Login abuse protection |
| `RATE_LIMIT_LOGIN_WINDOW_SECONDS` | server | recommended | Login abuse protection |

## Local Dev Checklist
- Copy `.env.example` to `.env.local`.
- Use Supabase local/dev project keys; never use production service role locally unless explicitly approved.
- Run `supabase start`/project config as needed; keep migrations in `supabase/migrations`.
- Validate Cloudflare bindings with `wrangler dev` or project dev command before deploy.
