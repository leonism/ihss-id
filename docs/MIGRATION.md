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
| Row-Level Security (RLS) | RLS enabled on all tables with facility-scoped data. Session variables app.facility_id, app.region_id, app.user_id, and app.role set by the API middleware on each connection. |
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
- Application database user (ihss_app) and admin user (ihss_admin) created with correct privileges
- SSL certificate configured; TLS 1.3 enforced; connection string validated
- Supabase connection pooling configured and pointing to new instance
- Supabase Storage buckets created and access policies applied
- Supabase CLI installed on deployment runner and authenticated to target project
- All environment variables set in CI/CD secrets: DB_HOST, DB_NAME, DB_USER, DB_PASSWORD, APP_DB_USER
- Database backup strategy confirmed active (automated snapshots enabled)

## **4.2 Database User & Privilege Setup**

```
-- Run as Supabase (PostgreSQL) superuser (ihss_admin) on fresh instance-- 1. Create application role (used by API server via Supabase connection pooling)CREATE ROLE ihss_app LOGIN PASSWORD '${STRONG_APP_PASSWORD}';-- 2. Create schema and grant ownershipCREATE SCHEMA IF NOT EXISTS public;GRANT USAGE ON SCHEMA public TO ihss_app;-- 3. Grant default privileges for tables created in future migrations
-- NOTE: This grants DELETE on future tables; audit_log MUST explicitly REVOKE UPDATE,DELETE after creation.
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO ihss_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO ihss_app;
-- 4. Create authenticator role for RLS (Supabase pattern)
CREATE ROLE authenticator NOINHERIT LOGIN PASSWORD '${AUTHENTICATOR_PASSWORD}';
GRANT ihss_app TO authenticator;
-- 5. Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp"; -- gen_random_uuid()
CREATE EXTENSION IF NOT EXISTS "pg_trgm"; -- trigram indexes for search
CREATE EXTENSION IF NOT EXISTS "unaccent"; -- Indonesian text search normalization
```

## **4.3 Run Initial Migration**

```
## Run Migrations (CLI)

```bash
```bash
# Validate/apply migrations with Supabase CLI (example)
supabase db lint
supabase db push
supabase migration list
```
```

```

# **5\. Key Migration Scripts (Annotated)**

## **Logical V001 — Create Enum Types**

```
-- V001__create_enums.sql-- Define all Supabase (PostgreSQL) ENUM types used across the schema.-- IMPORTANT: Adding a value to an existing ENUM requires ALTER TYPE ... ADD VALUE-- and cannot be done inside a transaction in Supabase (PostgreSQL) < 12. Use a new migration.CREATE TYPE equipment_status AS ENUM ( 'PENDING_DELIVERY', 'ON_DELIVERY', 'DELIVERED', 'INSTALLATION', 'FUNCTIONAL_TEST', 'TRAINING', 'HANDOVER', 'ACTIVE', 'UNDER_MAINTENANCE', 'DOWNTIME', 'DECOMMISSIONED');CREATE TYPE facility_type AS ENUM ('PUSKESMAS','RSUD','RSIA','RS_RUJUKAN','KLINIK');CREATE TYPE ticket_status AS ENUM ('PENDING','ON_PROGRESS','SELESAI');CREATE TYPE ticket_fault AS ENUM ('HARDWARE','SOFTWARE','POWER_BATTERY','OTHER');CREATE TYPE followup_action AS ENUM ('SERVICE','RETURN','DISKUSI');CREATE TYPE test_result AS ENUM ('LULUS','GAGAL','PENDING');CREATE TYPE training_status AS ENUM ('MENUNGGU_JADWAL','TERJADWAL','LULUS','GAGAL','BELUM_DILAKSANAKAN');CREATE TYPE pm_status AS ENUM ('BELUM_SELESAI','SELESAI');CREATE TYPE downtime_status AS ENUM ('ON_PROGRESS','RESOLVED');CREATE TYPE trigger_type AS ENUM ('MANUAL','AUTO_SLA');CREATE TYPE notif_type AS ENUM ( 'PM_DUE','TICKET_CREATED','TICKET_RESPONDED', 'TICKET_RESOLVED','SLA_BREACH','DELIVERY_ARRIVED','HANDOVER_COMPLETE');CREATE TYPE audit_action AS ENUM ( 'CREATE','UPDATE','DELETE','STATUS_CHANGE','LOGIN','FILE_UPLOAD');
```

## **Logical V006 — Equipment Master Table**

