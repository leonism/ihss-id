# IHSS - Indonesia Health Systems Strengthening

Medical equipment lifecycle and service-utilization management for Indonesian public health facilities. This repository contains the canonical Supabase/Postgres schema baseline and a Nuxt application foundation, including authentication, session management, MFA, RBAC utilities, security middleware, and Cloudflare rate-limit integration. Core equipment and operational business modules remain under implementation.

## Target Stack

- **Frontend**: Nuxt 4 (Vue 3, Nitro), Tailwind CSS v4, shadcn-vue
- **Backend/Platform**: Supabase (PostgreSQL, Auth, Storage, Realtime)
- **ORM**: Drizzle ORM (SQL migrations remain canonical)
- **Deployment**: Cloudflare Workers, Cloudflare Queues/Cron Triggers
- **Tooling**: GitHub Actions, Sentry, Cloudflare Observability

See [`docs/TECH_STACK.md`](docs/TECH_STACK.md) for the distilled stack and [`docs/adr/`](docs/adr/README.md) for accepted decisions.

## Status

The authentication/RBAC foundation and canonical database migrations have passed GitHub Actions validation, including Nuxt build, unit tests, PostgreSQL 17 clean-room reset, database lint, pgTAP, seed idempotency, and schema-contract checks. This is **not production readiness**. The connected live Supabase project is still a legacy prototype with 51 remote migration records versus 16 canonical repository migrations, 28 public tables versus the canonical 21-table schema, 22 Auth users, and one Storage bucket. A critical advisor finding also flags 24 audit partitions with RLS disabled. No remote migrations or production infrastructure changes have been performed. See [`docs/PHASE_3_3_REMOTE_SUPABASE_AUDIT.md`](docs/PHASE_3_3_REMOTE_SUPABASE_AUDIT.md) and [`docs/IMPLEMENTATION_READINESS.md`](docs/IMPLEMENTATION_READINESS.md) before any deployment or migration.

## Repository Contents

- `app/`, `server/` - Nuxt application foundation, auth pages/endpoints, security middleware, RBAC, audit, and health endpoint.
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
