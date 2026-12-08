# IHSS Tech Stack Distillation

> **Canonical source for:** target technology stack and architecture decisions. Other docs should defer here for stack choices.


Consolidated technology stack information distilled from all IHSS markdown documents in `docs/`. This version reflects the target open-source stack: **Nuxt.js + Supabase + Cloudflare**, with Supabase providing the backend (PostgreSQL), Auth, Email, and Storage, and platform controls including **RBAC** and an immutable **Audit Log (Log Audit)** trail.

> **Implementation status (2026-12-09):** this is the target stack, not a description of current runtime behaviour. Installed today: Nuxt 4, Supabase SSR/JS, Tailwind 4, Reka UI, and Wrangler. Drizzle, Zod, Pinia, TanStack Query, i18n, PWA, Chart.js, Sentry, Queues, and Cron are **not** installed or implemented. Auth, session, RBAC helpers, audit capture, and rate limiting are implemented. See [`DEPLOYMENT_READINESS_REPORT.md`](DEPLOYMENT_READINESS_REPORT.md) §3 and [`ARCHITECTURE.md`](ARCHITECTURE.md) §1.0.

## Table of Contents

- [IHSS Tech Stack Distillation](#ihss-tech-stack-distillation)
  - [Scope and Sources](#scope-and-sources)
  - [Distilled Stack (Consolidated)](#distilled-stack-consolidated)
    - [Architecture Overview](#architecture-overview)
    - [Frontend / Client](#frontend-client)
    - [Backend / Platform](#backend-platform)
    - [Data / Auth / Email (Supabase)](#backend-supabase)
    - [Realtime / Notifications](#realtime-notifications)
    - [Infrastructure / DevOps (Cloudflare)](#infrastructure-devops-cloudflare)
    - [Security / Compliance](#security-compliance)
  - [Open-Source Notes](#open-source-notes)
  - [Notable Follow-ups](#notable-follow-ups)
  - [Canonical Source of Truth](#canonical-source-of-truth)
  - [Architecture Decisions (Current)](#architecture-decisions-current)

## Scope and Sources

| Source | Tech Stack Signal Strength | Notes |
| --- | --- | --- |
| `DESIGN.md` | High (frontend/design) | UI system, component patterns, frontend stack. |
| `DOCUMENTATION.md` | High (full stack) | System architecture, requirements, recommended stack. |
| `PRD.md` | High (full stack) | Product/technical stack, roadmap, API. |
| `USER_JOURNEY.md` | Medium (architecture) | Architecture and interaction flows. |
| `MIGRATION.md` | High (data/ops) | Database, migrations, seeding, operations. |
| `ERD.md` | High (data/ops) | Schema, RLS, events, indexes. |
| `BRD.md` | Medium (constraints) | Business constraints, offline/edge/compliance needs. |
| `UXDS.md` | Medium (frontend implementation) | Nuxt/Tailwind/shadcn-vue implementation guidance. |
| `UAT.md` | Low (environment) | Staging/testing environment assumptions. |

## Distilled Stack (Consolidated)

> **DB version (2026-12-08):** Remote target observed on PostgreSQL 17.11 (Supabase project `uitozuuuvypkqdnslsij`). Canonical CI/local config set to `major_version = 17`. Validate migrations in CI before remote apply.


### Architecture Overview

```mermaid
flowchart LR
    subgraph Client["Client"]
        U[Users / Roles\nFacility Admin, Field Engineer,\nPlatform Admin, Dinas Kesehatan, Kemenkes]
        PWA[Nuxt.js PWA\nVue 3 + Nitro\nTailwind v4 + shadcn-vue]
        U --> PWA
    end

    subgraph Edge["Cloudflare Edge"]
        CF[Workers / Pages\nCDN + Edge Delivery]
        CQ[Queues / Cron Triggers\nSLA checks, PM reminders, exports]
        OBS[Observability + Sentry]
    end

    subgraph Supabase["Supabase Backend"]
        AUTH[Auth\nBuilt-in email/password, JWT/session]
        DB[(PostgreSQL\nRLS + audit_log)]
        STORAGE[Storage\nDocuments, evidence, exports]
        EMAIL[Email\nBuilt-in auth/transactional email]
        RT[Realtime\nNotifications, status updates]
    end

    PWA -->|HTTPS/TLS| CF
    CF --> AUTH
    CF --> DB
    CF --> STORAGE
    CF --> RT
    CF --> CQ
    CQ --> DB
    CQ --> EMAIL
    AUTH --> EMAIL
    CF --> OBS
    DB -->|RLS + RBAC| PWA
```

### Frontend / Client

| Area | Choice | Details | Source(s) |
| --- | --- | --- | --- |
| Framework | **Nuxt.js (latest, Vue 3, Nitro)** | SSR/SSG, file-based routing, server routes, Nitro server engine. | DESIGN, DOCUMENTATION, PRD, USER_JOURNEY, UXDS |
| Styling | **Tailwind CSS v4** | CSS custom properties, `hsl(var(--token))`, `tailwindcss-animate`. | DESIGN, PRD, UXDS |
| Component system | **shadcn-vue (Radix Vue primitives)** | Accessible component primitives; no MUI/Ant/Chakra/Bootstrap. | DESIGN, PRD, UXDS |
| Icons | **Lucide Vue (`lucide-vue-next`)** | Consistent icon set. | DESIGN, UXDS |
| Charts | **Chart.js (`vue-chartjs`)** | Dashboard/KPI visualizations. | DESIGN, PRD, UXDS |
| Typography | **Geist Sans + Geist Mono** | UI and monospace/code/ID display; loaded via Nuxt fonts setup. | DESIGN, UXDS |
| Server state | **TanStack Query (Vue Query)** | Caching, background refetch, optimistic updates. | DESIGN, PRD, UXDS |
| Client state | **Pinia** | Vue-native client state management. | DESIGN |
| Forms/validation | **VeeValidate + Zod** | Schema-driven validation. | DESIGN, DOCUMENTATION, PRD, UXDS |
| Toasts | **Sonner / Vue toast equivalent** | Non-blocking notifications. | DESIGN, UXDS |
| Dates | **date-fns (`id-ID`)** | Locale-aware date formatting. | DESIGN, UXDS |
| Offline/PWA | **PWA + Workbox (`@vite-pwa/nuxt`) + IndexedDB/Dexie.js** | Service worker caching, background sync, offline forms for remote/3T areas. | BRD, DESIGN, DOCUMENTATION, PRD, USER_JOURNEY, UXDS |
| i18n | **@nuxtjs/i18n** | Bilingual UI: Bahasa Indonesia (`id`, default) and English (`en`), locale-aware formatting, persisted language preference. | DESIGN, UXDS, PRD |
| Theming | **Tailwind dark mode + CSS variables + @nuxtjs/color-mode** | Light default, optional dark mode; respect system preference; persist user choice; WCAG AA contrast in both themes. | DESIGN, UXDS, PRD |

### Backend / Platform

| Area | Choice | Details | Source(s) |
| --- | --- | --- | --- |
| App runtime | **Nuxt server routes / Nitro** | API endpoints, server-side logic, edge-compatible deployment. | DESIGN, DOCUMENTATION, PRD, USER_JOURNEY, UXDS |
| API style | **RESTful `/api/v1`** | JWT/session-based auth, standard error envelope. | DOCUMENTATION, PRD, USER_JOURNEY |
| Validation | **Zod** | Request/schema validation. | DOCUMENTATION, PRD, UXDS |
| Background jobs | **Cloudflare Cron Triggers + Queues** | SLA checks, PM reminders, async processing. | PRD, ERD, MIGRATION |

### Backend / Supabase

| Area | Choice | Details | Source(s) |
| --- | --- | --- | --- |
| Backend platform | **Supabase** | Primary backend platform: PostgreSQL database, Auth, Email, Storage, Realtime, and Edge Functions as needed. | ERD, MIGRATION, DOCUMENTATION, PRD, USER_JOURNEY |
| Database | **Supabase (managed PostgreSQL)** | ACID, JSONB, full-text search, enums, extensions as needed. | ERD, MIGRATION, DOCUMENTATION, PRD, USER_JOURNEY |
| Authentication | **Supabase Auth (built-in)** | Supabase Auth is identity provider (JWT). PRD login UX may use username/facility code; implementation must map to Supabase Auth identities (provisioned email or server-side alias lookup) without bypassing Supabase Auth/RLS. Decision required before auth implementation. | DOCUMENTATION, PRD, USER_JOURNEY, MIGRATION |
| Email services | **Supabase Email (built-in)** | Auth emails and transactional notifications via Supabase built-in email services. | DOCUMENTATION, PRD, BRD |
| File storage | **Supabase Storage (built-in)** | Documents, evidence, exports, and attachments with access policies and signed URLs. | DOCUMENTATION, PRD, ERD, USER_JOURNEY, UAT |
| DB access control | **Supabase PostgreSQL RLS** | Facility/region/user/role isolation at database layer. | ERD, MIGRATION, DOCUMENTATION, PRD |
| Migrations | **Supabase CLI migrations** | Versioned schema changes, seed scripts, environment workflows. | MIGRATION |

### Realtime / Notifications

| Area | Choice | Details | Source(s) |
| --- | --- | --- | --- |
| In-app realtime | **Supabase Realtime / WebSockets** | Ticket status, downtime alerts, notification bell. | BRD, DOCUMENTATION, PRD, USER_JOURNEY, ERD |
| Email notifications | **Supabase Email (built-in)** | Primary notification channel for formal/system emails. | DOCUMENTATION, PRD, BRD |
| Optional SMS | **Optional SMS provider (Phase 2)** | Only if needed for remote areas without reliable internet/email access. | BRD, PRD |

### Infrastructure / DevOps (Cloudflare)

| Area | Choice | Details | Source(s) |
| --- | --- | --- | --- |
| Hosting / compute | **Cloudflare Workers / Pages** | Serverless edge deployment, auto-scaling, global delivery. | BRD, DOCUMENTATION, PRD, USER_JOURNEY, UAT |
| CDN / edge | **Cloudflare global network** | Low-latency delivery across Indonesia's archipelago. | BRD, DOCUMENTATION, PRD, USER_JOURNEY |
| File storage integration | **Supabase Storage (built-in)** | Application file storage provided by Supabase; Cloudflare serves edge/app delivery. | DOCUMENTATION, PRD, ERD, USER_JOURNEY |
| Async jobs | **Cloudflare Queues / Cron Triggers** | SLA breach detection, PM reminders, exports. | PRD, ERD, MIGRATION |
| Observability | **Cloudflare Observability + Sentry** | Logs/metrics/alerts and application error tracking. | DOCUMENTATION, PRD |
| CI/CD | **GitHub Actions** | Test/build/deploy workflows to Cloudflare. | DOCUMENTATION, PRD, MIGRATION |
| Secrets/config | **Cloudflare secrets/environment variables** | Runtime config and credentials management. | MIGRATION, PRD |

### Security / Compliance

| Area | Choice | Details | Source(s) |
| --- | --- | --- | --- |
| Transport | **HTTPS/TLS 1.3** | Encrypted in transit. | DOCUMENTATION, MIGRATION, USER_JOURNEY |
| At rest | **Encryption at rest (Supabase/Cloudflare managed)** | Managed encryption for database and object storage. | DOCUMENTATION, MIGRATION, USER_JOURNEY |
| AuthZ / RBAC | **RBAC + Supabase RLS** | Role-based access control enforced at app middleware and Supabase PostgreSQL RLS policies. | ERD, MIGRATION, DOCUMENTATION, PRD |
| Auditability / Log Audit | **Immutable `audit_log`** | Insert-only audit trail with DB triggers capturing user, action, table, record, before/after; restricted read access; compliance retention. | ERD, MIGRATION, DOCUMENTATION, PRD |
| Privacy | **No patient-identifiable data** | Facility/equipment operational data only; PDP Law noted. | BRD, MIGRATION |

## Open-Source Notes

- **Frontend**: Nuxt.js (latest) + Tailwind + shadcn-vue provides a familiar open-source Vue stack.
- **Backend/platform**: Supabase gives open-source-friendly PostgreSQL, Auth, Realtime, and Email capabilities.
- **Deployment**: Cloudflare Workers provides edge deployment; Supabase provides backend/storage. Wrangler configs exist: `wrangler.jsonc` (application Worker template), `cloudflare/rate-limiter/wrangler.jsonc` (rate limiter), and `cloudflare/rate-limiter/wrangler.staging.jsonc` (staging limiter). CI validates the limiter config and the generated application config.
- **Recommended repo hygiene**: add `.env.example`, deployment docs, contribution guide, license, and seed/migration instructions.

## Deployment Topology (Canonical)

> **OD-02 (confirmed direction):** Hosting region approved by project owner. Existing remote project is the target (no replacement). Reported region `ap-northeast-1` (Tokyo) must be verified against actual project metadata and recorded; do not assume compliance beyond owner approval. See `SUPABASE_RESET_RUNBOOK.md`.


| Layer | Responsibility | Notes |
|---|---|---|
| **Cloudflare Pages/Workers (Nuxt/Nitro)** | UI, SSR/SPA delivery, Nitro server routes `/api/v1/*`, server-side auth/session checks, signed URL issuance, webhook/cron handlers | No service-role key in client. Server routes are trusted boundary. |
| **Supabase** | Postgres, Auth, Storage, Realtime, Edge Functions (optional) | Source of truth for data/auth; RLS enforced. |
| **Cloudflare Queues/Cron** | SLA scan, PM reminders, exports, async fan-out | Idempotent jobs; write audit_log with `actor_type=SYSTEM`. |
| **Supabase Realtime** | In-app notification/status updates | Client subscribes with user JWT; RLS filters rows. |

## Architecture Decisions (Baseline Accepted - Validate Before Production)

| Decision | Why it matters | Recommended direction |
|---|---|---|
| Facility-code/username login mapping | PRD UX vs Supabase Auth identity model | **Accepted baseline (ADR 0004):** Provision Supabase Auth users with email; allow facility code/username lookup server-side, then sign in via Supabase Auth. Do not implement custom password store. |
| RLS identity propagation | Docs previously used `app.*` session vars; unsafe if client-set | **Accepted (ADR 0005):** derive identity/role/facility/region only from the verified Supabase JWT via `auth.uid()`. No `app.*` session variables are used. |
| Equipment lifecycle transition matrix | Prevent invalid status changes | **Accepted baseline:** PRD D.4 is canonical; enforce in app service + DB constraints/triggers. |
| Downtime trigger rules | BRD/PRD wording differs | **Accepted baseline:** PRD D.5 is canonical; idempotent jobs; no duplicate active downtime. |
| Supabase CLI migration naming | MIGRATION uses V001-style labels | **Accepted baseline:** Supabase timestamped SQL migrations; V### logical IDs in docs only. |

## Notable Follow-ups

| Topic | Notes |
| --- | --- |
| Nuxt module choices | Confirm exact modules for PWA, auth integration (`@nuxtjs/supabase`), and UI conventions. |
| Supabase Email limits | Validate Supabase built-in email quotas/provider settings for production notifications. |
| Storage access model | Private buckets + short-lived signed URLs issued by trusted Nitro routes; bucket policies aligned to RBAC. |
| Realtime/events | Supabase Realtime for in-app updates; Cloudflare Queues/Cron for async workflows. |
| Migration tooling | Validate all migration/runbook commands against actual Supabase CLI/project workflow before production. |
| ORM drift gate | `drizzle-kit pull` output must be checked in CI before types are trusted (ADR 0008). Not implemented. |
| Super-admin migration | `users.is_super_admin`, `private.current_is_super_admin()`, and `private.guard_super_admin_flag()` exist in migration `20261207091500`. Bootstrap is a manual offline script. Runtime proof is pending. |

## Canonical Source of Truth

- **This file (`docs/TECH_STACK.md`) is the canonical stack reference** for implementation decisions.
- If `BRD/PRD/ERD/DESIGN/UXDS/MIGRATION/UAT/USER_JOURNEY` conflict with this file, update those docs or record an ADR.
- Create ADRs in `docs/adr/` for major decisions (auth flow, storage provider, realtime/event bus, deployment topology).

## Architecture Decisions (Current)

| Decision | Current Choice | Notes |
| --- | --- | --- |
| Auth | Supabase Auth (built-in) | Baseline accepted: Supabase Auth identities; login identifier may be email or facility code/username resolved server-side (ADR 0004). No custom password store. |
| RLS identity | Supabase JWT / `auth.uid()` | Identity derives from the verified JWT via `auth.uid()`; no `app.*` vars (ADR 0005). Authored and CI-gated, not yet proven in staging. |
| Database | Supabase (managed PostgreSQL) | Canonical data store; use RLS, migrations, and seed scripts via Supabase CLI. |
| ORM / query layer | Drizzle ORM (target) | Typed schema and server queries; SQL migrations remain canonical (ADR 0008). Not installed or used yet; current server code uses `@supabase/supabase-js`. |
| File storage | Supabase Storage (built-in) | Private buckets, signed URLs issued by trusted Nitro routes, bucket policies aligned to RBAC. |
| Realtime | Supabase Realtime | Use for in-app notifications/status updates; use Cloudflare Queues/Cron for async jobs. |
| Deployment | Cloudflare Workers (`cloudflare_module`) | Nuxt 4/Nitro on Workers; Supabase backend; GitHub Actions CI/CD. |
| Super-admin | `PLATFORM_ADMIN` + `is_super_admin` | No sixth role; offline bootstrap; MFA required (ADR 0009). |

