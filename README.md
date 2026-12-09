# IHSS - Indonesia Health Systems Strengthening

Medical equipment lifecycle and service-utilization management for Indonesian public health facilities. This repository contains the canonical Supabase/Postgres schema and a Nuxt 4 application with authentication/session, MFA/password recovery, CSRF, RBAC and authentication-audit foundations. Operational business-resource modules are the next delivery phase.

## Target Stack

- **Frontend**: Nuxt 4 (Vue 3, Nitro), Tailwind CSS v4, shadcn-vue
- **Backend/Platform**: Supabase (PostgreSQL, Auth, Storage, Realtime)
- **ORM**: Drizzle ORM (SQL migrations remain canonical)
- **Deployment**: Cloudflare Workers, Cloudflare Queues/Cron Triggers
- **Tooling**: GitHub Actions, Sentry, Cloudflare Observability

See [`docs/TECH_STACK.md`](docs/TECH_STACK.md) for the distilled stack and [`docs/adr/`](docs/adr/README.md) for accepted decisions.

## Status

Authentication/RBAC foundation and the canonical database baseline have GitHub Actions clean-room evidence (Nuxt build/tests, PostgreSQL 17 reset/lint/pgTAP/seed-idempotency/schema-contract on recorded runs). This is **not production readiness**. The connected live Supabase project remains a legacy prototype (read-only verified 2026-12-09, `uitozuuuvypkqdnslsij`, ap-northeast-1, PG 17.11): 52 remote migration records vs 24 current canonical migrations, 28 public tables vs 21 canonical tables, 22 Auth users, 1 private Storage bucket (0 objects). Verified findings include 24 `audit.logs` partitions with RLS disabled (no direct grant today), broad public grants/policies, and definer/search_path risks. No remote migration, remediation, Auth/Storage change, or deployment was executed.

Phase 3.3-C provides a synthetic-only read-only clone-verification harness. Phase 3.3-D adds Ed25519 approval/provenance verification, a nine-category backup manifest with SHA-256 integrity checks, and a disposable PostgreSQL 17 backup/restore rehearsal in CI. The clone runner requires signed pre-operation approval, signed post-operation provenance, and an externally verified owner public key/fingerprint. The real owner trust anchor is not configured, so live operations remain MANUAL_REQUIRED. No real clone, production backup/export/restore, hosted database connection, Auth/Storage change, Cloudflare/DNS operation, or deployment has been performed. See the [Phase 3.3-D approval and provenance specification](docs/PHASE_3_3_D_APPROVAL_AND_PROVENANCE_SPEC.md), [backup inventory](docs/PHASE_3_3_D_BACKUP_INVENTORY.md), [restore rehearsal](docs/PHASE_3_3_D_BACKUP_RESTORE_REHEARSAL.md), [acceptance matrix](docs/PHASE_3_3_D_ACCEPTANCE_MATRIX.md), and [operational authorization gate](docs/PHASE_3_3_D_OPERATIONAL_AUTHORIZATION.md), plus the [implementation readiness report](docs/IMPLEMENTATION_READINESS.md). The repository also documents [Phase 3 completion](docs/PHASE_3_COMPLETION_REPORT.md), [Phase 3.3-E security hardening](docs/PHASE_3_3_E_SUPER_ADMIN_LIFECYCLE_GUARD.md) and the [Phase 4 implementation plan](docs/PHASE_4_IMPLEMENTATION_PLAN.md).

## Repository Contents

- `app/`, `server/` - Nuxt application, auth/session foundation, server APIs and health endpoint.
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
- [Phase 3.3-D approval and provenance](docs/PHASE_3_3_D_APPROVAL_AND_PROVENANCE_SPEC.md)
- [Phase 3.3-D backup inventory](docs/PHASE_3_3_D_BACKUP_INVENTORY.md)
- [Phase 3.3-D backup/restore rehearsal](docs/PHASE_3_3_D_BACKUP_RESTORE_REHEARSAL.md)
- [Phase 3.3-D operational authorization](docs/PHASE_3_3_D_OPERATIONAL_AUTHORIZATION.md)
- [Phase 3.3-E super-admin lifecycle guard](docs/PHASE_3_3_E_SUPER_ADMIN_LIFECYCLE_GUARD.md)
- [Phase 3 completion report](docs/PHASE_3_COMPLETION_REPORT.md)
- [Phase 4 implementation plan](docs/PHASE_4_IMPLEMENTATION_PLAN.md)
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
