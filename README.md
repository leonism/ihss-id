# IHSS - Indonesia Health Systems Strengthening

Medical equipment lifecycle and service-utilization management for Indonesian public health facilities. This repository contains the engineering foundation: canonical documentation, a Supabase/Postgres schema baseline, and a minimal Nuxt application shell. Business modules are not implemented yet.

## Target Stack

- **Frontend**: Nuxt 4 (Vue 3, Nitro), Tailwind CSS v4, shadcn-vue
- **Backend/Platform**: Supabase (PostgreSQL, Auth, Storage, Realtime)
- **ORM**: Drizzle ORM (SQL migrations remain canonical)
- **Deployment**: Cloudflare Workers, Cloudflare Queues/Cron Triggers
- **Tooling**: GitHub Actions, Sentry, Cloudflare Observability

See [`docs/TECH_STACK.md`](docs/TECH_STACK.md) for the distilled stack and [`docs/adr/`](docs/adr/README.md) for accepted decisions.

## Status

Specification and auth foundation. The Nuxt app builds and tests clean. Implemented: Supabase Auth login/session/MFA/password flows, server-side RBAC helpers, CSRF/origin guard, mandatory auth audit capture, and HMAC-based rate limiting through a Cloudflare service binding and Durable Object. Business modules are not implemented.

The database baseline is 23 migrations, 21 tables, 104 pgTAP assertions, and an enforceable schema contract. It is validated only in GitHub Actions (PostgreSQL 17 clean room); it has not been applied to the hosted project. Read [`docs/DEPLOYMENT_READINESS_REPORT.md`](docs/DEPLOYMENT_READINESS_REPORT.md) before trusting any deployment claim.

## Repository Contents

- `app/`, `server/` - Nuxt application: auth/session pages, auth API routes, RBAC and audit utilities, health endpoint.
- `cloudflare/rate-limiter/` - rate-limiter Worker and Durable Object (production and staging configs).
- `supabase/migrations/` - ordered schema, RLS, trigger, storage, and hardening migrations.
- `supabase/tests/` - pgTAP database contract tests.
- `supabase/seeds/` - local/UAT seed data.
- `docs/` - BRD, PRD, API contract, ERD, design, UX, migration, UAT, readiness, and decision records.

## Prerequisites

- Node.js 22 (`.nvmrc`) and npm 10+
- Supabase CLI and Docker for local database work
- A Supabase project for shared environments

## Getting Started

```bash
npm install
cp .env.example .env
npm run dev
```

Health check: `GET /api/health` returns `{"status":"ok","service":"ihss","timestamp":"..."}`.

## Database

```bash
supabase start
supabase db reset        # migrations + local seed
supabase db lint
supabase test db
```

`supabase db reset` is required before merging schema changes. Do not apply migrations to a shared project until the decision in [`docs/OPEN_DECISIONS.md`](docs/OPEN_DECISIONS.md) OD-01 is closed.

## Verification

```bash
npm run typecheck
npm run test
npm run build
npm run test:worker
```

Staging and deployment planning: [`docs/STAGING_ENVIRONMENT.md`](docs/STAGING_ENVIRONMENT.md), [`docs/DEPLOYMENT_RUNBOOK.md`](docs/DEPLOYMENT_RUNBOOK.md), [`docs/BACKUP_RESTORE_RUNBOOK.md`](docs/BACKUP_RESTORE_RUNBOOK.md).

## Documentation

- [Documentation index](docs/DOCUMENTATION.md)
- [Architecture](docs/ARCHITECTURE.md)
- [API contract](docs/API.md)
- [Implementation blueprint](docs/Implementation.md)
- [Supabase reset runbook](docs/SUPABASE_RESET_RUNBOOK.md)
- [Implementation readiness](docs/IMPLEMENTATION_READINESS.md)
- [RLS matrix](docs/RLS_MATRIX.md)
- [Audit log](docs/AUDIT.md)
- [Seed data](docs/SEEDS.md)
- [KPI dictionary](docs/KPI.md)
- [Open decisions](docs/OPEN_DECISIONS.md)
- [Business Requirements](docs/BRD.md)
- [Product Requirements](docs/PRD.md)
- [ERD](docs/ERD.md)
- [Design System](docs/DESIGN.md)
- [UX Design System](docs/UXDS.md)
- [Migration & Seeding](docs/MIGRATION.md)
- [UAT Plan](docs/UAT.md)