```
-- V006__create_equipment.sqlCREATE TABLE equipment ( id UUID PRIMARY KEY DEFAULT gen_random_uuid(), product_code VARCHAR(50) NOT NULL, serial_number VARCHAR(100) NOT NULL UNIQUE, product_name VARCHAR(200) NOT NULL, category_id UUID NOT NULL REFERENCES equipment_categories(id), facility_id UUID REFERENCES facilities(id), -- nullable: in-transit status equipment_status NOT NULL DEFAULT 'PENDING_DELIVERY', manufacturer VARCHAR(100), manufacture_date DATE, warranty_expiry DATE, aspak_registered BOOLEAN NOT NULL DEFAULT false, qr_code_url TEXT, last_maintenance_at TIMESTAMPTZ, notes TEXT, created_at TIMESTAMPTZ NOT NULL DEFAULT now(), updated_at TIMESTAMPTZ NOT NULL DEFAULT now());-- Enable RLS immediately after table creationALTER TABLE equipment ENABLE ROW LEVEL SECURITY;
```

## **Logical V017 — Create All Indexes**

```
-- V017__create_indexes.sql-- Equipment indexesCREATE UNIQUE INDEX idx_equipment_serial ON equipment(serial_number);CREATE INDEX idx_equipment_facility_status ON equipment(facility_id, status);CREATE INDEX idx_equipment_status ON equipment(status);-- Distribution indexesCREATE INDEX idx_dist_facility_status ON distributions(facility_id, status);-- Fault ticket indexes (critical for SLA job performance)CREATE INDEX idx_ticket_facility_status ON fault_tickets(facility_id, status);CREATE INDEX idx_ticket_sla ON fault_tickets(sla_deadline, status) WHERE status = 'PENDING'; -- partial index: only indexes rows needing SLA checkCREATE INDEX idx_ticket_assigned ON fault_tickets(assigned_to, status);-- Downtime indexesCREATE INDEX idx_downtime_equipment ON downtime_records(equipment_id, status);CREATE INDEX idx_downtime_facility ON downtime_records(facility_id, status);-- PM indexes (critical for due-date alert job)CREATE INDEX idx_pm_due_date ON maintenance_schedules(due_date, status) WHERE status = 'BELUM_SELESAI'; -- partial indexCREATE INDEX idx_pm_equipment_counter ON maintenance_schedules(equipment_id, counter DESC);CREATE INDEX idx_pm_facility ON maintenance_schedules(facility_id, status, due_date ASC);-- Notification indexCREATE INDEX idx_notifications_user ON notifications(user_id, is_read, created_at DESC);-- Full-text search on equipmentCREATE INDEX idx_fts_equipment ON equipment USING GIN(to_tsvector('simple', product_name || ' ' || serial_number));-- Facility code lookupCREATE UNIQUE INDEX idx_facility_code ON facilities(facility_code);CREATE UNIQUE INDEX idx_user_username ON users(username);
```

## **Logical V018 — Row-Level Security Policies**

```
-- V018__create_rls_policies.sql-- RLS enforces data isolation per facility_id and role.-- The application middleware sets these session variables on each request:-- SET app.facility_id = '<uuid>';-- SET app.region_id = '<uuid>';-- SET app.user_id = '<uuid>';-- SET app.role = 'FACILITY_ADMIN';
-- app.region_id must be derived from verified user jurisdiction (users.region_id for DINAS_KESEHATAN), not client input.-- EQUIPMENT: Facility Admin own facility; FE assigned facilities; DK regional; Platform Admin/Kemenkes global
CREATE POLICY equipment_access ON equipment FOR ALL TO ihss_app USING (
  current_setting('app.role', true) IN ('PLATFORM_ADMIN','KEMENKES')
  OR (current_setting('app.role', true) = 'FACILITY_ADMIN' AND facility_id = current_setting('app.facility_id', true)::UUID)
  OR (current_setting('app.role', true) = 'DINAS_KESEHATAN' AND facility_id IN (
      SELECT id FROM facilities WHERE region_id = current_setting('app.region_id', true)::UUID))
  OR (current_setting('app.role', true) = 'FIELD_ENGINEER' AND facility_id IN (
      SELECT facility_id FROM engineer_facility_assignments
      WHERE user_id = current_setting('app.user_id', true)::UUID AND is_active = true))
);-- NOTIFICATIONS: Each user sees only their ownCREATE POLICY notifications_own ON notifications FOR ALL TO ihss_app USING (user_id = current_setting('app.user_id')::UUID);-- AUDIT LOG: Read-only for Platform Admin and Kemenkes; no one else
ALTER TABLE audit_log ENABLE ROW LEVEL SECURITY;
REVOKE UPDATE, DELETE ON audit_log FROM ihss_app;
CREATE POLICY audit_admin_only ON audit_log FOR SELECT TO ihss_app
  USING (current_setting('app.role') IN ('PLATFORM_ADMIN','KEMENKES'));

-- Verify audit immutability grants (must show no UPDATE/DELETE for ihss_app)
-- SELECT grantee, privilege_type FROM information_schema.role_table_grants WHERE table_name='audit_log';
-- (Similar policies created for: fault_tickets, distributions,
-- downtime_records, maintenance_schedules, trainings, handovers)
```

