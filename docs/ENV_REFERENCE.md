# Environment Variable Reference

> Canonical reference for runtime configuration. Keep `.env.example` in sync.

## Supabase
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY` (server only)
- `SUPABASE_DB_URL` (migrations/server admin only)
- `SUPABASE_STORAGE_BUCKET`

## Cloudflare
- `CLOUDFLARE_ACCOUNT_ID`
- `CLOUDFLARE_API_TOKEN` (CI/deploy only)
- `CLOUDFLARE_WORKER_NAME`

## App/Auth
- `APP_URL`
- `JWT_SECRET` / Supabase Auth config as applicable
- `SESSION_COOKIE_NAME`

## Observability
- `SENTRY_DSN`
- `SENTRY_ENVIRONMENT`

## Notes
- Never expose service role keys to client.
- Use Cloudflare secrets for production; `.env` for local dev only.
- Add new vars to `.env.example` and this doc in the same PR.
