# **INDONESIA HEALTH SYSTEMS STRENGTHENING (IHSS)**

> **Canonical source for:** database migration, seeding, environment/bootstrap, and operational DB procedures. Defers to `ERD.md` for schema definitions.

_Equipment Lifecycle & Service Utilization Management_

**DB Migration & Seeding Guide**

_Schema Deployment, Facility Onboarding & Zero-Downtime Migration Procedures_

> **Status (Target Stack):** This document uses **Supabase CLI migrations + Supabase (Postgres/Auth/Storage) + Cloudflare**. Logical `V###` labels below are documentation IDs; actual migration files should use Supabase timestamped names. Validate commands against your Supabase project/CLI version before production use.

## 0. Reset / baseline status

- Repository baseline: **16 migrations** `20261207090000`–`20261207091500` (not 23, not `202604...`).
- Remote project state is divergent (OD-01). Project-owner confirmed: existing remote project retained, app data disposable, no project deletion/replacement. No remote reset executed.
- Clean reset planning: [`SUPABASE_RESET_RUNBOOK.md`](SUPABASE_RESET_RUNBOOK.md).
- Do not treat UAT seeds as authoritative national BPS geography (OD-03).

## Table of Contents

- [**1\. Document Purpose & Scope**](#1-document-purpose-scope)
- [**2\. Database Architecture Overview**](#2-database-architecture-overview)
  - [**2.1 Infrastructure**](#21-infrastructure)
  - [**2.2 Schema Design Principles**](#22-schema-design-principles)
- [**3\. Migration Tool Setup (Supabase CLI migrations)**](#3-migration-tool-setup-supabase-cli-migrations)
  - [**3.1 Directory Structure**](#31-directory-structure)
  - [**3.2 Supabase CLI Configuration**](#32-supabase-cli-configuration)
  - [**3.2 Supabase CLI Configuration**](#32-supabase-cli-configuration)
  - [**3.3 Migration Naming Convention**](#33-migration-naming-convention)
- [**4\. Initial Production Schema Deployment**](#4-initial-production-schema-deployment)
  - [**4.1 Pre-Deployment Checklist**](#41-pre-deployment-checklist)
  - [**4.2 Database User & Privilege Setup**](#42-database-user-privilege-setup)
  - [**4.3 Run Initial Migration**](#43-run-initial-migration)
  - [**4.3 Run Initial Migration**](#43-run-initial-migration)
- [**3.3 Migration Naming Convention**](#33-migration-naming-convention)
  - [**3.3 Migration Naming Convention**](#33-migration-naming-convention)
  - [**3.3 Migration Naming Convention**](#33-migration-naming-convention)
  - [**3.3 Migration Naming Convention**](#33-migration-naming-convention)
  - [**3.3 Migration Naming Convention**](#33-migration-naming-convention)
  - [**3.3 Migration Naming Convention**](#33-migration-naming-convention)
- [**6\. Seed Data Management**](#6-seed-data-management)
  - [**6.1 Seed Hierarchy**](#61-seed-hierarchy)
  - [**6.2 Running Seeds**](#62-running-seeds)
  - [**6.2 Running Seeds**](#62-running-seeds)
- [**7\. National-Scale Facility Onboarding**](#7-national-scale-facility-onboarding)
  - [**7.1 Onboarding Data Sources**](#71-onboarding-data-sources)
  - [**7.2 Facility Onboarding CSV Template**](#72-facility-onboarding-csv-template)
  - [**7.2 Facility Onboarding CSV Template**](#72-facility-onboarding-csv-template)
  - [**7.3 Batch Onboarding Script**](#73-batch-onboarding-script)
  - [**7.3 Batch Onboarding Script**](#73-batch-onboarding-script)
  - [**7.4 Onboarding Execution Plan (10,000 Facilities)**](#74-onboarding-execution-plan-10000-facilities)
  - [**7.5 Post-Onboarding Validation**](#75-post-onboarding-validation)
  - [**7.5 Post-Onboarding Validation**](#75-post-onboarding-validation)
- [**8\. Ongoing Schema Migrations (Zero-Downtime)**](#8-ongoing-schema-migrations-zero-downtime)
  - [**8.1 Zero-Downtime Migration Principles**](#81-zero-downtime-migration-principles)
  - [**8.2 The Expand / Contract Pattern**](#82-the-expand-contract-pattern)
  - [**8.3 Adding NOT NULL Columns Safely**](#83-adding-not-null-columns-safely)
  - [**8.4 Standard Migration Workflow**](#84-standard-migration-workflow)
  - [**8.5 CI/CD Pipeline Integration**](#85-cicd-pipeline-integration)
  - [**8.5 CI/CD Pipeline Integration**](#85-cicd-pipeline-integration)
- [**9\. Rollback Procedures**](#9-rollback-procedures)
  - [**9.1 Rollback Decision Tree**](#91-rollback-decision-tree)
  - [**9.2 Application Rollback (Cloudflare Workers)**](#92-application-rollback-cloudflare-workers)
  - [**9.2 Application Rollback (Cloudflare Workers)**](#92-application-rollback-cloudflare-workers)
  - [**9.3 Schema Rollback (Undo Migration)**](#93-schema-rollback-undo-migration)
  - [**9.3 Schema Rollback (Undo Migration)**](#93-schema-rollback-undo-migration)
  - [**9.4 Point-in-Time Recovery (PITR)**](#94-point-in-time-recovery-pitr)
  - [**9.4 Point-in-Time Recovery (PITR)**](#94-point-in-time-recovery-pitr)
- [**10\. Backup & Recovery Strategy**](#10-backup-recovery-strategy)
  - [**10.1 Backup Verification (Monthly)**](#101-backup-verification-monthly)
- [**11\. Database Performance Monitoring**](#11-database-performance-monitoring)
  - [**11.1 Slow Query Detection**](#111-slow-query-detection)
  - [**11.2 Index Usage Analysis**](#112-index-usage-analysis)
  - [**11.3 Table Bloat Check**](#113-table-bloat-check)
  - [**11.4 Connection Pool Health**](#114-connection-pool-health)
- [**12\. Database Security Controls**](#12-database-security-controls)
- [**13\. Planned Maintenance Windows**](#13-planned-maintenance-windows)

# **1\. Document Purpose & Scope**

This guide is the authoritative reference for all database lifecycle operations on the IHSS platform, including initial production deployment, national-scale facility onboarding, ongoing schema migrations, seed data management, and rollback procedures. It is intended for use by the IHSS Contributors engineering team and any Kemenkes-designated technical staff with database access authority.

The procedures defined here are designed to operate safely at the scale of the full national deployment: 10,000+ Puskesmas and RSUD, 100,000+ equipment assets, and 1,000,000+ event records — while maintaining the 99.9% uptime SLA committed in the IHSS PRD.

| **Attribute** | **Detail** |
| ------------------- | --------------------------------------------------------------- |
| Document ID | IHSS-DBMIG-001 |
| Version | 1.0 |
| Date | April 2026 |
| Prepared By | IHSS Contributors — Platform Engineering |
| Database | Supabase (managed PostgreSQL) |
| Migration Tool | Supabase CLI migrations |
| Environment Targets | dev, staging, production |
| Reference Documents | IHSS-ERD-001 v1.0, IHSS-PRD-001 v1.0 |

# **2\. Database Architecture Overview**

## **2.1 Infrastructure**

IHSS uses a managed Supabase (PostgreSQL) database hosted within Cloudflare's Cloudflare global network with data locality controls to satisfy Indonesian data residency requirements. The database layer uses:

- Primary: Supabase (managed Supabase (PostgreSQL)) or Supabase branching/preview environments for non-production
- Read Replica: One read replica in the same region for reporting queries and dashboard aggregations (Phase 2+)
- Connection Pooling: Supabase connection pooling (PgBouncer) — max 100 server connections; applications connect via pooler URL (port 6543)
- Backups: Automated daily snapshots retained for 30 days; point-in-time recovery (PITR) enabled with 7-day window
- Encryption: AES-256 encryption at rest; TLS 1.3 in transit between application and database

## **2.2 Schema Design Principles**

| **Principle** | **Implementation** |
| ------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| UUID Primary Keys | All tables use UUID PKs generated by gen_random_uuid(). Avoids integer sequence contention at scale and prevents enumerable IDs in URLs. |
| Audit Fields | Every mutable table carries created_at (DEFAULT now()) and updated_at (DEFAULT now(), auto-updated via trigger). Immutable tables (audit_log) only have created_at. |
| Soft Delete | No hard deletes on facilities, users, or equipment. is_active = false flag used instead. Prevents referential integrity violations and preserves audit history. |
| Row-Level Security (RLS) | RLS enabled on every public table. Identity is derived from the verified Supabase JWT via `auth.uid()` (ADR 0005). No `app.*` session variables are used. |
| Enum Types | Supabase (PostgreSQL) ENUM types for status fields (e.g., equipment_status, ticket_status). Enforces valid states at database level, not just application level. |
| Indexing | Composite indexes on (facility_id, status) for all primary list views. B-tree index on due_date and sla_deadline for background job queries. GIN index on equipment for full-text search. |
| Immutable Audit Log | The audit_log table has INSERT permission only — no UPDATE or DELETE even for admins. Row-level trigger populates it automatically on any mutation to tracked tables. |
| Timezone | All TIMESTAMPTZ fields stored in UTC. Application layer converts to WIB (UTC+7) for display. Prevents DST-related calculation bugs for SLA and PM due-date logic. |

# **3\. Migration Tool Setup (Supabase CLI migrations)**

Supabase CLI migrations are used for schema management. Migrations live in `supabase/migrations/` (or project migration directory) and are applied with Supabase CLI. Track applied migrations via Supabase migration history.

## **3.1 Directory Structure**

```text
ihss/
├── supabase/
│   ├── migrations/              # 16 timestamped migrations (20261207090000–20261207091500)
│   ├── seeds/                   # 001–006 plus seed.sql local entry point
│   ├── tests/                   # pgTAP contract tests
│   └── config.toml              # Supabase CLI local config
├── scripts/                     # bootstrap and onboarding scripts (target)
└── docs/
```

The migration files are named `YYYYMMDDHHMMSS_description.sql`. Logical IDs such as `V001` appear in this document only; the filename timestamp is the ordering authority.

## **3.2 Supabase CLI Configuration**

`supabase/config.toml` is the only project configuration. It is validated by `supabase start`. Do not maintain a second properties file.

```toml
# supabase/config.toml (excerpt)
project_id = "ihss"

[db]
port = 54322
major_version = 17
```

The full file in the repository is canonical; this excerpt only shows the shape. Verify every key against the installed CLI version with `supabase start`.

## **3.3 Migration Naming Convention**

Use **Supabase CLI timestamped migrations** in `supabase/migrations/`: `YYYYMMDDHHMMSS_description.sql`. Logical IDs like `V001` may be used in docs for readability, but repo filenames should follow Supabase CLI format.

| **Type** | **Pattern** | **Example** |
|---|---|---|
| Schema migration | `YYYYMMDDHHMMSS_{verb}_{object}.sql` | `20260501103000_add_aspak_sync_log.sql` |
| Fix-forward / rollback | New timestamped migration or manual SQL in `supabase/rollbacks/` | `20260501113000_revert_aspak_sync_log.sql` |
| Seed | `supabase/seeds/*.sql` or scripts | `001_seed_regions.sql` |

**WARNING:** Never modify a migration file after it has been applied to any shared environment. Create a new forward migration instead.

# **4\. Initial Production Schema Deployment**

The first-ever deployment to a fresh production Supabase (PostgreSQL) instance follows this procedure. This is a one-time operation per environment.

```mermaid
flowchart TD
    A[Pre-deployment checklist\nDB, SSL, buckets, secrets] --> B[Create roles & extensions\nV001-V020 baseline]
    B --> C[Run Supabase CLI migrations\nsupabase db push / migrate]
    C --> D[Seed reference data\nregions, roles, categories]
    D --> E[Seed environment data\ndev/staging/production]
    E --> F[Post-migration validation\nRLS, audit_log, indexes, FKs]
    F --> G{Validation pass?}
    G -->|Yes| H[Enable app traffic / smoke test]
    G -->|No| I[Rollback / fix forward\nrestore snapshot or corrective migration]
```

## **4.1 Pre-Deployment Checklist**

- Supabase (PostgreSQL) instance is running and accessible in Cloudflare global network
- Supabase project roles unchanged: migrations run as the project owner; the API uses the managed `authenticated`/`anon`/`service_role` roles. Do not create `authenticator` or a custom application role.
- SSL certificate configured; TLS 1.3 enforced; connection string validated
- Supabase connection pooling configured and pointing to new instance
- Supabase Storage buckets created and access policies applied
- Supabase CLI installed on deployment runner and authenticated to target project
- All environment variables set in CI/CD secrets; see `docs/ENV_REFERENCE.md`. Never commit secrets.
- Database backup strategy confirmed active (automated snapshots enabled)

## **4.2 Database User & Privilege Setup**

Supabase manages the database roles. Do not recreate Supabase-managed roles such as `authenticator`, `anon`, `authenticated`, or `service_role`.

- Migrations run as the project owner (`postgres`) through the Supabase CLI.
- The Nuxt server uses the publishable key plus the user's JWT for normal requests.
- `service_role` is used only by trusted server jobs that must bypass RLS (SLA scan, notification fan-out, storage signed URLs). It never reaches the browser.
- The baseline migrations grant DML to `authenticated`, revoke it from `anon`, and narrow sensitive tables (`audit_log`, `equipment_status_history`, `downtime_records`, `notifications`).

Required extensions are enabled by Supabase (`pgcrypto`, `uuid-ossp`). Add project-specific extensions in a new migration, not by editing the baseline after deployment.

## **4.3 Run Initial Migration**

```bash
supabase start                 # local stack (requires Docker)
supabase db reset              # apply migrations + supabase/seeds/seed.sql
supabase db lint               # schema lint
supabase test db               # pgTAP contract tests
supabase db push               # apply pending migrations to the linked project
supabase migration list        # verify local vs remote history
```

Local reset is the required pre-merge check. Remote application requires an approved change window and a verified backup.

# **5\. Migration Files (Implemented Baseline)**

The SQL source of truth is the migration directory, not this document. This section maps each logical step to its file so the deployment order is auditable.

| Order | File | Contents |
|---|---|---|
| 001 | `20261207090000_enums.sql` | One enum per concept, including `distribution_status`, `handover_status`, `training_status`, `pm_status` |
| 002 | `20261207090100_regions_facilities.sql` | BPS regions and facility registry |
| 003 | `20261207090200_roles_users_jurisdictions.sql` | Five fixed roles, Auth-linked user profiles, Dinas jurisdictions, engineer assignments are created later after facilities exist |
| 004 | `20261207090300_equipment.sql` | Equipment categories and equipment core, including warranty and maintenance counter |
| 005 | `20261207090400_distributions.sql` | Distribution batches and items |
| 006 | `20261207090500_testing_training_handover.sql` | Functional-test attempts (history), training attempts, 1:1 handover |
| 007 | `20261207090600_tickets_downtime_pm_notifications.sql` | Fault tickets, thread messages, downtime, PM cycles, notifications with dedupe keys |
| 008 | `20261207090700_files_history_assignments.sql` | File metadata, equipment status history, engineer facility assignments |
| 009 | `20261207090800_audit_log.sql` | Immutable audit log with `audit_action` enum |
| 010 | `20261207090900_rls_helpers.sql` | JWT-derived RLS helpers (`SECURITY DEFINER`, pinned `search_path`, revoked from `anon`) |
| 011 | `20261207091000_rls_policies.sql` | Full read/write policy matrix and table privileges |
| 012 | `20261207091100_triggers.sql` | Lifecycle gates, status history, ticket/downtime coupling, PM cycle, audit capture |
| 013 | `20261207091200_storage_buckets.sql` | Private Storage buckets and object policies |
| 014 | `20261207091300_security_hardening.sql` | Append-only audit/history guards, role validation, file metadata update policy |
| 015 | `20261207091400_od13_storage_evidence_buckets.sql` | OD-13 distribution/uji-fungsi buckets, bucket/type mapping, storage policy refresh, attachment identity guard |
| 016 | `20261207091500_super_admin.sql` | ADR 0009 `users.is_super_admin`, super-admin guard trigger |

Rules:

- Never edit a migration that has been applied to a shared environment. Add a new timestamped migration.
- `audit_log` and `equipment_status_history` are append-only. They are protected by privilege revocation and by a trigger that rejects UPDATE/DELETE.
- The audit trigger is created after `file_attachments` exists. This ordering is mandatory; the earlier draft created the trigger before the table.
- Enum values cannot be removed without recreating the type. Add values in a dedicated migration.

# **6\. Seed Data Management**

Seed data is separated by environment and by data category. Reference data (regions, roles, equipment categories) is environment-agnostic and loaded in all environments. Operational data (facilities, users, equipment) is environment-specific.

## **6.1 Seed Hierarchy**

| **Seed File** | **Data Loaded** | **Environments** | **Notes** |
| ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------- | ------------------------------------------------------------------------------------------------------- |
| `seeds/001_seed_regions.sql` | Five UAT kab/kota rows with BPS codes. The full national dataset (38 provinces, ~514 kab/kota) is imported as reference data from the official BPS source; it is not invented in-repo. | All | Idempotent (`ON CONFLICT DO NOTHING`). |
| 002_seed_roles.sql | 5 system roles with base permission JSON: FACILITY_ADMIN, FIELD_ENGINEER, PLATFORM_ADMIN, DINAS_KESEHATAN, KEMENKES | All | Base permissions — can be updated via migration if permissions change. |
| 003_seed_equipment_categories.sql | Device categories with maintenance intervals: e.g., Diagnostik (180 days, Overhaul), Life Support (90 days, Kalibrasi), Ibu & Anak (180 days, Overhaul) | All | Add new categories via migration, not re-seed. |
| `seeds/004_seed_facilities_uat.sql` | 10 test facilities across the five seeded regions (not real facility codes) | local/UAT only | Reset before each UAT cycle. |
| `seeds/005_seed_users_uat.sql` | 9 UAT accounts (2 Facility Admin, 2 Field Engineer, 2 Platform Admin, 2 Dinas Kesehatan, 1 Kemenkes) | local/UAT only | Password `UATtest@2026`, rotated after each cycle. Auth identities are created in `auth.users`; no local password hash. |
| `seeds/006_seed_fixtures_uat.sql` | 20 equipment, 6 distributions, 5 tickets, 10 PM schedules plus commissioning documents | local/UAT only | Fixtures insert terminal states directly; lifecycle gates are covered by DB tests. |
| `seeds/seed.sql` | Entry point that includes 001-006 in order | local only | Run by `supabase db reset`. |
| Bootstrap script (target) | First super-admin only; see ADR 0009. No facility data. | production, dev | Idempotent, service key from environment, no credential in the repo. Not implemented yet. |

## **6.2 Running Seeds**

```bash
# Local: reset applies migrations and supabase/seeds/seed.sql automatically
supabase db reset

# Shared environments: apply only reference data, then environment-specific files
psql "$DATABASE_URL" -f supabase/seeds/001_seed_regions.sql
psql "$DATABASE_URL" -f supabase/seeds/002_seed_roles.sql
psql "$DATABASE_URL" -f supabase/seeds/003_seed_equipment_categories.sql
```

UAT credentials are provisioned through Supabase Auth for shared staging, not by loading `005_seed_users_uat.sql` into a shared database. That file exists for local reset only. The full group/environment matrix and verification steps are in [`SEEDS.md`](SEEDS.md).

**WARNING:** Never run dev/ or staging/ seed files against the production database. Add an environment check guard at the top of each dev/staging seed file: DO \$\$ BEGIN IF current_database() LIKE '%prod%' THEN RAISE EXCEPTION 'Do not run dev seeds on production'; END IF; END \$\$;

# **7\. National-Scale Facility Onboarding**

Onboarding 10,000+ facilities is a structured data migration operation — not a manual process. The IHSS platform provides a batch onboarding pipeline that ingests facility data from Kemenkes's official ASPAK facility registry, maps it to the IHSS schema, creates facility records and admin users, and dispatches credential emails/SMS.

## **7.1 Onboarding Data Sources**

| **Source** | **Data Provided** | **Format** | **Notes** |
| ---------------- | ----------------------------------------------------------------------------- | ------------------------------ | --------------------------------------------------------------------------------------------------------- |
| ASPAK (Kemenkes) | Facility name, ASPAK code, type (Puskesmas/RSUD), province, kab/kota, address | CSV export or API | Primary source of truth for facility codes. De-duplicate against existing facilities table before import. |
| Dinas Kesehatan | Local facility contact person, phone, email for initial admin account | Excel template provided by the platform team; Dinas Kesehatan fills in per their facilities. |
| Platform Internal | Equipment allocation — which devices are shipped to which facilities | Internal ERP CSV export | Drives the distribution records and equipment facility_id assignments. |

## **7.2 Facility Onboarding CSV Template**

```csv
facility_code,aspak_code,facility_name,facility_type,province_code,city_code,district_name,address,facility_phone,facility_email,admin_full_name,admin_phone,admin_email
PSKMS-BDG-001,,Puskesmas Contoh,PUSKESMAS,32,3204,,Jl. Contoh 1,0220000000,contoh@example.test,Admin Contoh,081200000000,admin@example.test
```

Column rules:

| Column | Required | Rule |
|---|---|---|
| `facility_code` | No | Generated from type + city code when blank; must be unique |
| `aspak_code` | No | Unique when present |
| `facility_name` | Yes | Official name |
| `facility_type` | Yes | One of the enum values |
| `province_code` | Yes | 2 digits; must exist in `regions` |
| `city_code` | Yes | 4 digits; must exist in `regions` |
| `district_name` | No | Optional detail |
| `address` | No | Free text |
| `facility_phone` / `facility_email` | No | Contact data |
| `admin_full_name` | Yes | Initial Facility Admin |
| `admin_phone` / `admin_email` | Yes | Credential delivery |

## **7.3 Batch Onboarding Script**

The script is a target artifact; it does not exist in the repository yet. It is pseudocode with the invariants that matter.

```python
# scripts/onboard_batch.py (target; not implemented)
# Usage: python onboard_batch.py --file facilities.csv --env production --dry-run
# Provisions a Supabase Auth identity and an app profile. No local password hashes.
from supabase import create_client

supabase = create_client(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY)

def onboard_facility(row, dry_run=False):
    # 1. Resolve region by province_code + city_code; fail if absent.
    # 2. Reuse an existing facility_code; otherwise generate one.
    # 3. Invite the admin through the Auth Admin API (idempotent by email).
    # 4. Upsert facilities, users, and the Facility Admin role in one transaction.
    # 5. Queue credential delivery; never print or store the password.
    ...

# Main loop: read CSV, call onboard_facility, commit in batches,
# record per-row failures, and never abort the whole batch for one bad row.
```

Invariants:

1. One CSV row produces at most one facility and one admin.
2. Re-running the same CSV is a no-op for existing rows.
3. Auth creation happens before the profile insert; an orphan Auth user is reported, not silently left.
4. A failed row is logged with its line number and reason.
5. Dry run performs every check and writes nothing.

## **7.4 Onboarding Execution Plan (10,000 Facilities)**

| **Phase** | **Scope** | **Method** | **Timeline** | **Notes** |
| ----------------------- | ----------------------------------------------------------------- | -------------------------------------------------------------------------------------- | ------------ | ---------------------------------------------------------------------------------------------------------- |
| Phase 1 — Pilot | 100 facilities (2 provinces: Jawa Barat, DKI Jakarta) | Manual dry-run + batch script, supervised by Project Manager | Week 1–2 | Validate data quality, credential delivery, and login success rate. Target: ≥ 95% successful first logins. |
| Phase 2 — Java | ~3,000 facilities (Java provinces) | Batch script with parallelised runs (10 concurrent workers) | Week 3–5 | Monitor DB connection pool utilization. Use BATCH_SIZE=50 to avoid long transactions. |
| Phase 3 — Outer Islands | ~4,000 facilities (Sumatra, Kalimantan, Sulawesi, Bali, NTB, NTT) | Batch script + coordination with provincial Dinas Kesehatan for data collection | Week 6–9 | Data quality typically lower in outer provinces — dedicate 1 day per province for CSV validation. |
| Phase 4 — 3T Regions | ~3,000 facilities (Papua, Maluku, remote areas) | Batch script + alternative credential delivery (email via Supabase Email (built-in), with optional SMS fallback where needed) | Week 10–14 | Expect higher first-login failure rates; assign Field Engineers to assist. |

## **7.5 Post-Onboarding Validation**

```sql
-- Run after each batch.
-- 1. Facilities without an active admin (expected 0).
SELECT f.facility_code, f.name
FROM facilities f
LEFT JOIN users u ON u.facility_id = f.id AND u.is_active
WHERE u.id IS NULL AND f.is_active;

-- 2. Admins who have not changed their first-login password.
SELECT count(*) AS pending_password_changes
FROM users
WHERE is_first_login AND is_active;

-- 3. Orphaned region references (expected 0).
SELECT f.facility_code, f.region_id
FROM facilities f
LEFT JOIN regions r ON r.id = f.region_id
WHERE r.id IS NULL;

-- 4. Duplicate facility codes (expected 0 rows).
SELECT facility_code, count(*)
FROM facilities
GROUP BY facility_code
HAVING count(*) > 1;

-- 5. Onboarding progress by province.
SELECT r.province_name,
       count(f.id) AS total_facilities,
       count(u.id) AS with_admin_users
FROM regions r
LEFT JOIN facilities f ON f.region_id = r.id
LEFT JOIN users u ON u.facility_id = f.id AND u.is_active
GROUP BY r.province_name
ORDER BY r.province_name;
```

# **8\. Ongoing Schema Migrations (Zero-Downtime)**

As the IHSS platform evolves through its 4-phase roadmap, the schema will require changes. All schema changes must follow the zero-downtime migration principles below to preserve the 99.9% availability SLA.

## **8.1 Zero-Downtime Migration Principles**

| **Principle** | **Description** | **Safe?** |
| ----------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------- |
| Add nullable column | ALTER TABLE equipment ADD COLUMN notes TEXT; — Adding a nullable column is instant and non-blocking in Supabase (PostgreSQL). | Yes - Safe |
| Add column with DEFAULT | ALTER TABLE equipment ADD COLUMN is_verified BOOLEAN DEFAULT false; — Supabase (PostgreSQL) writes the default lazily in PG11+, no table rewrite. | Yes - Safe (PG11+) |
| Create new index CONCURRENTLY | CREATE INDEX CONCURRENTLY idx_new ON equipment(product_code); — Does not lock the table. May take minutes on large tables. | Yes - Safe |
| Add NOT NULL column | ALTER TABLE … ADD COLUMN col TYPE NOT NULL; — Requires table rewrite and locks writes. NEVER do this in production directly. | No - Unsafe — use expand/contract |
| Rename column | ALTER TABLE … RENAME COLUMN old TO new; — Breaks existing queries immediately. Old application code will fail. | No - Unsafe — use expand/contract |
| Drop column | ALTER TABLE … DROP COLUMN col; — Breaks old app code still referencing it. Safe only after all app code removed. | Deploy app first |
| Add foreign key | ALTER TABLE … ADD CONSTRAINT fk … — Validates entire table. Use NOT VALID then VALIDATE CONSTRAINT separately to avoid locks. | Use NOT VALID pattern |
| Change column type | ALTER TABLE … ALTER COLUMN … TYPE … — Usually requires table rewrite. Use expand/contract pattern. | No - Unsafe — use expand/contract |

## **8.2 The Expand / Contract Pattern**

```sql
-- Example: rename equipment.notes to equipment.internal_notes.
-- Step 1 EXPAND (new migration): add the new column alongside the old.
ALTER TABLE equipment ADD COLUMN internal_notes TEXT;

-- Step 2 MIGRATE (background job, not a migration):
-- UPDATE equipment SET internal_notes = notes
-- WHERE internal_notes IS NULL AND notes IS NOT NULL;
-- Run in batches: WHERE id > $last_id ORDER BY id LIMIT 1000;

-- Step 3 APPLICATION: deploy v2 that writes both columns.

-- Step 4 CONTRACT (later migration, after backfill and v2 are live):
ALTER TABLE equipment DROP COLUMN notes;
```

Rules: expand is additive; migration is batched and resumable; contract is a separate, authorised change. Never combine all three in one deployment.

## **8.3 Adding NOT NULL Columns Safely**

```sql
-- Step A: add the column as nullable.
ALTER TABLE fault_tickets ADD COLUMN priority_level INTEGER;

-- Step B (background, batched): backfill existing rows.
-- UPDATE fault_tickets SET priority_level = 3 WHERE priority_level IS NULL;

-- Step C: validate without a long lock, then set NOT NULL.
ALTER TABLE fault_tickets
  ADD CONSTRAINT chk_priority_level_notnull
  CHECK (priority_level IS NOT NULL) NOT VALID;

ALTER TABLE fault_tickets VALIDATE CONSTRAINT chk_priority_level_notnull;

ALTER TABLE fault_tickets ALTER COLUMN priority_level SET NOT NULL;
ALTER TABLE fault_tickets DROP CONSTRAINT chk_priority_level_notnull;
```

## **8.4 Standard Migration Workflow**

| **Step** | **Action** | **Command / Tool** | **Environment** |
| ------------------------ | ------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------- | --------------- |
| 1\. Write | Create new migration SQL file following naming convention | Text editor → git commit to feature branch | Local dev |
| 2\. Test Dev | Apply migration to local dev database | supabase db push (dev/staging project) | Dev |
| 3\. Test Staging | Apply migration to staging database in CI pipeline | supabase db push (staging) — auto on PR merge to staging branch | Staging |
| 4\. UAT Verification | QA team validates no regressions introduced by schema change; affected test cases re-run | UAT Defect Log | Staging |
| 5\. Production Deploy | Apply migration to production database — CI/CD pipeline applies migration BEFORE deploying new app code | supabase db push / migration apply in GitHub Actions deploy workflow | Production |
| 6\. Verify | Confirm migration applied: supabase migration list shows migration applied | supabase migration list | Production |
| 7\. Rollback (if needed) | Execute paired rollback script if critical issue found post-deploy (see Section 9) | psql \$DATABASE_URL -f db/rollbacks/U0{N}\__rollback.sql | Production |

## **8.5 CI/CD Pipeline Integration**

The repository workflow (`.github/workflows/ci.yml`) runs the app checks and a separate database job. The deploy workflow below is a target; it does not exist yet.

```yaml
# .github/workflows/deploy.yml (target; not implemented)
name: Deploy
on:
  push:
    branches: [main]
jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: supabase/setup-cli@v1
      - name: Apply database migrations
        run: supabase db push
        env:
          SUPABASE_ACCESS_TOKEN: ${{ secrets.SUPABASE_ACCESS_TOKEN }}
          SUPABASE_DB_PASSWORD: ${{ secrets.PROD_DB_PASSWORD }}
      - name: Deploy app
        run: npx wrangler deploy
```

Order: migrate first, then deploy code that expects the new schema. A migration must be backward-compatible with the currently deployed code.

# **9\. Rollback Procedures**

**CRITICAL:** Database rollbacks are HIGH-RISK operations. They should only be executed by the Database Admin with explicit approval from the Technical Lead. Always take a snapshot backup immediately before executing a rollback.

## **9.1 Rollback Decision Tree**

| **Scenario** | **Action** | **Severity** |
| --------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------- | ---------------------------- |
| New app code deployed with bug; schema unchanged | Roll back ONLY the application code via Cloudflare Workers rollback. No DB action needed. | Low — standard app rollback |
| Schema migration applied; old app code incompatible; data not yet written to new column | Execute U{NNN} undo script; then redeploy old app version. | Medium — coordinate with PM |
| Schema migration applied; data written to new schema; cannot undo cleanly | DO NOT rollback schema. Fix-forward with a new corrective migration. Engage Technical Lead. | High — no rollback possible |
| Corruption or data loss detected in production | Restore from point-in-time backup (PITR). Accept data loss since last backup if no other option. Engage Kemenkes immediately. | Critical — incident response |

## **9.2 Application Rollback (Cloudflare Workers)**

```bash
# Roll back the Worker to the previous deployment. No database change.
npx wrangler rollback --message "Rollback to previous stable deployment"
```

Application rollback is safe only when the database change was backward-compatible. If the new code required a new column, fix forward instead.

## **9.3 Schema Rollback (Undo Migration)**

`supabase/rollbacks/` exists but contains no scripts. Supabase CLI does not run down-migrations automatically.

| Situation | Action |
|---|---|
| Additive change, app rolled back | Leave the schema; the old app ignores the new column |
| Destructive change already applied | Fix forward with a corrective migration |
| Data corruption | PITR or restore, then verify |
| Local development | `supabase db reset` from migrations |

```bash
# Forward fix example: reverting a rename without editing history.
# 1. Write a new timestamped migration that restores the old shape.
# 2. Apply it; never delete an applied migration.
supabase migration new restore_previous_shape
supabase db push
```

Never edit an applied migration in a shared environment. Never delete a row from migration history by hand.

## **9.4 Point-in-Time Recovery (PITR)**

```bash
# Supabase PITR restores the whole database to a past instant.
# Every change after that instant is lost.
# 1. Identify the recovery timestamp (for example, 5 minutes before the incident).
TARGET_TIME='2026-04-19T14:30:00Z'

# 2. Restore to a clone first, not to production.
#    Use the Supabase dashboard or Management API for the project.

# 3. Verify the clone: row counts, RLS spot checks, recent audit rows.

# 4. Promote the clone, update Worker secrets, redeploy.

# 5. Record the incident and notify Kemenkes within 2 hours.
```

Commands differ by Supabase plan and CLI version. Follow the provider's current recovery procedure; do not script a destructive restore from memory.

# **10\. Backup & Recovery Strategy**

| **Backup Type** | **Frequency** | **Retention** | **Recovery Time Objective (RTO)** | **Recovery Point Objective (RPO)** |
| ---------------------------------- | ------------------------------------- | --------------------- | ---------------------------------- | ---------------------------------- |
| Automated Snapshot (Supabase managed PostgreSQL) | Daily at 02:00 WIB (off-peak) | 30 days rolling | ~2 hours | ~24 hours |
| Point-in-Time Recovery (PITR) | Continuous transaction log shipping | 7 days | ~30 minutes | ~5 minutes |
| Pre-Migration Snapshot | Before every production migration run | 14 days | ~2 hours | Moment of snapshot |
| Logical Dump (supabase db dump / pg_dump) | Weekly on Sunday 01:00 WIB | 90 days (R2 archive) | ~4 hours (restore time for 100GB+) | ~7 days |

**TIP:** For the national-scale database (projected 50–200GB after 18 months), the logical dump restore time may exceed RTO. Prioritize PITR for operational recovery and keep logical dumps for long-term archive and compliance only.

## **10.1 Backup Verification (Monthly)**

The following verification procedure must be run monthly by the Database Admin to confirm backup integrity:

5. Trigger a PITR clone to a test instance using a timestamp from 24 hours ago
6. Run the post-onboarding validation queries (Section 7.5) against the clone
7. Verify row counts match expected ranges for key tables
8. Confirm RLS policies are present and enforced on the clone
9. Destroy the test clone after verification
10. Log the result in the monthly ops report with timestamp and DBA name

# **11\. Database Performance Monitoring**

At national scale (10,000+ facilities, 100,000+ assets), proactive query performance monitoring is essential. The following queries support the Database Admin in identifying issues before they affect users.

## **11.1 Slow Query Detection**

```
-- Enable slow query logging in postgresql.conf:-- log_min_duration_statement = 500 -- log queries taking > 500ms-- Identify slow queries via pg_stat_statements extensionSELECT LEFT(query, 100) AS query_snippet, calls, ROUND(mean_exec_time::numeric, 2) AS avg_ms, ROUND(total_exec_time::numeric, 2) AS total_ms, rowsFROM pg_stat_statementsWHERE mean_exec_time > 200 -- queries averaging > 200msORDER BY mean_exec_time DESCLIMIT 20;
```

## **11.2 Index Usage Analysis**

```
-- Find indexes that are defined but rarely or never used-- (candidates for removal to reduce write overhead)SELECT schemaname, tablename, indexname, idx_scan AS index_scans, pg_size_pretty(pg_relation_size(indexrelid)) AS index_sizeFROM pg_stat_user_indexesWHERE idx_scan < 100 -- fewer than 100 scans since last stats reset -- exclude migration tooling tables if presentORDER BY idx_scan ASC, pg_relation_size(indexrelid) DESC;
```

## **11.3 Table Bloat Check**

```
-- Detect tables with significant dead tuple bloat (need VACUUM)SELECT relname AS table_name, n_live_tup AS live_rows, n_dead_tup AS dead_rows, ROUND(n_dead_tup::numeric / NULLIF(n_live_tup + n_dead_tup, 0) * 100, 1) AS dead_pct, last_autovacuum, pg_size_pretty(pg_total_relation_size(oid)) AS total_sizeFROM pg_stat_user_tablesWHERE n_dead_tup > 10000ORDER BY dead_pct DESC;
```

## **11.4 Connection Pool Health**

```
-- Monitor active connections vs Supabase connection pooling limitsSELECT state, wait_event_type, wait_event, COUNT(*) AS connection_countFROM pg_stat_activityWHERE datname = 'ihss_production'GROUP BY state, wait_event_type, wait_eventORDER BY connection_count DESC;-- Alert threshold: if 'idle in transaction' > 20 connections-- or total connections approach max_connections (per Supabase pooler limits)
```

# **12\. Database Security Controls**

| **Control** | **Implementation** | **Verification** |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| Encryption at rest | AES-256 via Supabase managed PostgreSQL managed encryption. No unencrypted volumes. | Supabase Dashboard / Cloudflare Dashboard → Encryption tab |
| Encryption in transit | TLS 1.3 enforced for all connections. sslmode=require in all connection strings. | pg_stat_ssl: SELECT \* FROM pg_stat_ssl WHERE ssl = false; — should return 0 rows |
| Role separation | App requests use managed `authenticated`; migrations run as project owner. The browser never holds a DDL-capable or service-role credential. | `select current_user;` and project role list |
| RLS enforcement | ALTER TABLE … ENABLE ROW LEVEL SECURITY applied to all tenant-scoped tables. | SELECT tablename FROM pg_tables WHERE rowsecurity = true; |
| No direct production access | Production database only accessible from Cloudflare/Supabase secure network access (Cloudflare Workers service). No public IP. SSH tunnel required for DBA access. | Supabase Dashboard / Cloudflare Dashboard → Connections → Public IP = Disabled |
| Audit log immutability | `authenticated` has no INSERT/UPDATE/DELETE on `audit_log`; INSERT comes from the `SECURITY DEFINER` audit trigger. A trigger rejects UPDATE/DELETE even for the owner. | `REVOKE UPDATE, DELETE ON audit_log FROM authenticated;` and `\dp audit_log` |
| Storage bucket policies | Supabase Storage buckets private by default; server-signed upload/download URLs; role/facility-scoped policies for evidence, PM proofs, handover docs, QR codes. | Verify bucket policies in Supabase dashboard; confirm anonymous access denied; signed URL expiry <= 1h |
| Credentials in Secret Manager | DATABASE_URL and all DB passwords stored in Cloudflare secrets/environment variables. Never in code, .env files, or Git. | GitHub repo scan: no hardcoded credentials (Gitleaks in CI) |
| PDP compliance | No patient identifiers stored. Facility and user PII only. Data retention policies configured (7-year archive). | Schema review: no IC/NIK/patient name/MRN columns in any table |

# **13\. Planned Maintenance Windows**

| **Window Type** | **Schedule** | **Duration** | **Activities** | **Stakeholder Notice** |
| ----------------------- | --------------------------------------- | -------------------- | ---------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| Regular Maintenance | Sunday 02:00–04:00 WIB (weekly) | Up to 2 hours | Apply Supabase CLI migrations migrations; VACUUM ANALYZE on large tables; index rebuilds; connection pool restart if needed | In-app banner 24 hours prior: 'Sistem akan dalam pemeliharaan Minggu, 02:00–04:00 WIB' |
| Emergency Patch | As needed, any time | 30 minutes – 4 hours | Critical security patches; emergency schema fixes; data corrections | Immediate in-app banner + WhatsApp notification to Dinas Kesehatan contacts |
| Major Version Migration | Quarterly (aligned with roadmap phases) | 4–8 hours | Large schema changes; data backfills; infrastructure upgrades | 2-week advance notice to Kemenkes; formal change request submitted |
| Backup Verification | First Sunday of each month, 06:00 WIB | 30 minutes | PITR clone validation; backup integrity check (Section 10.1) | No user impact — background DBA activity only |

**End of Database Migration & Seeding Guide**