## **Logical V016 — Create Audit Log**

```sql
CREATE TYPE actor_type AS ENUM ('USER','SYSTEM');

CREATE TABLE audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id),
  actor_type actor_type NOT NULL DEFAULT 'USER',
  action VARCHAR(50) NOT NULL,
  table_name VARCHAR(100) NOT NULL,
  record_id UUID NOT NULL,
  before_data JSONB,
  after_data JSONB,
  ip_address INET,
  user_agent TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_audit_table_record ON audit_log(table_name, record_id, created_at);
ALTER TABLE audit_log ENABLE ROW LEVEL SECURITY;
REVOKE UPDATE, DELETE ON audit_log FROM ihss_app;
```

## **Logical V016a — Engineer Facility Assignments**

```sql
CREATE TABLE engineer_facility_assignments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  facility_id UUID NOT NULL REFERENCES facilities(id),
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  assigned_by UUID REFERENCES users(id),
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, facility_id)
);
CREATE INDEX idx_efa_user_active ON engineer_facility_assignments(user_id, is_active);
CREATE INDEX idx_efa_facility_active ON engineer_facility_assignments(facility_id, is_active);
ALTER TABLE engineer_facility_assignments ENABLE ROW LEVEL SECURITY;
```

## **Logical V019 — Triggers**

```
-- V019__create_triggers.sql-- 1. Auto-update updated_at on any row mutationCREATE OR REPLACE FUNCTION set_updated_at()RETURNS TRIGGER AS $$BEGIN NEW.updated_at = now(); RETURN NEW;END;$$ LANGUAGE plpgsql;-- Apply to all mutable tablesDO $$ DECLARE t TEXT;BEGIN FOR t IN SELECT unnest(ARRAY[ 'facilities','users','equipment','distributions', 'functional_tests','trainings','handovers', 'fault_tickets','downtime_records','maintenance_schedules']) LOOP EXECUTE format('CREATE TRIGGER trg_updated_at BEFORE UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION set_updated_at()', t);END LOOP; END $$;-- 2. Audit log trigger — fires on INSERT/UPDATE/DELETE on tracked tables
CREATE OR REPLACE FUNCTION write_audit_log()
RETURNS TRIGGER AS $$
DECLARE
  v_user_id UUID;
  v_actor_type actor_type;
BEGIN
  v_user_id := NULLIF(current_setting('app.user_id', true), '')::UUID;
  v_actor_type := CASE WHEN v_user_id IS NULL THEN 'SYSTEM' ELSE 'USER' END;
  INSERT INTO audit_log(user_id, actor_type, action, table_name, record_id, before_data, after_data)
  VALUES (
    v_user_id,
    v_actor_type,
    (CASE TG_OP WHEN 'INSERT' THEN 'CREATE' ELSE TG_OP END),
    TG_TABLE_NAME,
    COALESCE(NEW.id, OLD.id),
    CASE WHEN TG_OP != 'INSERT' THEN to_jsonb(OLD) END,
    CASE WHEN TG_OP != 'DELETE' THEN to_jsonb(NEW) END
  );
  RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Apply audit trigger to critical tables
DO $$ DECLARE t TEXT;
BEGIN
  FOR t IN SELECT unnest(ARRAY[
    'equipment','fault_tickets','distributions','handovers','maintenance_schedules'])
  LOOP
    EXECUTE format('CREATE TRIGGER trg_audit AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION write_audit_log()', t);
  END LOOP;
END $$;
```

## **Logical V004 — Users (baseline update)**

Target `users` schema (ADR 0004/0005): add `auth_user_id UUID UNIQUE NOT NULL` (link to Supabase Auth), remove/stop using `password_hash`, set `email NOT NULL UNIQUE`. Password lifecycle is handled by Supabase Auth.

## **Logical V021 — file_attachments**

```sql
CREATE TABLE file_attachments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  uploaded_by UUID REFERENCES users(id),
  bucket VARCHAR(100) NOT NULL,
  object_path TEXT NOT NULL,
  file_name VARCHAR(255) NOT NULL,
  mime_type VARCHAR(100) NOT NULL,
  size_bytes BIGINT NOT NULL,
  entity_type VARCHAR(50) NOT NULL,
  entity_id UUID NOT NULL,
  version INTEGER NOT NULL DEFAULT 1,
  is_current BOOLEAN NOT NULL DEFAULT true,
  checksum_sha256 VARCHAR(64),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_file_attachments_entity ON file_attachments(entity_type, entity_id);
ALTER TABLE file_attachments ENABLE ROW LEVEL SECURITY;
```

