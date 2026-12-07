# **INDONESIA HEALTH SYSTEMS STRENGTHENING (IHSS)**

> **Canonical source for:** database migration, seeding, environment/bootstrap, and operational DB procedures. Defers to `ERD.md` for schema definitions.

_Equipment Lifecycle & Service Utilization Management_

**DB Migration & Seeding Guide**

_Schema Deployment, Facility Onboarding & Zero-Downtime Migration Procedures_

> **Status (Target Stack):** This document uses **Supabase CLI migrations + Supabase (Postgres/Auth/Storage) + Cloudflare**. Logical `V###` labels below are documentation IDs; actual migration files should use Supabase timestamped names. Validate commands against your Supabase project/CLI version before production use.

## Table of Contents

- [**1\. Document Purpose & Scope**](#1-document-purpose-scope)
- [**2\. Database Architecture Overview**](#2-database-architecture-overview)
  - [**2.1 Infrastructure**](#21-infrastructure)
  - [**2.2 Schema Design Principles**](#22-schema-design-principles)
- [**3\. Migration Tool Setup (Supabase CLI migrations)**](#3-migration-tool-setup-supabase-cli-migrations)
  - [**3.1 Directory Structure**](#31-directory-structure)
  - [**3.2 Supabase CLI migrations Configuration**](#32-supabase-cli-migrations-configuration)
  - [Legacy Supabase CLI migrations Config (Reference)](#legacy-supabase-cli-migrations-config-reference)
  - [**3.3 Migration Naming Convention**](#33-migration-naming-convention)
- [**4\. Initial Production Schema Deployment**](#4-initial-production-schema-deployment)
  - [**4.1 Pre-Deployment Checklist**](#41-pre-deployment-checklist)
  - [**4.2 Database User & Privilege Setup**](#42-database-user-privilege-setup)
  - [**4.3 Run Initial Migration**](#43-run-initial-migration)
  - [Run Migrations (CLI)](#run-migrations-cli)
- [**5\. Key Migration Scripts (Annotated)**](#5-key-migration-scripts-annotated)
  - [**V001 — Create Enum Types**](#v001-create-enum-types)
  - [**V006 — Equipment Master Table**](#v006-equipment-master-table)
  - [**V017 — Create All Indexes**](#v017-create-all-indexes)
  - [**V018 — Row-Level Security Policies**](#v018-row-level-security-policies)
  - [**V019 — Triggers**](#v019-triggers)
- [**6\. Seed Data Management**](#6-seed-data-management)
  - [**6.1 Seed Hierarchy**](#61-seed-hierarchy)
  - [**6.2 Running Seeds**](#62-running-seeds)
  - [Seed Execution Commands](#seed-execution-commands)
- [**7\. National-Scale Facility Onboarding**](#7-national-scale-facility-onboarding)
  - [**7.1 Onboarding Data Sources**](#71-onboarding-data-sources)
  - [**7.2 Facility Onboarding CSV Template**](#72-facility-onboarding-csv-template)
  - [Facility Onboarding CSV Template](#facility-onboarding-csv-template)
  - [**7.3 Batch Onboarding Script**](#73-batch-onboarding-script)
  - [Batch Onboarding Script (Reference)](#batch-onboarding-script-reference)
  - [**7.4 Onboarding Execution Plan (10,000 Facilities)**](#74-onboarding-execution-plan-10000-facilities)
  - [**7.5 Post-Onboarding Validation**](#75-post-onboarding-validation)
  - [Post-Onboarding Validation SQL](#post-onboarding-validation-sql)
- [**8\. Ongoing Schema Migrations (Zero-Downtime)**](#8-ongoing-schema-migrations-zero-downtime)
  - [**8.1 Zero-Downtime Migration Principles**](#81-zero-downtime-migration-principles)
  - [**8.2 The Expand / Contract Pattern**](#82-the-expand-contract-pattern)
  - [**8.3 Adding NOT NULL Columns Safely**](#83-adding-not-null-columns-safely)
  - [**8.4 Standard Migration Workflow**](#84-standard-migration-workflow)
  - [**8.5 CI/CD Pipeline Integration**](#85-cicd-pipeline-integration)
  - [CI/CD Deploy Workflow (Reference)](#cicd-deploy-workflow-reference)
- [**9\. Rollback Procedures**](#9-rollback-procedures)
  - [**9.1 Rollback Decision Tree**](#91-rollback-decision-tree)
  - [**9.2 Application Rollback (Cloudflare Workers)**](#92-application-rollback-cloudflare-workers)
  - [Application Rollback Command](#application-rollback-command)
  - [**9.3 Schema Rollback (Undo Migration)**](#93-schema-rollback-undo-migration)
  - [Schema Rollback Commands](#schema-rollback-commands)
  - [**9.4 Point-in-Time Recovery (PITR)**](#94-point-in-time-recovery-pitr)
  - [PITR Recovery Commands](#pitr-recovery-commands)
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

```
ihss-platform/
├── supabase/
│   ├── migrations/                  # Supabase CLI timestamped migrations
│   │   ├── 20260403000100_create_enums.sql              # logical V001
│   │   ├── 20260403000200_create_regions.sql            # logical V002
│   │   ├── ...
│   │   ├── 20260403001600_create_audit_log.sql          # logical V016
│   │   ├── 20260403001610_create_engineer_facility_assignments.sql # logical V016a
│   │   ├── 20260403001800_create_rls_policies.sql       # logical V018
│   │   └── 20260403001900_create_triggers.sql           # logical V019
│   ├── seeds/                       # Seed SQL/scripts (env-specific)
│   │   ├── 001_seed_regions.sql
│   │   ├── 002_seed_roles.sql
│   │   └── 003_seed_equipment_categories.sql
│   └── config.toml                  # Supabase CLI config
└── scripts/
    ├── onboard_batch.py             # Facility batch onboarding script
    └── validate_seed.py             # Post-seed validation script
```

## **3.2 Supabase CLI migrations Configuration**

```
## Legacy Supabase CLI migrations Config (Reference)

```properties
```toml
# supabase/config.toml (excerpt) - validate against your Supabase CLI version
[db]
port = 54322

[db.migrations]
schema_paths = []
```
```

```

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
| `seeds/production/init_system_users.sql` | Platform Admin accounts only. No facility data; facilities are onboarded by the batch process. | production only | Credentials provisioned through Supabase Auth invitations. Never store the password in the repo. |

## **6.2 Running Seeds**

```bash
# Local: reset applies migrations and supabase/seeds/seed.sql automatically
supabase db reset

# Shared environments: apply only reference data, then environment-specific files
psql "$DATABASE_URL" -f supabase/seeds/001_seed_regions.sql
psql "$DATABASE_URL" -f supabase/seeds/002_seed_roles.sql
psql "$DATABASE_URL" -f supabase/seeds/003_seed_equipment_categories.sql
```

UAT credentials are provisioned through Supabase Auth for shared staging, not by loading `005_seed_users_uat.sql` into a shared database. That file exists for local reset only.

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

Dinas Kesehatan representatives are provided this CSV template to supply contact data for their facilities:

```
## Facility Onboarding CSV Template

```csv
Template: ihss_facility_onboarding_template.csv# Column definitions:facility_code, # e.g., PSKMS-BDG-001 (auto-generated if blank)aspak_code, # From ASPAK registryfacility_name, # Official namefacility_type, # PUSKESMAS | RSUD | RSIA | RS_RUJUKAN | KLINIKprovince_code, # BPS 2-digit province code (e.g., 32)city_code, # BPS 4-digit kab/kota code (e.g., 3204)district_name, # Kecamatan (optional)address, # Full street addressfacility_phone, # Facility main phonefacility_email, # Facility emailadmin_full_name, # Initial Facility Admin nameadmin_phone, # Admin phone (+62 format)admin_email # Admin email (for credential delivery)
```

```

## **7.3 Batch Onboarding Script**

```
## Batch Onboarding Script (Reference)

```python
scripts/onboard_batch.py (reference pseudocode)
# Usage: python onboard_batch.py --file facilities.csv --env production --dry-run
# Provisions Supabase Auth identity + app user profile (ADR 0004). No local password hashes.
import csv, os
import psycopg2
from supabase import create_client

conn = psycopg2.connect(os.environ['DATABASE_URL'])
cur = conn.cursor()
supabase = create_client(os.environ['SUPABASE_URL'], os.environ['SUPABASE_SERVICE_ROLE_KEY'])
BATCH_SIZE = 100def generate_facility_code(facility_type, city_code, seq): prefix = {'PUSKESMAS':'PSKMS','RSUD':'RSUD','RSIA':'RSIA'}[facility_type] return f'{prefix}-{city_code}-{seq:03d}'# Passwords are managed by Supabase Auth; no local temp password generation.def onboard_facility(row, dry_run=False): # 1. Lookup region_id from province_code + city_code cur.execute('SELECT id FROM regions WHERE province_code=%s AND city_code=%s', (row['province_code'], row['city_code'])) region = cur.fetchone() if not region: raise ValueError(f'Region not found: {row["province_code"]}/{row["city_code"]}') # 2. Generate facility_code if not provided fc = row['facility_code'] or generate_facility_code(...) # 3. Check for existing facility (idempotent) cur.execute('SELECT id FROM facilities WHERE facility_code=%s', (fc,)) if cur.fetchone(): print(f'SKIP (exists): {fc}') return if dry_run: print(f'DRY RUN OK: {fc} — {row["facility_name"]}') return # 4. Insert facility cur.execute(''' INSERT INTO facilities (facility_code,aspak_code,name,facility_type,region_id,address,phone,email) VALUES (%s,%s,%s,%s,%s,%s,%s,%s) RETURNING id ''', (fc, row['aspak_code'], row['facility_name'], row['facility_type'], region[0], row['address'], row['facility_phone'], row['facility_email'])) facility_id = cur.fetchone()[0] # 5. Lookup FACILITY_ADMIN role_id cur.execute("SELECT id FROM roles WHERE role_name='FACILITY_ADMIN'") role_id = cur.fetchone()[0] # 6. Generate temp password and hash # Supabase Auth invite/reset handles credential delivery auth_res = supabase.auth.admin.invite_user_by_email(row['admin_email'])
 auth_user_id = auth_res.user.id # 7. Insert user cur.execute(''' INSERT INTO users (auth_user_id,facility_id,role_id,username,full_name,email,phone,is_first_login) VALUES (%s,%s,%s,%s,%s,%s,%s,true) ''', (auth_user_id, facility_id, role_id, fc, row['admin_full_name'], row['admin_email'], row['admin_phone'])) # 8. Queue credential delivery (via Cloudflare Queues → Supabase Email) dispatch_credentials(fc, row['admin_email'], row['admin_phone']) print(f'ONBOARDED: {fc} — {row["facility_name"]} — admin: {fc}')# Main batch loopwith open(args.file) as f: reader = csv.DictReader(f) for i, row in enumerate(reader): try: onboard_facility(row, dry_run=args.dry_run) if i % BATCH_SIZE == 0: conn.commit() # commit in batches except Exception as e: print(f'ERROR row {i}: {e}') conn.rollback()conn.commit()conn.close()
```

```

## **7.4 Onboarding Execution Plan (10,000 Facilities)**

| **Phase** | **Scope** | **Method** | **Timeline** | **Notes** |
| ----------------------- | ----------------------------------------------------------------- | -------------------------------------------------------------------------------------- | ------------ | ---------------------------------------------------------------------------------------------------------- |
| Phase 1 — Pilot | 100 facilities (2 provinces: Jawa Barat, DKI Jakarta) | Manual dry-run + batch script, supervised by Project Manager | Week 1–2 | Validate data quality, credential delivery, and login success rate. Target: ≥ 95% successful first logins. |
| Phase 2 — Java | ~3,000 facilities (Java provinces) | Batch script with parallelised runs (10 concurrent workers) | Week 3–5 | Monitor DB connection pool utilization. Use BATCH_SIZE=50 to avoid long transactions. |
| Phase 3 — Outer Islands | ~4,000 facilities (Sumatra, Kalimantan, Sulawesi, Bali, NTB, NTT) | Batch script + coordination with provincial Dinas Kesehatan for data collection | Week 6–9 | Data quality typically lower in outer provinces — dedicate 1 day per province for CSV validation. |
| Phase 4 — 3T Regions | ~3,000 facilities (Papua, Maluku, remote areas) | Batch script + alternative credential delivery (email via Supabase Email (built-in), with optional SMS fallback where needed) | Week 10–14 | Expect higher first-login failure rates; assign Field Engineers to assist. |

## **7.5 Post-Onboarding Validation**

```
## Post-Onboarding Validation SQL

```sql
scripts/validate_onboarding.sql-- Run after each batch to verify data integrity-- 1. Count facilities without admin users (should be 0)SELECT f.facility_code, f.nameFROM facilities fLEFT JOIN users u ON u.facility_id = f.idWHERE u.id IS NULL AND f.is_active = true;-- 2. Count admin users who haven't changed first-login password yetSELECT COUNT(*) AS pending_password_changesFROM usersWHERE is_first_login = true AND is_active = true;-- 3. Detect facilities with invalid region_id (orphaned)SELECT f.facility_code, f.name, f.region_idFROM facilities fLEFT JOIN regions r ON r.id = f.region_idWHERE r.id IS NULL;-- 4. Duplicate facility codes (should return empty)SELECT facility_code, COUNT(*)FROM facilitiesGROUP BY facility_codeHAVING COUNT(*) > 1;-- 5. Summary: onboarding progressSELECT r.province_name, COUNT(f.id) AS total_facilities, SUM(CASE WHEN u.id IS NOT NULL THEN 1 ELSE 0 END) AS with_admin_users, SUM(CASE WHEN u.is_first_login = false THEN 1 ELSE 0 END) AS logged_in_at_least_onceFROM regions rLEFT JOIN facilities f ON f.region_id = r.idLEFT JOIN users u ON u.facility_id = f.idGROUP BY r.province_nameORDER BY r.province_name;
```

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

This pattern allows backward-compatible schema changes across multiple deployments without locking tables or requiring downtime.

1. EXPAND: Add the new column (nullable), new table, or new constraint alongside the old one. Deploy a new application version that writes to BOTH old and new columns simultaneously.
2. MIGRATE: Run a background migration to backfill the new column from the old one for existing rows (batch by batch to avoid lock contention).
3. VERIFY: Confirm all rows are backfilled and the new column has no NULL values (if NOT NULL is required).
4. CONTRACT: Deploy a new application version that reads from the new column only. Then drop the old column in a new migration.

```
-- Example: Rename equipment.notes → equipment.internal_notes (expand/contract)-- Step 1 EXPAND (Migration V021): Add new column alongside oldALTER TABLE equipment ADD COLUMN internal_notes TEXT;-- Step 2 MIGRATE (run as background job, not in migration file):-- UPDATE equipment SET internal_notes = notes-- WHERE internal_notes IS NULL AND notes IS NOT NULL;-- Run in batches: WHERE id > $last_id LIMIT 1000;-- Step 3 APPLICATION: Deploy v2 writing to both notes AND internal_notes-- Step 4 CONTRACT (Migration V022 — after app v2 deployed and backfill complete):ALTER TABLE equipment DROP COLUMN notes;-- Application v3 reads from internal_notes only.
```

## **8.3 Adding NOT NULL Columns Safely**

```
-- Safe pattern for adding NOT NULL column to large table-- Migration V023: Step A — add nullable firstALTER TABLE fault_tickets ADD COLUMN priority_level INTEGER;-- Background job (outside migration): backfill all existing rows-- UPDATE fault_tickets SET priority_level = 3 WHERE priority_level IS NULL;-- Migration V024: Step B — add NOT NULL constraint (after backfill complete)-- Uses NOT VALID to skip historical rows (already backfilled), then validateALTER TABLE fault_tickets ADD CONSTRAINT chk_priority_level_notnull CHECK (priority_level IS NOT NULL) NOT VALID;-- Validate in a separate transaction (non-blocking in PG12+)ALTER TABLE fault_tickets VALIDATE CONSTRAINT chk_priority_level_notnull;-- Migration V025: Step C — convert to true NOT NULL (fast, uses constraint proof)ALTER TABLE fault_tickets ALTER COLUMN priority_level SET NOT NULL;ALTER TABLE fault_tickets DROP CONSTRAINT chk_priority_level_notnull;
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

```
## CI/CD Deploy Workflow (Reference)

```yaml
```yaml
# .github/workflows/deploy-prod.yml (excerpt - validate for your project)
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
      - name: Deploy app to Cloudflare
        run: npx wrangler deploy
```
```

```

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

```
## Application Rollback Command

```bash
Roll back application to previous revision (no DB changes needed)wrangler rollback --message "Rollback to previous stable deployment"
```

```

## **9.3 Schema Rollback (Undo Migration)**

```
## Schema Rollback Commands

```bash
Step 1: Take an immediate backup before rollback# Use Supabase dashboard/API for backups (project backup/PITR)# Step 2: Verify the undo script exists and review itcat db/rollbacks/U021__rollback_aspak_sync_log.sql# Step 3: Execute undo script in a transactionpsql $DATABASE_URL << 'EOF'BEGIN;-- Paste contents of undo script here for review before committing\i db/rollbacks/U021__rollback_aspak_sync_log.sql-- Review output; if all correct:COMMIT;-- If anything wrong: ROLLBACK;EOF# Step 4: Manually update Supabase CLI migrations history to remove the reverted migration# Update migration history only with the approved Supabase recovery procedure for your CLI version; verify with `supabase migration list`.
```

```

## **9.4 Point-in-Time Recovery (PITR)**

```
## PITR Recovery Commands

```bash
For catastrophic data loss — Supabase point-in-time recovery (PITR)# WARNING: This restores the ENTIRE database to a past state.# All changes since the restore point will be LOST.# 1. Identify the recovery timestamp (e.g., 5 minutes before incident)TARGET_TIME='2026-04-19T14:30:00Z'# 2. Create a clone of production at the target time (non-destructive first step)# Supabase PITR/restore (use Supabase dashboard or management API) ihss-prod-db ihss-recovery-clone \ --point-in-time=$TARGET_TIME# 3. Verify the clone data integrity# (Connect to ihss-recovery-clone and inspect critical tables)# 4. If verified correct, promote clone to production# (Update connection strings in Cloudflare secrets/environment variables; redeploy Cloudflare Workers)# 5. Delete the corrupted production instance# 6. Document the incident and notify Kemenkes within 2 hours
```

```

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
