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

Specification is complete. The Nuxt shell builds and tests clean. The database baseline is authored but has never executed: no Docker or Supabase CLI is available on the build host. Read [`docs/IMPLEMENTATION_READINESS.md`](docs/IMPLEMENTATION_READINESS.md) before trusting any schema or RLS claim.

## Repository Contents

- `app/`, `server/` - Nuxt application shell and health endpoint.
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
```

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