## **Logical V022 — equipment_status_history**

```sql
CREATE TYPE actor_type_history AS ENUM ('USER','SYSTEM'); -- align with audit actor_type if desired
CREATE TABLE equipment_status_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  equipment_id UUID NOT NULL REFERENCES equipment(id),
  changed_by UUID REFERENCES users(id),
  actor_type actor_type NOT NULL DEFAULT 'USER',
  from_status VARCHAR(50),
  to_status VARCHAR(50) NOT NULL,
  reason TEXT,
  reference_type VARCHAR(50),
  reference_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_esh_equipment_created ON equipment_status_history(equipment_id, created_at);
ALTER TABLE equipment_status_history ENABLE ROW LEVEL SECURITY;
```

# **6\. Seed Data Management**

Seed data is separated by environment and by data category. Reference data (regions, roles, equipment categories) is environment-agnostic and loaded in all environments. Operational data (facilities, users, equipment) is environment-specific.

## **6.1 Seed Hierarchy**

| **Seed File** | **Data Loaded** | **Environments** | **Notes** |
| ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------- | ------------------------------------------------------------------------------------------------------- |
| 001_seed_regions.sql | All 34 provinces + kab/kota based on BPS Wilayah 2024 data (~514 kab/kota records) | All | Run once; rarely changes. Re-running is idempotent (INSERT … ON CONFLICT DO NOTHING). |
| 002_seed_roles.sql | 5 system roles with base permission JSON: FACILITY_ADMIN, FIELD_ENGINEER, PLATFORM_ADMIN, DINAS_KESEHATAN, KEMENKES | All | Base permissions — can be updated via migration if permissions change. |
| 003_seed_equipment_categories.sql | Device categories with maintenance intervals: e.g., Diagnostik (180 days, Overhaul), Life Support (90 days, Kalibrasi), Ibu & Anak (180 days, Overhaul) | All | Add new categories via migration, not re-seed. |
| dev/004_seed_facilities_dev.sql | 10 test facilities across 3 regions (not real facility codes) | dev only | Cleared and re-seeded frequently during development. |
| dev/005_seed_users_dev.sql | Test users per role with predictable passwords | dev only | Passwords: 'Dev@12345'. NEVER deploy to staging or production. |
| staging/004_seed_facilities_uat.sql | 10 UAT facilities (PSKMS-UAT-001 to RSUD-UAT-002) as per UAT Plan Section 4 | staging only | Reset before each UAT cycle. |
| staging/005_seed_users_uat.sql | UAT test users per UAT Plan Section 4.3 (UAT-FA-001, UAT-ENG-001, etc.) | staging only | Passwords: UATtest@2026. Rotated after each UAT cycle. |
| production/init_system_users.sql | Platform Admin super-user account(s) only. No facility data — production facilities are onboarded via the batch process. | production only | Credentials generated securely and stored in Cloudflare secrets/environment variables. Shared with Kemenkes designated admin. |

## **6.2 Running Seeds**

```
## Seed Execution Commands

```bash
Reference data (safe for all environments)psql $DATABASE_URL -f db/seeds/001_seed_regions.sqlpsql $DATABASE_URL -f db/seeds/002_seed_roles.sqlpsql $DATABASE_URL -f db/seeds/003_seed_equipment_categories.sql# Environment-specific (never cross environments)# Development:NODE_ENV=development psql $DATABASE_URL -f db/seeds/dev/004_seed_facilities_dev.sqlNODE_ENV=development psql $DATABASE_URL -f db/seeds/dev/005_seed_users_dev.sql# Staging/UAT:NODE_ENV=staging psql $DATABASE_URL -f db/seeds/staging/004_seed_facilities_uat.sqlNODE_ENV=staging psql $DATABASE_URL -f db/seeds/staging/005_seed_users_uat.sql# Production (initial system users only):NODE_ENV=production psql $DATABASE_URL -f db/seeds/production/init_system_users.sql
```

```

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
| Role separation | ihss_app role has DML only (no DDL). Migrations run as ihss_admin. Production app never has ALTER/DROP. | \\du in psql — verify no superuser for ihss_app |
| RLS enforcement | ALTER TABLE … ENABLE ROW LEVEL SECURITY applied to all tenant-scoped tables. | SELECT tablename FROM pg_tables WHERE rowsecurity = true; |
| No direct production access | Production database only accessible from Cloudflare/Supabase secure network access (Cloudflare Workers service). No public IP. SSH tunnel required for DBA access. | Supabase Dashboard / Cloudflare Dashboard → Connections → Public IP = Disabled |
| Audit log immutability | ihss_app has INSERT only on audit_log. No UPDATE or DELETE granted. | REVOKE UPDATE, DELETE ON audit_log FROM ihss_app; — verify in \\dp audit_log |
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
