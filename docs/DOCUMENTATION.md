# IHSS Documentation Index

> **Consolidated navigation doc.** This file is an index/overview only. Canonical detail lives in the source docs below; update those first to avoid drift.

## Canonical Sources

| Domain | Canonical doc | Use for |
|---|---|---|
| Stack & architecture decisions | [`TECH_STACK.md`](TECH_STACK.md) | Nuxt/Supabase/Cloudflare stack, RBAC/audit controls, architecture defaults |
| Business requirements | [`BRD.md`](BRD.md) | Problem, stakeholders, as-is/to-be, business requirements, KPIs, risks |
| Product requirements | [`PRD.md`](PRD.md) | Personas, modules, flows, FR/NFR, RBAC, audit log, roadmap, API |
| Data model | [`ERD.md`](ERD.md) | Tables, relationships, indexes, RLS, audit log schema, SQL patterns |
| Design system | [`DESIGN.md`](DESIGN.md) | Tokens, components, UI patterns, dark mode/i18n implementation rules |
| UX guidance | [`UXDS.md`](UXDS.md) | UX principles, accessibility, PWA/offline, implementation guidance |
| Migrations & DB ops | [`MIGRATION.md`](MIGRATION.md) | Supabase CLI migrations, seeding, RLS/triggers, deployment procedures |
| Testing / acceptance | [`UAT.md`](UAT.md) | UAT scope, test cases, RBAC/Audit Log coverage, sign-off |
| User journeys | [`USER_JOURNEY.md`](USER_JOURNEY.md) | Narrative flows, lifecycle, architecture interaction context (subordinate to PRD) |
| Open decisions | [`OPEN_DECISIONS.md`](OPEN_DECISIONS.md) | Unresolved decisions, owner, impact, evidence needed |
| Implementation readiness | [`IMPLEMENTATION_READINESS.md`](IMPLEMENTATION_READINESS.md) | Verification evidence, blockers, readiness verdict, traceability |

## System Snapshot

IHSS (Indonesia Health Systems Strengthening) is an open-source platform for medical equipment lifecycle management across public health facilities.

### Core Modules

1. Authentication & User Management
2. Panduan (Guidance & Documentation Hub)
3. Distribusi (Distribution & Delivery Tracking)
4. Uji Fungsi (Functional Testing)
5. Pelatihan (Operational Training)
6. Serah Terima (Formal Handover)
7. Laporan Kendala (Fault Reporting & Ticket Management)
8. Monitoring Downtime
9. Preventive Maintenance
10. Audit Log (Log Audit)

### Cross-Cutting Controls

- **RBAC**: role-based access enforced at app middleware and Supabase PostgreSQL RLS.
- **Audit Log**: immutable, insert-only `audit_log` for critical mutations; restricted read access; compliance retention.
- **Bilingual UI**: Bahasa Indonesia (default) and English.
- **Dark Mode**: light default, optional dark theme, respects system/user preference.

### Architecture (High Level)

```mermaid
flowchart LR
    U[Users] --> N[Nuxt.js App
PWA + i18n + Dark Mode]
    N --> C[Cloudflare Workers/Pages]
    C --> S[Supabase
Postgres + Auth + Email + Storage + Realtime]
    C --> Q[Queues/Cron]
    Q --> S
    S --> A[Audit Log / RLS / RBAC]
```

For detailed diagrams and requirements, use the canonical docs linked above.

## Open Decisions

Architecture decisions that are not yet closed are tracked in [`OPEN_DECISIONS.md`](OPEN_DECISIONS.md). Accepted decisions are recorded in [`adr/`](adr/README.md).

## Canonical Boundaries

- **BRD**: business needs, KPIs, stakeholders, constraints.
- **PRD**: product behavior, FR/NFR/AC, RBAC, API, canonical rules.
- **ERD**: schema, relationships, RLS/storage/data model.
- **DESIGN/UXDS**: UI/UX rules, tokens, accessibility, PWA patterns.
- **TECH_STACK/ADRs**: technology and architecture decisions.
- **MIGRATION**: executable migration/seed/runbook procedures (validate against Supabase CLI).
- **UAT**: test cases, execution, defects, sign-off.
