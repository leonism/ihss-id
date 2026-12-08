# IHSS Documentation Index

> **Consolidated navigation doc.** This file is an index/overview only. Canonical detail lives in the source docs below; update those first to avoid drift.

## Canonical Sources

| Domain | Canonical doc | Use for |
|---|---|---|
| Stack & architecture decisions | [`TECH_STACK.md`](TECH_STACK.md) | Nuxt/Supabase/Cloudflare stack and versions |
| System architecture | [`ARCHITECTURE.md`](ARCHITECTURE.md) | Components, diagrams, trust boundaries, identity propagation, request lifecycle, runtime compatibility |
| Implementation blueprint | [`Implementation.md`](Implementation.md) | Repository layout, coding standards, delivery sequence, testing gates |
| HTTP API contract | [`API.md`](API.md) | Authentication and session, headers, envelopes, error mapping, pagination, idempotency, endpoint catalogue, file lifecycle, endpoint RBAC |
| Business requirements | [`BRD.md`](BRD.md) | Problem, stakeholders, as-is/to-be, business requirements, KPIs, risks |
| Product requirements | [`PRD.md`](PRD.md) | Personas, modules, flows, FR/NFR, RBAC, permission catalogue, audit log, roadmap |
| Data model | [`ERD.md`](ERD.md) | Tables, relationships, indexes, RLS, audit log schema, SQL patterns |
| Schema reconciliation | [`RECONCILIATION.md`](RECONCILIATION.md) | ERD-vs-SQL discrepancy matrix, enum and migration inventory |
| RLS matrix | [`RLS_MATRIX.md`](RLS_MATRIX.md) | Per-table policies, definer review, Storage policies, negative tests |
| Design system | [`DESIGN.md`](DESIGN.md) | Tokens, components, UI patterns, dark mode/i18n implementation rules |
| UX guidance | [`UXDS.md`](UXDS.md) | UX principles, accessibility, PWA/offline, implementation guidance |
| Migrations & DB ops | [`MIGRATION.md`](MIGRATION.md) | Supabase CLI migrations, seeding, RLS/triggers, deployment procedures |
| Supabase reset runbook | [`SUPABASE_RESET_RUNBOOK.md`](SUPABASE_RESET_RUNBOOK.md) | Inventory, backup, safe reset scope, gates, execution order (planning only; no remote action) |
| Remote Supabase inventory report | [`REMOTE_SUPABASE_INVENTORY_REPORT.md`](REMOTE_SUPABASE_INVENTORY_REPORT.md) | Required remote inventory; current session blocked/no remote access |
| Remote schema divergence report | [`REMOTE_SCHEMA_DIVERGENCE_REPORT.md`](REMOTE_SCHEMA_DIVERGENCE_REPORT.md) | Repo baseline vs reported remote drift; classification rules |
| Remote backup/recovery report | [`REMOTE_BACKUP_RECOVERY_REPORT.md`](REMOTE_BACKUP_RECOVERY_REPORT.md) | Required backup set and recovery gate |
| Remote reset manifest | [`REMOTE_RESET_MANIFEST.md`](REMOTE_RESET_MANIFEST.md) | Draft preserve/drop scope; no destructive action |
| Local DB validation report | [`LOCAL_DB_VALIDATION_REPORT.md`](LOCAL_DB_VALIDATION_REPORT.md) | Blocked local execution; static evidence |
| Seed data | [`SEEDS.md`](SEEDS.md) | Reference/UAT groups, environment matrix, idempotency, Auth provisioning, verification |
| Audit log | [`AUDIT.md`](AUDIT.md) | Event catalogue, record structure, capture, immutability, access, testing |
| KPI dictionary | [`KPI.md`](KPI.md) | KPI formulas, denominators, exclusions, overlap rules, unavailable metrics |
| Testing / acceptance | [`UAT.md`](UAT.md) | UAT scope, test cases, RBAC/Audit Log coverage, sign-off |
| User journeys | [`USER_JOURNEY.md`](USER_JOURNEY.md) | Narrative flows, lifecycle, architecture interaction context (subordinate to PRD) |
| Open decisions | [`OPEN_DECISIONS.md`](OPEN_DECISIONS.md) | Unresolved decisions, owner, impact, evidence needed |
| Implementation readiness | [`IMPLEMENTATION_READINESS.md`](IMPLEMENTATION_READINESS.md) | Verification evidence, blockers, readiness verdict, traceability |
| Deployment readiness | [`DEPLOYMENT_READINESS_REPORT.md`](DEPLOYMENT_READINESS_REPORT.md) | Current repository and Cloudflare audit, resolved doc inconsistencies, blockers |
| Staging environment | [`STAGING_ENVIRONMENT.md`](STAGING_ENVIRONMENT.md) | Isolated Cloudflare and Supabase specification, bindings, secrets, isolation checklist |
| Deployment and rollback | [`DEPLOYMENT_RUNBOOK.md`](DEPLOYMENT_RUNBOOK.md) | Staging deploy, smoke tests, rollback, production boundary |
| Backup and restore | [`BACKUP_RESTORE_RUNBOOK.md`](BACKUP_RESTORE_RUNBOOK.md) | Backup set, restore rehearsal, verification, production gate |
| Release candidate checklist | [`RELEASE_CANDIDATE_CHECKLIST.md`](RELEASE_CANDIDATE_CHECKLIST.md) | Exact-SHA CI, staging, smoke, isolation, and approval gates |
| Dependency security | [`DEPENDENCY_SECURITY.md`](DEPENDENCY_SECURITY.md) | Production audit gate and residual build-time advisory |

## System Snapshot

IHSS (Indonesia Health Systems Strengthening) is an open-source platform for medical equipment lifecycle management across public health facilities.

### Core Modules

1. Authentication & Session
2. User & Access Administration
3. Panduan (Guidance & Documentation Hub)
4. Dashboard & Reports
5. Distribusi (Distribution & Delivery Tracking)
6. Uji Fungsi (Functional Testing)
7. Pelatihan (Operational Training)
8. Serah Terima (Formal Handover)
9. Laporan Kendala (Fault Reporting & Ticket Management)
10. Monitoring Downtime
11. Preventive Maintenance
12. Notifications
13. Audit Log Viewer
14. Reference Data & System Configuration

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
- **PRD**: product behavior, module catalogue, workflows, FR/NFR/AC, RBAC, permission catalogue, canonical rules.
- **ARCHITECTURE**: system boundaries, diagrams, identity propagation, runtime.
- **API**: wire contract, endpoint catalogue, auth/session, envelopes, errors, files, endpoint RBAC.
- **Implementation**: repository layout, coding standards, delivery sequence, gates.
- **ERD**: schema, relationships, indexes, storage/data model.
- **RLS_MATRIX**: policies, definer review, negative tests.
- **RECONCILIATION**: ERD-vs-SQL discrepancies and their resolution.
- **DESIGN/UXDS**: UI/UX rules, tokens, ten states, forms, accessibility, PWA patterns.
- **TECH_STACK/ADRs**: technology and architecture decisions.
- **AUDIT**: audit events, capture, immutability, access.
- **SEEDS**: seed groups, environments, idempotency, verification.
- **KPI**: metric definitions, denominators, exclusions.
- **MIGRATION**: executable migration/seed/runbook procedures (validate against Supabase CLI).
- **UAT**: test cases, execution, defects, sign-off.
