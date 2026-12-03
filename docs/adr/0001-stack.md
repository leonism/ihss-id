# ADR 0001: Target Stack

- **Status:** Accepted
- **Date:** 2026-12-03

## Decision
Use Nuxt.js (latest, Vue 3, Nitro) + Supabase (Postgres, Auth, Email, Storage, Realtime) + Cloudflare (Workers/Pages/Queues/Cron). 

## Consequences
- App code and examples must use Vue/Nuxt conventions, not React/Next.
- GCS/GCP/Flyway legacy references are deprecated.
