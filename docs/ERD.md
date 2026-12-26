# INDONESIA HEALTH SYSTEMS STRENGTHENING

> **Canonical source for:** database schema, entity relationships, indexes, RLS, audit log table, and SQL patterns.


# (IHSS)

Entity Relationship Diagram (ERD)

_Database Schema, Relationships & Indexing Strategy_

Prepared by:

IHSS Contributors

ihss.example.org

Version 1.0 | April 2026

_Prepared for Kementerian Kesehatan Republik Indonesia_

## Table of Contents

- [INDONESIA HEALTH SYSTEMS STRENGTHENING](#indonesia-health-systems-strengthening)
- [(IHSS)](#ihss)
- [Overview](#overview)
- [Entity Relationship Diagram](#entity-relationship-diagram)
- [Entity Definitions](#entity-definitions)
  - [1. regions](#1-regions)
  - [2. facilities](#2-facilities)
  - [3. roles](#3-roles)
  - [4. users](#4-users)
  - [4a. engineer_facility_assignments](#4a-engineer_facility_assignments)
  - [5. equipment_categories](#5-equipment_categories)
  - [6. equipment ⭐ Core Entity](#6-equipment-core-entity)
  - [7. distributions](#7-distributions)
  - [8. distribution_items](#8-distribution_items)
  - [9. functional_tests (Uji Fungsi)](#9-functional_tests-uji-fungsi)
  - [10. trainings (Pelatihan)](#10-trainings-pelatihan)
  - [11. handovers (Serah Terima)](#11-handovers-serah-terima)
  - [12. fault_tickets (Laporan Kendala)](#12-fault_tickets-laporan-kendala)
  - [13. ticket_messages (Histori Tanggapan)](#13-ticket_messages-histori-tanggapan)
  - [14. downtime_records (Monitoring Downtime)](#14-downtime_records-monitoring-downtime)
  - [15. maintenance_schedules (Preventive Maintenance)](#15-maintenance_schedules-preventive-maintenance)
  - [16. notifications](#16-notifications)
  - [17. audit_log](#17-audit_log)
  - [18. file_attachments](#18-file_attachments)
  - [19. equipment_status_history](#19-equipment_status_history)
- [Entity Relationship Summary](#entity-relationship-summary)
- [Indexing Strategy](#indexing-strategy)
- [Row-Level Security (RLS) Policy Design](#row-level-security-rls-policy-design)
- [Event-Driven Architecture](#event-driven-architecture)
- [Key SQL Patterns](#key-sql-patterns)
  - [Equipment Status Dashboard (Facility Level)](#equipment-status-dashboard-facility-level)
  - [Uptime Calculation (Per Facility, Last 30 Days)](#uptime-calculation-per-facility-last-30-days)
  - [SLA Breach Detection (Background Job)](#sla-breach-detection-background-job)

# Overview

Database: Supabase (PostgreSQL). Schema normalized to Third Normal Form (3NF). All tables include standard audit fields (created_at, updated_at). Row-Level Security (RLS) policies are enforced at the database level to implement multi-tenancy — each facility's data is isolated and accessible only to authorized roles.

Naming convention: snake_case for all tables and columns. UUIDs as primary keys (gen_random_uuid()). Foreign keys use the pattern &lt;referenced_table_singular&gt;\_id. Enum types are defined as Supabase (PostgreSQL) ENUM types.

| Entity | Table Name | Purpose |
| -------------------- | --------------------- | ------------------------------------------------------- |
| Region | regions | `Geographic hierarchy: province → kab/kota → kecamatan` |
| Facility | facilities | Health facility master registry (Puskesmas, RSUD, etc.) |
| Role | roles | System roles with JSON permission maps |
| User | users | All platform users across roles and facilities |
| Equipment Category | equipment_categories | Device type groupings with PM intervals |
| Equipment | equipment | Master medical device asset registry (core entity) |
| Distribution | distributions | Shipment batches from central warehouse to facilities |
| Distribution Item | distribution_items | Individual devices within a distribution batch |
| Functional Test | functional_tests | Uji Fungsi records per device |
| Training | trainings | Pelatihan records per device per facility |
| Handover | handovers | Serah Terima formal transfer records |
| Fault Ticket | fault_tickets | Laporan Kendala ticketing records |
| Ticket Message | ticket_messages | Histori Tanggapan — threaded messages per ticket |
| Downtime Record | downtime_records | Monitoring Downtime — device downtime events |
| Maintenance Schedule | maintenance_schedules | Preventive Maintenance schedule and log records |
| Notification | notifications | In-app notification records per user |
| Audit Log | audit_log | Immutable change log for all critical mutations |
| File Attachment | file_attachments | Metadata/versioning for uploaded documents and evidence |
| Equipment Status History | equipment_status_history | Explicit status transition history for equipment lifecycle |

## Entity Relationship Diagram

```mermaid
erDiagram
    REGIONS ||--o{ FACILITIES : contains
    FACILITIES ||--o{ USERS : employs
    ROLES ||--o{ USERS : assigns
    FACILITIES ||--o{ EQUIPMENT : holds
    EQUIPMENT_CATEGORIES ||--o{ EQUIPMENT : classifies
    FACILITIES ||--o{ DISTRIBUTIONS : receives
    DISTRIBUTIONS ||--o{ DISTRIBUTION_ITEMS : includes
    EQUIPMENT ||--o| DISTRIBUTION_ITEMS : shipped_as
    EQUIPMENT ||--o| FUNCTIONAL_TESTS : tested_by
    EQUIPMENT ||--o{ TRAININGS : trained_for
    EQUIPMENT ||--o| HANDOVERS : handed_over_by
    EQUIPMENT ||--o{ FAULT_TICKETS : reported_in
    FAULT_TICKETS ||--o{ TICKET_MESSAGES : has
    FAULT_TICKETS ||--o{ DOWNTIME_RECORDS : triggers
    EQUIPMENT ||--o{ DOWNTIME_RECORDS : experiences
    EQUIPMENT ||--o{ MAINTENANCE_SCHEDULES : scheduled_for
    USERS ||--o{ NOTIFICATIONS : receives
    USERS ||--o{ ENGINEER_FACILITY_ASSIGNMENTS : assigned_to
    FACILITIES ||--o{ ENGINEER_FACILITY_ASSIGNMENTS : includes
    USERS ||--o{ AUDIT_LOG : performs
    USERS ||--o{ FILE_ATTACHMENTS : uploads
    EQUIPMENT ||--o{ EQUIPMENT_STATUS_HISTORY : has
    USERS ||--o{ EQUIPMENT_STATUS_HISTORY : changes

    REGIONS {
        uuid id PK
        string province_name
        string city_name
    }
    FACILITIES {
        uuid id PK
        uuid region_id FK
        string facility_code
        string name
        enum facility_type
    }
    ROLES {
        uuid id PK
        string name
        jsonb permissions
    }
    USERS {
        uuid id PK
        uuid facility_id FK
        uuid region_id FK
        uuid role_id FK
        string username
        string email
    }
    EQUIPMENT_CATEGORIES {
        uuid id PK
        string name
        int maintenance_interval_days
    }
    EQUIPMENT {
        uuid id PK
        uuid category_id FK
        uuid facility_id FK
        string serial_number
        enum status
    }
    DISTRIBUTIONS {
        uuid id PK
        uuid facility_id FK
        string resi_number
        enum status
    }
    DISTRIBUTION_ITEMS {
        uuid id PK
        uuid distribution_id FK
        uuid equipment_id FK
    }
    FUNCTIONAL_TESTS {
        uuid id PK
        uuid equipment_id FK
        enum result
    }
    TRAININGS {
        uuid id PK
        uuid equipment_id FK
        enum result
    }
    HANDOVERS {
        uuid id PK
        uuid equipment_id FK
        enum status
    }
    FAULT_TICKETS {
        uuid id PK
        uuid equipment_id FK
        uuid facility_id FK
        enum status
        timestamptz sla_deadline
    }
    TICKET_MESSAGES {
        uuid id PK
        uuid ticket_id FK
        uuid user_id FK
    }
    DOWNTIME_RECORDS {
        uuid id PK
        uuid equipment_id FK
        uuid ticket_id FK
        enum status
    }
    MAINTENANCE_SCHEDULES {
        uuid id PK
        uuid equipment_id FK
        date due_date
        enum status
    }
    NOTIFICATIONS {
        uuid id PK
        uuid user_id FK
        bool is_read
    }
    ENGINEER_FACILITY_ASSIGNMENTS {
        uuid id PK
        uuid user_id FK
        uuid facility_id FK
        bool is_active
    }
    AUDIT_LOG {
        uuid id PK
        uuid user_id FK
        string action
        string table_name
        jsonb before_data
    }
    FILE_ATTACHMENTS {
        uuid id PK
        uuid uploaded_by FK
        string bucket
        string object_path
        string entity_type
        uuid entity_id
        int version
    }
    EQUIPMENT_STATUS_HISTORY {
        uuid id PK
        uuid equipment_id FK
        uuid changed_by FK
        string from_status
        string to_status
        jsonb after_data
    }
```

# Entity Definitions

## 1. regions

Geographic reference table aligned with BPS (Badan Pusat Statistik) Wilayah codes. Used to assign facilities to provinces, kabupaten/kota, and kecamatan.

| Column | Data Type | Constraints | Description |
| ------------- | ------------ | -------------------------------------- | --------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Unique region identifier |
| province_name | VARCHAR(100) | NOT NULL | Province name, e.g., JAWA BARAT, PAPUA |
| province_code | VARCHAR(10) | NOT NULL | BPS 2-digit province code (e.g., 32 for Jawa Barat) |
| city_name | VARCHAR(100) | NOT NULL | Kabupaten/Kota name, e.g., KAB. BANDUNG |
| city_code | VARCHAR(10) | | BPS 4-digit kab/kota code |
| district_name | VARCHAR(100) | | Kecamatan name (optional subdivision) |
| district_code | VARCHAR(10) | | BPS 6-digit kecamatan code |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit: record creation timestamp |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit: last modification timestamp |

## 2. facilities

Master registry of all health facilities participating in IHSS programs. Each facility is the fundamental data ownership unit for multi-tenancy.

| Column | Data Type | Constraints | Description |
| ------------- | ------------ | -------------------------------------- | ------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Unique facility identifier |
| facility_code | VARCHAR(50) | UNIQUE, NOT NULL, INDEX | Human-readable code, e.g., PSKMS-BDG-001 |
| name | VARCHAR(200) | NOT NULL | Facility name, e.g., Puskesmas 1 |
| facility_type | ENUM | NOT NULL | Values: PUSKESMAS, RSUD, RSIA, RS_RUJUKAN, KLINIK |
| region_id | UUID | `FK → regions.id, NOT NULL, INDEX` | Geographic region assignment |
| address | TEXT | | Full street address |
| phone | VARCHAR(20) | | Facility contact phone (Indonesian format) |
| email | VARCHAR(200) | | Facility contact email |
| aspak_code | VARCHAR(50) | | ASPAK registration code from Kemenkes portal |
| is_active | BOOLEAN | NOT NULL, DEFAULT true | Soft-delete / deactivation flag |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 3. roles

Defines the five system roles. The permissions field is a JSONB documentation mirror; it is not the authorization source. Authorization is enforced by RLS plus API service checks (PRD H).

| Column | Data Type | Constraints | Description |
| ------------ | ------------ | -------------------------------------- | -------------------------------------------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Unique role identifier |
| role_name | VARCHAR(50) | UNIQUE, NOT NULL | Machine name: FACILITY_ADMIN, FIELD_ENGINEER, PLATFORM_ADMIN, DINAS_KESEHATAN, KEMENKES |
| display_name | VARCHAR(100) | NOT NULL | Human-readable label for UI display |
| permissions | JSONB | NOT NULL, DEFAULT '{}' | Documentation mirror only; authorization is RLS + service checks |
| is_system | BOOLEAN | NOT NULL, DEFAULT true | Seeded system role; not user-editable |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 4. users

All platform users. facility_id is NULL for central roles (Platform Admin, Kemenkes) who have cross-facility visibility governed by role-level RLS policies. Identity/password is managed by Supabase Auth (ADR 0004/0005); `auth_user_id` links to `auth.users`.

| Column | Data Type | Constraints | Description |
| -------------- | ------------ | -------------------------------------- | ----------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Unique user identifier |
| auth_user_id | UUID | UNIQUE, NOT NULL, INDEX | Supabase Auth user id (`auth.users.id`) |
| facility_id | UUID | `FK → facilities.id, NULLABLE, INDEX` | NULL for Platform Admin, Dinas Kesehatan, Kemenkes, or field engineers with multi-facility assignments |
| region_id | UUID | `FK → regions.id, NULLABLE, INDEX` | Jurisdiction region for DINAS_KESEHATAN; NULL for national/facility-scoped roles |
| role_id | UUID | `FK → roles.id, NOT NULL` | Assigned system role |
| username | VARCHAR(100) | UNIQUE, NOT NULL, INDEX | Login identifier (facility code or custom username); resolved server-side for Supabase Auth sign-in |
| full_name | VARCHAR(200) | NOT NULL | Display name |
| email | VARCHAR(200) | UNIQUE, NOT NULL | Provisioned identity email used by Supabase Auth |
| phone | VARCHAR(20) | | Contact phone (+62 format) |
| is_first_login | BOOLEAN | NOT NULL, DEFAULT true | Forces password change on first login |
| is_active | BOOLEAN | NOT NULL, DEFAULT true | Account active flag; set false to deactivate without delete |
| last_login_at | TIMESTAMPTZ | | Last successful authentication timestamp |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 4a. engineer_facility_assignments

Maps Field Engineers to facilities they are authorized to access. Required for FE-scoped RLS.

| Column | Data Type | Constraints | Description |
|---|---|---|---|
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Assignment identifier |
| user_id | UUID | `FK → users.id, NOT NULL, INDEX` | Field Engineer user |
| facility_id | UUID | `FK → facilities.id, NOT NULL, INDEX` | Assigned facility |
| assigned_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Assignment time |
| assigned_by | UUID | `FK → users.id` | Platform Admin who assigned |
| is_active | BOOLEAN | NOT NULL, DEFAULT true | Active assignment flag |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

**Unique constraint:** `(user_id, facility_id)` where active (or unique + is_active handling per implementation).

## 4b. user_jurisdictions

Explicit Dinas Kesehatan jurisdiction. A `PROVINCE` row covers every kab/kota in that province; a `CITY` row covers exactly one `regions` row.

| Column | Data Type | Constraints | Description |
|---|---|---|---|
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Jurisdiction row |
| user_id | UUID | `FK → users.id, NOT NULL, CASCADE` | Dinas user |
| level | ENUM `jurisdiction_level` | NOT NULL | `PROVINCE` or `CITY` |
| province_code | VARCHAR(10) | NOT NULL | BPS 2-digit province code |
| region_id | UUID | `FK → regions.id, NULLABLE, CASCADE` | Required for `CITY`, null for `PROVINCE` |
| is_active | BOOLEAN | NOT NULL, DEFAULT true | Active scope |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

Shape constraint: `PROVINCE` → `region_id IS NULL`; `CITY` → `region_id IS NOT NULL`. Unique partial indexes on `(user_id, province_code)` for provinces and `(user_id, region_id)` for cities.

## 5. equipment_categories

Device type groupings. The maintenance_interval_days drives automatic PM schedule creation upon device activation.

| Column | Data Type | Constraints | Description |
| ------------------------- | ------------ | -------------------------------------- | -------------------------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Category identifier |
| category_name | VARCHAR(100) | NOT NULL | e.g., Diagnostik, Life Support, Ibu dan Anak, Sterilisasi |
| description | TEXT | | Category description |
| maintenance_interval_days | INTEGER | NOT NULL, DEFAULT 180 | Days between PM cycles (e.g., 180 = semi-annual Overhaul) |
| default_maintenance_type | VARCHAR(100) | NOT NULL, DEFAULT 'Overhaul' | Default PM type for this category (e.g., Kalibrasi, Overhaul, Pembersihan) |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 6. equipment ⭐ Core Entity

The central master asset registry. Every physical medical device has exactly one record here. Status transitions drive the full lifecycle workflow.

| Column | Data Type | Constraints | Description |
| ------------------- | ------------ | ---------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Unique asset identifier |
| product_code | VARCHAR(50) | NOT NULL, INDEX | Product SKU, e.g., IHSS-MP-001234 |
| serial_number | VARCHAR(100) | UNIQUE, NOT NULL, INDEX | Manufacturer serial number — primary physical identifier |
| product_name | VARCHAR(200) | NOT NULL | Full product name, e.g., Neonatal Straight Blade Laryngoscopes |
| category_id | UUID | `FK → equipment_categories.id, NOT NULL` | Device category for PM intervals |
| facility_id | UUID | `FK → facilities.id, NULLABLE, INDEX` | Current assigned facility (NULL if in transit or unassigned) |
| status | ENUM | NOT NULL, DEFAULT 'PENDING_DELIVERY' | PENDING_DELIVERY \| ON_DELIVERY \| DELIVERED \| INSTALLATION \| FUNCTIONAL_TEST \| TRAINING \| HANDOVER \| ACTIVE \| UNDER_MAINTENANCE \| DOWNTIME \| DECOMMISSIONED |
| manufacturer | VARCHAR(100) | | Device manufacturer name |
| manufacture_date | DATE | | Manufacturing date |
| warranty_expiry | DATE | | Warranty expiration date |
| aspak_registered | BOOLEAN | NOT NULL, DEFAULT false | True once Berita Acara ASPAK is uploaded and verified |
| qr_code_object_path | TEXT | | Stable Storage object path to the generated QR PNG (signed URL on access) |
| last_maintenance_at | TIMESTAMPTZ | | Timestamp of most recently completed PM checklist |
| maintenance_counter | INTEGER | NOT NULL, DEFAULT 0, CHECK >= 0 | Lifetime completed PM cycles |
| notes | TEXT | | General notes on the device |
| status_reason | TEXT | | Write-only transition reason; cleared by the transition trigger |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 7. distributions

Represents a shipment batch dispatched by the platform team to a health facility. One distribution can contain multiple equipment items (via distribution_items). Resi number is the carrier tracking ID.

| Column | Data Type | Constraints | Description |
| -------------------- | ------------ | -------------------------------------- | ------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Distribution batch identifier |
| batch_code | VARCHAR(50) | UNIQUE, NOT NULL | Internal batch code, e.g., PSKMS-BDG-001 |
| resi_number | VARCHAR(100) | NOT NULL | Carrier receipt/tracking number, e.g., TI19122025 |
| carrier | VARCHAR(100) | | Logistics carrier name |
| facility_id | UUID | `FK → facilities.id, NOT NULL, INDEX` | Destination facility |
| dispatch_date | DATE | NOT NULL | Date shipment dispatched from central warehouse |
| estimated_delivery_date | DATE | | Planned delivery date |
| actual_delivery_date | DATE | | Date equipment physically received at facility |
| status | ENUM | NOT NULL, DEFAULT 'ON_DELIVERY' | ON_DELIVERY \| SELESAI |
| receiver_name | VARCHAR(200) | | Name of recipient who signed for delivery |
| receiver_jabatan | VARCHAR(100) | | Job title/position of receiver |
| receiver_phone | VARCHAR(20) | | Receiver contact phone |
| receiver_email | VARCHAR(200) | | Receiver contact email |
| receiver_notes | TEXT | | Notes entered at time of receipt |
| receipt_object_path | TEXT | | Stable Storage object path of the signed receipt document (signed URL on access) |
| created_by | UUID | `FK → users.id, NOT NULL` | Platform Admin who created this distribution record |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 8. distribution_items

Junction table linking individual equipment units to their distribution batch. Each device can only belong to one shipment (UNIQUE on equipment_id).

| Column | Data Type | Constraints | Description |
| --------------- | ----------- | ---------------------------------------- | ----------------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Line item identifier |
| distribution_id | UUID | `FK → distributions.id, NOT NULL, INDEX` | Parent distribution batch |
| equipment_id | UUID | `FK → equipment.id, NOT NULL, UNIQUE` | Device in this shipment — UNIQUE enforces one shipment per device |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 9. functional_tests (Uji Fungsi)

Records the installation and functional testing workflow for each device post-delivery. One row per attempt. A failed attempt is kept and a retry creates a new row (one-to-many with equipment).

| Column | Data Type | Constraints | Description |
| ------------------------ | ----------- | -------------------------------------- | ------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Test record identifier |
| reference_code | VARCHAR(50) | UNIQUE, NOT NULL | e.g., IHSS-MP-001234 (matches product_code) |
| equipment_id | UUID | `FK → equipment.id, NOT NULL, INDEX` | Device under test; multiple attempts allowed |
| facility_id | UUID | `FK → facilities.id, NOT NULL` | Facility where testing is performed |
| technician_id | UUID | `FK → users.id` | Field Engineer performing installation/testing |
| target_installation_date | DATE | | Planned date for installation |
| target_test_date | DATE | | Planned date for functional test |
| actual_installation_date | DATE | | Actual installation date (logged by engineer) |
| installation_result | ENUM | | LULUS \| GAGAL \| PENDING |
| installation_doc_object_path | TEXT | | Stable Storage object path of BA Instalasi (signed URL on access) |
| actual_test_date | DATE | | Actual functional test date |
| test_result | ENUM | | LULUS \| GAGAL \| PENDING |
| test_doc_object_path | TEXT | | Stable Storage object path of BAUF (signed URL on access) |
| notes | TEXT | | Additional observations or instructions |
| verified_by | UUID | `FK → users.id` | Platform Admin who completed verification step |
| verified_at | TIMESTAMPTZ | | Verification completion timestamp |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 10. trainings (Pelatihan)

Operational training records per device per facility. Multiple training sessions can exist for the same device if retraining is required (one-to-many with equipment).

| Column | Data Type | Constraints | Description |
| ---------------- | ------------ | -------------------------------------- | -------------------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Training record identifier |
| reference_code | VARCHAR(50) | UNIQUE | Training reference, e.g., IHSS-MP-001234 |
| equipment_id | UUID | `FK → equipment.id, NOT NULL, INDEX` | Device for which training is conducted |
| facility_id | UUID | `FK → facilities.id, NOT NULL` | Facility where training is held |
| trainer_name | VARCHAR(200) | | Full name of the trainer (Field Engineer or external) |
| scheduled_date | DATE | | Planned training date |
| actual_date | DATE | | Actual date training was conducted |
| status | ENUM | NOT NULL, DEFAULT 'MENUNGGU_JADWAL' | MENUNGGU_JADWAL \| TERJADWAL \| LULUS \| GAGAL \| BELUM_DILAKSANAKAN |
| training_doc_object_path | TEXT | | Stable Storage object path of BA Pelatihan Operasional (signed URL on access) |
| notes | TEXT | | Training notes or special conditions |
| verified_by | UUID | `FK → users.id` | Platform Admin who verified training outcome |
| verified_at | TIMESTAMPTZ | | Verification timestamp |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 11. handovers (Serah Terima)

Formal custody transfer record from central warehouse to the health facility. One-to-one with equipment. Device cannot enter ACTIVE status until handover is SELESAI.

| Column | Data Type | Constraints | Description |
| -------------- | ----------- | -------------------------------------- | ----------------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Handover record identifier |
| reference_code | VARCHAR(50) | UNIQUE, NOT NULL | e.g., IHSS-MP-001234 |
| equipment_id | UUID | `FK → equipment.id, NOT NULL, UNIQUE` | Device being handed over — one handover per device |
| facility_id | UUID | `FK → facilities.id, NOT NULL` | Receiving facility |
| status | ENUM | NOT NULL, DEFAULT 'PENDING' | PENDING \| SELESAI |
| sttb_object_path | TEXT | | Stable Storage object path for Surat Tanda Terima Barang (signed URL generated on access) |
| basto_object_path | TEXT | | Stable Storage object path for BASTO (signed URL generated on access) |
| ba_aspak_object_path | TEXT | | Stable Storage object path for Berita Acara ASPAK (signed URL generated on access) |
| completed_at | TIMESTAMPTZ | | Timestamp when status set to SELESAI |
| verified_by | UUID | `FK → users.id` | Platform Admin who completed the handover |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 12. fault_tickets (Laporan Kendala)

Core ticketing entity for fault reporting. Each ticket has a unique sequential ticket_number, a 24hr SLA deadline, and a full lifecycle from PENDING through to SELESAI.

| Column | Data Type | Constraints | Description |
| ------------------- | ------------ | -------------------------------------- | ------------------------------------------------------------ |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Ticket identifier |
| ticket_number | VARCHAR(20) | UNIQUE, NOT NULL, INDEX | Sequential display number, e.g., #20260113 |
| equipment_id | UUID | `FK → equipment.id, NOT NULL, INDEX` | Affected device |
| facility_id | UUID | `FK → facilities.id, NOT NULL, INDEX` | Facility that filed the report |
| reported_by | UUID | `FK → users.id, NOT NULL` | Facility Admin user who created the ticket |
| fault_type | ENUM | NOT NULL | HARDWARE \| SOFTWARE \| POWER_BATTERY \| OTHER |
| description | TEXT | NOT NULL | Detailed fault description entered by admin |
| admin_name | VARCHAR(200) | NOT NULL | Admin name entered in the ticket form |
| admin_phone | VARCHAR(20) | NOT NULL | Admin phone entered in the ticket form |
| evidence_object_path | TEXT | | Stable Storage object path of evidence (photo/video/PDF); signed URL on access |
| status | ENUM | NOT NULL, DEFAULT 'PENDING' | PENDING \| ON_PROGRESS \| SELESAI |
| follow_up_action | ENUM | | SERVICE \| RETURN \| DISKUSI (set by Platform Admin) |
| follow_up_note | TEXT | | Platform Admin's follow-up commentary |
| ba_penyelesaian_object_path | TEXT | | Stable Storage object path of BA Penyelesaian Keluhan — required before Selesai |
| assigned_to | UUID | `FK → users.id` | Platform Admin user handling this ticket |
| sla_deadline | TIMESTAMPTZ | NOT NULL | created_at + 24 hours; used for SLA breach detection |
| responded_at | TIMESTAMPTZ | | Timestamp when Platform Admin first responded to ticket |
| resolved_at | TIMESTAMPTZ | | Timestamp when ticket marked SELESAI |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit — also SLA countdown reference |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 13. ticket_messages (Histori Tanggapan)

Threaded messaging log within each fault ticket. Supports the bidirectional communication between Facility Admin and Platform Admin that replaces WhatsApp.

| Column | Data Type | Constraints | Description |
| -------------- | ----------- | ---------------------------------------- | -------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Message identifier |
| ticket_id | UUID | `FK → fault_tickets.id, NOT NULL, INDEX` | Parent ticket (foreign key with CASCADE DELETE) |
| sender_id | UUID | `FK → users.id, NOT NULL` | Message author (Facility Admin or Platform Admin) |
| message | TEXT | NOT NULL | Message body text |
| attachment_object_path | TEXT | | Stable Storage object path for optional file attachment (signed URL generated on access) |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Message timestamp — used for thread ordering (ASC) |

## 14. downtime_records (Monitoring Downtime)

Records each period of device downtime. The baseline creates a row when a Platform Admin assigns a follow-up action and the ticket moves to `ON_PROGRESS` (trigger `open_ticket_downtime`). The `AUTO_SLA` enum value exists for a future SLA job, which is not implemented.

| Column | Data Type | Constraints | Description |
| ---------------- | ------------- | -------------------------------------- | ------------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Downtime record identifier |
| record_code | VARCHAR(20) | UNIQUE, NOT NULL | Sequential code, e.g., 2026010001 |
| equipment_id | UUID | `FK → equipment.id, NOT NULL, INDEX` | Device in downtime state |
| facility_id | UUID | `FK → facilities.id, NOT NULL` | Facility with the downtime device |
| ticket_id | UUID | `FK → fault_tickets.id, NOT NULL` | Originating fault ticket |
| status | ENUM | NOT NULL, DEFAULT 'ON_PROGRESS' | ON_PROGRESS \| RESOLVED |
| problem_type | TEXT | NOT NULL | Copied from fault_tickets.fault_type at creation |
| follow_up_action | TEXT | | Copied from fault_tickets.follow_up_action |
| follow_up_note | TEXT | | Platform Admin's follow-up note |
| trigger_type | ENUM | NOT NULL | MANUAL (implemented) \| AUTO_SLA (reserved; no job yet) |
| resolve_date | DATE | | Calendar date downtime was resolved |
| resolved_hours | NUMERIC(10,2) | | `Total downtime duration in hours (resolved_at − created_at)` |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Downtime start timestamp |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 15. maintenance_schedules (Preventive Maintenance)

Each record represents one PM cycle for a device. On completion, the system auto-creates the next record with counter + 1. Counter is an integer tracking the lifetime number of PM events for the device. Only one record per equipment may be `BELUM_SELESAI`; the database enforces this with a partial unique index. Authenticated clients have read-only table access and complete a cycle only through `complete_maintenance_schedule`, which atomically records checklist/proof and invokes the successor trigger.

| Column | Data Type | Constraints | Description |
| ---------------- | ------------ | -------------------------------------- | ----------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | PM schedule identifier |
| equipment_id | UUID | `FK → equipment.id, NOT NULL, INDEX` | Device requiring maintenance |
| facility_id | UUID | `FK → facilities.id, NOT NULL` | Facility where device is located |
| maintenance_type | VARCHAR(100) | NOT NULL | e.g., Overhaul, Kalibrasi, Pembersihan, Inspeksi |
| counter | INTEGER | NOT NULL, DEFAULT 1 | PM cycle number (increments with each completion) |
| due_date | DATE | NOT NULL, INDEX | Deadline for this PM cycle |
| status | ENUM | NOT NULL, DEFAULT 'BELUM_SELESAI' | BELUM_SELESAI \| SELESAI |
| actual_date | DATE | | Date maintenance was actually performed |
| proof_doc_object_path | TEXT | | Internal stable Storage object path; never returned by API |
| checklist | JSONB | NOT NULL, DEFAULT '[]', CHECK array | Structured checklist items with key, label, result and optional notes; FLAGGED requires notes |
| completed_by | UUID | `FK → users.id` | User who logged the PM completion |
| notes | TEXT | | Maintenance notes (condition, issues found, parts replaced) |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |
| updated_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Audit |

## 16. notifications

Persistent store for caller-owned in-app notifications. The application fetches through authenticated APIs and refreshes the unread count on navigation/read actions; WebSocket/Realtime push is not implemented or claimed. Authenticated users may read their own rows and may only transition `is_read` from false to true. Direct insert/delete and mutation of notification content/recipient are denied.

| Column | Data Type | Constraints | Description |
| -------------- | ------------ | -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Notification identifier |
| user_id | UUID | `FK → users.id, NOT NULL, INDEX` | Target user for this notification |
| type | ENUM | NOT NULL | PM_DUE \| PM_COMPLETED \| TICKET_CREATED \| TICKET_RESPONDED \| TICKET_RESOLVED \| SLA_BREACH \| DELIVERY_ARRIVED \| HANDOVER_COMPLETE |
| title | VARCHAR(200) | NOT NULL | Short bilingual notification title |
| body | TEXT | NOT NULL | Notification message body |
| reference_id | UUID | | ID of the related entity (ticket, PM schedule, distribution, handover) |
| reference_type | VARCHAR(50) | | Entity type: TICKET \| PM \| DISTRIBUTION \| HANDOVER \| TRAINING \| UJI_FUNGSI |
| is_read | BOOLEAN | NOT NULL, DEFAULT false | One-way read state |
| dedupe_key | VARCHAR(200) | UNIQUE | Internal event/recipient key; never exposed by API |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Notification generation timestamp |

Database triggers synchronously fan out supported ticket, delivery receipt, handover and PM completion events. The key is `notify:{event_name}:{entity_id}:{user_id}`. Scheduled SLA/PM reminders remain deferred until OD-06 is resolved; email delivery remains deferred under OD-09.

## 17. audit_log

Immutable append-only log of all critical data mutations across the platform. Never updated or deleted. Provides a full accountability trail for government audits and compliance reviews.

| Column | Data Type | Constraints | Description |
| ----------- | ------------ | -------------------------------------- | -------------------------------------------------------------------------------- |
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Log entry identifier |
| user_id | UUID | `FK → users.id, NULLABLE, INDEX` | User who performed the action; NULL for system/cron actors |
| actor_type | ENUM | NOT NULL, DEFAULT `USER` | `USER` or `SYSTEM` |
| action | ENUM `audit_action` | NOT NULL | CREATE \| UPDATE \| DELETE \| STATUS_CHANGE \| LOGIN \| FILE_UPLOAD |
| table_name | VARCHAR(100) | NOT NULL | Target database table name |
| record_id | UUID | NULLABLE only under the constrained anonymous LOGIN_FAILURE exception | ID of the affected record; otherwise required |
| before_data | JSONB | | State of record before change (NULL for CREATE) |
| after_data | JSONB | | State of record after change (NULL for DELETE) |
| request_id | UUID | | Correlation id; **not populated by row triggers yet** (see AUDIT.md §2.1) |
| ip_address | INET | | Client IP address at time of action; service events only |
| user_agent | TEXT | | Browser/client user agent string |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Immutable action timestamp — partition key for archiving |

## 18. file_attachments

Generic metadata for files stored in private Supabase Storage buckets. Supports versioning and auditability without storing binaries in DB.

| Column | Data Type | Constraints | Description |
|---|---|---|---|
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | Attachment id |
| uploaded_by | UUID | `FK → users.id, NULLABLE` | Uploader; NULL for system-generated |
| bucket | VARCHAR(100) | NOT NULL | Storage bucket |
| object_path | TEXT | NOT NULL | Object path/key in bucket |
| file_name | VARCHAR(255) | NOT NULL | Original/display filename |
| mime_type | VARCHAR(100) | NOT NULL | Validated MIME type |
| size_bytes | BIGINT | NOT NULL | File size |
| entity_type | VARCHAR(50) | NOT NULL | EQUIPMENT/TICKET/PM/HANDOVER/DISTRIBUTION/TRAINING/UJI_FUNGSI |
| entity_id | UUID | NOT NULL, INDEX | Related record id |
| version | INTEGER | NOT NULL, DEFAULT 1 | Document version |
| is_current | BOOLEAN | NOT NULL, DEFAULT true | Current version flag |
| checksum_sha256 | VARCHAR(64) | | Optional integrity checksum |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Upload time |

## 19. equipment_status_history

Explicit lifecycle transition history for equipment. Complements `audit_log` with query-friendly status transitions.

| Column | Data Type | Constraints | Description |
|---|---|---|---|
| id | UUID | PRIMARY KEY, DEFAULT gen_random_uuid() | History id |
| equipment_id | UUID | `FK → equipment.id, NOT NULL, INDEX` | Equipment |
| changed_by | UUID | `FK → users.id, NULLABLE` | User; NULL for system |
| actor_type | ENUM | NOT NULL, DEFAULT 'USER' | USER/SYSTEM |
| from_status | VARCHAR(50) | | Previous status (NULL on initial) |
| to_status | VARCHAR(50) | NOT NULL | New status |
| reason | TEXT | | Required for decommission/maintenance/manual override |
| reference_type | VARCHAR(50) | | DISTRIBUTION/FUNCTIONAL_TEST/TRAINING/HANDOVER/PM/TICKET; NULL when no source record applies |
| reference_id | UUID | | Related record |
| created_at | TIMESTAMPTZ | NOT NULL, DEFAULT now() | Transition timestamp |

# Entity Relationship Summary

| Parent Table | Child Table | Cardinality | Foreign Key | Business Rule |
| -------------------- | --------------------- | ----------- | ---------------------------------------- | ---------------------------------------------------------------------------------- |
| regions | facilities | `1 → N` | facilities.region_id | Each facility belongs to exactly one region |
| facilities | users | `1 → N` | users.facility_id (nullable) | A facility has many users; central roles (Platform Admin, Kemenkes, Dinas Kesehatan) have NULL facility_id |
| roles | users | `1 → N` | users.role_id | Each user has exactly one role |
| equipment_categories | equipment | `1 → N` | equipment.category_id | A category groups many device types; drives PM interval |
| facilities | equipment | `1 → N` | equipment.facility_id (nullable) | A facility holds many devices; NULL while in transit |
| facilities | distributions | `1 → N` | distributions.facility_id | A facility receives many distribution batches over time |
| distributions | distribution_items | `1 → N` | distribution_items.distribution_id | A batch contains 1+ device items |
| equipment | distribution_items | `1 → 1` | distribution_items.equipment_id (UNIQUE) | Each device appears in exactly one distribution (enforced by UNIQUE) |
| equipment | functional_tests | `1 → N` | functional_tests.equipment_id | One row per attempt; failures are kept and retries create a new row |
| equipment | trainings | `1 → N` | trainings.equipment_id | A device may have multiple training sessions (e.g., retraining after staff change) |
| equipment | handovers | `1 → 1` | handovers.equipment_id (UNIQUE) | Each device has exactly one formal handover event |
| equipment | fault_tickets | `1 → N` | fault_tickets.equipment_id | A device can accumulate many fault tickets over its lifetime |
| fault_tickets | ticket_messages | `1 → N` | ticket_messages.ticket_id | A ticket has a threaded message history; CASCADE DELETE |
| fault_tickets | downtime_records | `1 → N` | downtime_records.ticket_id | One ticket can trigger one downtime record (in practice 1:1, but schema allows N) |
| equipment | downtime_records | `1 → N` | downtime_records.equipment_id | A device may have multiple downtime events across its lifetime |
| equipment | maintenance_schedules | `1 → N` | maintenance_schedules.equipment_id | Each device has a chain of recurring PM schedule records |
| users | notifications | `1 → N` | notifications.user_id | A user receives many notifications; RLS ensures user sees only own |
| users | engineer_facility_assignments | `1 → N` | engineer_facility_assignments.user_id | Field Engineer facility access assignments |
| facilities | engineer_facility_assignments | `1 → N` | engineer_facility_assignments.facility_id | Facilities assignable to Field Engineers |
| users | audit_log | `1 → N` | audit_log.user_id (nullable) | User/system actions logged; immutable; never deleted |

# Indexing Strategy

Indexes are designed to optimize the four most common query patterns: (1) facility-scoped data retrieval, (2) status filtering for dashboards, (3) SLA and due-date breach detection by background jobs, and (4) full-text search on product names and serial numbers.

| Index Name | Table | Columns | Type | Query Pattern Optimized |
| ----------------------------- | --------------------- | ----------------------------------------------------- | ---------------- | --------------------------------------------------------------------- |
| idx_equipment_serial | equipment | serial_number | UNIQUE B-TREE | QR scan lookup; uniqueness enforcement |
| idx_equipment_facility_status | equipment | (facility_id, status) | COMPOSITE B-TREE | Dashboard: list devices by facility and filter by status |
| idx_equipment_status | equipment | status | B-TREE | Aggregate status counts for national/regional dashboards |
| idx_dist_facility_status | distributions | (facility_id, status) | COMPOSITE B-TREE | List distributions for a facility filtered by status |
| idx_ticket_facility_status | fault_tickets | (facility_id, status) | COMPOSITE B-TREE | Facility admin view: own tickets by status |
| idx_ticket_sla | fault_tickets | (sla_deadline, status) | COMPOSITE B-TREE | SLA breach job: find PENDING tickets past deadline (runs every 15min) |
| idx_ticket_assigned | fault_tickets | (assigned_to, status) | COMPOSITE B-TREE | Platform Admin view: tickets assigned to them |
| idx_downtime_equipment | downtime_records | (equipment_id, status) | COMPOSITE B-TREE | Check if device is currently in downtime |
| idx_downtime_facility | downtime_records | (facility_id, status) | COMPOSITE B-TREE | Facility-level downtime dashboard |
| idx_pm_due_date | maintenance_schedules | (due_date, status) | COMPOSITE B-TREE | PM due-date directory and overdue filter |
| idx_pm_equipment_counter | maintenance_schedules | (equipment_id, counter DESC) | COMPOSITE B-TREE | Fetch latest PM record per device |
| idx_pm_facility | maintenance_schedules | (facility_id, status, due_date ASC) | COMPOSITE B-TREE | Facility PM list ordered by urgency |
| idx_pm_one_open_schedule_per_equipment | maintenance_schedules | (equipment_id) WHERE status=BELUM_SELESAI | UNIQUE PARTIAL | Enforce one open PM cycle per equipment |
| idx_notifications_user | notifications | (user_id, is_read, created_at DESC) | COMPOSITE B-TREE | Notification feed and unread badge count per user |
| idx_messages_ticket | ticket_messages | (ticket_id, created_at ASC) | COMPOSITE B-TREE | Thread retrieval in chronological order |
| idx_audit_table_record | audit_log | (table_name, record_id, created_at) | COMPOSITE B-TREE | Audit history lookup for any specific record |
| idx_facility_code | facilities | facility_code | UNIQUE B-TREE | Login by facility code; cross-reference with ASPAK |
| idx_user_username | users | username | UNIQUE B-TREE | Authentication lookup |
| idx_fts_equipment | equipment | to_tsvector(product_name \|\| ' ' \|\| serial_number) | GIN (Full-Text) | Search bar: find devices by name or serial across facility |

# Row-Level Security (RLS) Policy Design

RLS is enabled on every `public` table. Identity is derived only from the verified Supabase JWT through `auth.uid()` (ADR 0005). Policies call `SECURITY DEFINER` helper functions that resolve the app user, role, facility, and Dinas jurisdiction server-side. No policy reads `app.*` session variables, and no client can influence the identity used by a policy.

| Helper | Returns | Scope |
|---|---|---|
| `current_app_user_id()` | `users.id` for `auth.uid()` | Identity |
| `current_role_name()` | one of the five roles | Role gate |
| `is_national_scope()` | `PLATFORM_ADMIN` or `KEMENKES` | National read |
| `is_platform_admin()` | `PLATFORM_ADMIN` | Administrative write |
| `can_access_facility(facility_id)` | own facility, engineer assignment, Dinas jurisdiction, or national scope | Facility isolation |
| `has_region_access(region_id)` | Dinas province/kab-kota jurisdiction | Regional scope |
| `can_view_ticket(ticket_id)` | national, own facility (Facility Admin), or regional (Dinas) | Ticket read |
| `can_access_attachment(entity_type, entity_id)` | delegates to the owning entity scope | File metadata and Storage |

## Commissioning and evidence details\n\n- `functional_tests.checklist` stores a bounded JSON array of keyed checklist results. Each test attempt remains a separate historical row. Verification is immutable and only the latest LULUS attempt can be verified.\n- `trainings.participants` and `trainings.attendance` store bounded participant and attendance arrays. A successful training record must include a complete attendance result and registered evidence before verification. Retraining creates a new row.\n- `handovers` remains one-to-one with equipment. Completion requires three distinct registered `handover-docs` attachments (STTB, BASTO and BA ASPAK). The database completes the handover and activates equipment atomically.\n- All three tables retain SELECT through RLS, but authenticated direct INSERT/UPDATE/DELETE is revoked. Mutations use guarded RPCs.\n\n## Write matrix (summary)

| Table group | SELECT | INSERT/UPDATE | DELETE |
|---|---|---|---|
| Reference: `regions`, `facilities`, `roles`, `equipment_categories` | any active app user | Platform Admin | Platform Admin |
| `users`, `user_jurisdictions`, `engineer_facility_assignments` | own profile or Platform Admin | Platform Admin | Platform Admin |
| `equipment` | facility/assignment/jurisdiction scope | Platform Admin (lifecycle transitions gated by trigger) | Platform Admin |
| `distributions`, `distribution_items` | facility scope | Platform Admin create; Facility Admin confirms own receipt | Platform Admin |
| `functional_tests`, `trainings` | facility scope | Platform Admin or assigned Field Engineer (verified records locked) | none |
| `handovers` | facility scope | Platform Admin only | none |
| `fault_tickets` | `can_view_ticket` | Facility Admin creates own-facility ticket; Platform Admin progresses/closes | none |
| `ticket_messages` | ticket scope | ticket scope, sender must be the caller | none |
| `downtime_records` | facility scope | system triggers only; app role has no DML | none |
| `maintenance_schedules` | facility scope | No authenticated direct DML; completion through `complete_maintenance_schedule` RPC for Platform Admin, own-facility Facility Admin and assigned Field Engineer | none |
| `notifications` | own rows | caller may mark own rows read | none |
| `audit_log` | Super-admin full; ordinary PLATFORM_ADMIN/KEMENKES own auth events + approved shared-reference rows only; all other roles denied | append-only, no app-role DML | none |\n| `equipment_status_history` | Equipment facility/assignment scope | append-only, no app-role DML | none |
| `file_attachments` | uploader or owning entity scope | uploader or Platform Admin | Platform Admin |

Full policy SQL is in `supabase/migrations/20261207091000_rls_policies.sql`; regression coverage is in `supabase/tests/database_contracts.test.sql`.

> **Field Engineer scope:** restricted to active `engineer_facility_assignments`. Field Engineers do not receive the Laporan Kendala module.

## Enum/Glossary Notes

- `equipment_status.TRAINING` is the equipment lifecycle stage; `training_status` (`MENUNGGU_JADWAL/TERJADWAL/LULUS/GAGAL/BELUM_DILAKSANAKAN`) is the training record outcome. Same word, different enums.
- `distribution_status` (`ON_DELIVERY/SELESAI`) is the shipment state. It is not `equipment_status`.
- `handover_status` (`PENDING/SELESAI`) is the handover record state.
- Equipment lifecycle is not strictly linear: see [`USER_JOURNEY.md`](USER_JOURNEY.md) state diagram and PRD D.4 for allowed transitions.
- `functional_tests` is 1:N per equipment. Every attempt is kept as history; a failed attempt is never overwritten. Lifecycle gates read the latest verified `LULUS` attempt. `handovers` is 1:1 per equipment.
- `trainings` is 1:N per equipment to support retraining/history.
- Files are stored in Supabase Storage; DB stores stable object references and metadata in `file_attachments`. Signed URLs are generated on authorized access and never stored.

## Supabase Storage Policies

| Bucket | Access | Policy |
|---|---|---|
| `evidence` | Private | Authenticated upload by permitted ticket/facility scope; read by ticket facility scope + Platform Admin; signed URLs (1h) |
| `pm-proofs` | Private | Facility Admin/Field Engineer for assigned facility; Platform Admin; signed URLs |
| `handover-docs` | Private | Platform Admin upload; role-scoped read by facility/region/national per RBAC; signed URLs |
| `training-docs` | Private | Field Engineer/Platform Admin upload for facility scope; signed URLs |
| `service-reports` | Private | Platform Admin upload for ticket scope; signed URLs |
| `qr-codes` | Private | Platform Admin generate; authenticated role-scoped read; signed URLs |

Object paths follow `<entity_type>/<entity_id>/<filename>`. Storage policies call `can_access_attachment()` for the first two path segments, so bucket access inherits the same row scope as the metadata table. All storage access is mediated by server-side signed URLs; service-role keys never reach the client.

# Canonical Behavior References

- Equipment lifecycle transitions: [`PRD.md` D.4](PRD.md#d4-equipment-lifecycle-transition-matrix-canonical)
- Downtime trigger/resolution rules: [`PRD.md` D.5](PRD.md#d5-downtime-trigger-resolution-rules-canonical)

# Event-Driven Architecture

Implemented in-app notifications are inserted synchronously by database triggers in the same transaction as their domain event. The application refreshes the unread count through the authenticated API; WebSocket/Realtime push is not implemented. Scheduled SLA enforcement and PM reminders require OD-06 runtime ownership and are not claimed.

| Event Name | Triggered By | Consuming Worker | Database Mutations & Side Effects |
| ------------------ | ------------------------------------------------------------------------------------------------ | ----------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| ticket.created | POST /api/v1/fault-tickets — fault ticket inserted | `private.notify_ticket_created` database trigger | Inserts one deduplicated in-app notification for Platform Admin and Facility Admin of the ticket facility; email is deferred under OD-09 |
| ticket.responded | POST /api/v1/fault-tickets/{id}/follow-up — follow_up_action set | Downtime trigger and `private.notify_ticket_responded` | Creates shared downtime as applicable and sends one in-app notification to the facility admin and assigned active Field Engineer, if any |
| sla.breached (target) | Scheduled scan is proposed; no runtime until OD-06 is resolved | Deferred | **Not implemented.** `AUTO_SLA` remains unused; no breach flag or notification is claimed |
| ticket.resolved | POST /api/v1/fault-tickets/{id}/resolve — registered BA Penyelesaian required | Downtime trigger and `private.notify_ticket_resolved` | Resolves shared downtime only when no other active ticket remains; sends an in-app notification to Facility Admin and Platform Admin |
| pm.due_soon | Proposed scheduled scan: due_date = today+14 and status=BELUM_SELESAI | Deferred under OD-06 | **Not implemented.** No scheduler/runtime or reminder notification is claimed |
| pm.completed | POST `/api/v1/maintenance-schedules/{id}/completion` — guarded completion RPC | `complete_pm_cycle` and `private.notify_pm_completed` database triggers | Marks cycle SELESAI, persists checklist/proof reference, increments maintenance counter, stamps actual date, reactivates equipment from UNDER_MAINTENANCE, inserts the next cycle and emits a deduplicated in-app notification |
| delivery.arrived | POST `/api/v1/distributions/{id}/receipt` — destination receipt confirmed | Caller-scoped receipt RPC, lifecycle triggers and `private.notify_delivery_arrived` | Sets distributions.status → SELESAI; advances linked equipment to DELIVERED and destination facility; writes history/audit and a deduplicated in-app notification atomically |
| handover.completed | POST /api/v1/handovers/{id}/complete — guarded completion command | `apply_handover_completion` and `private.notify_handover_completed` database triggers | Activates equipment and sets ASPAK registration; sends deduplicated in-app notifications to Platform Admin, matching Dinas jurisdiction and destination Facility Admin. ASPAK export remains separately gated |

# Key SQL Patterns

## Equipment Status Dashboard (Facility Level)

\-- Count equipment by status for a specific facilitySELECT status, COUNT(\*) AS device_countFROM equipmentWHERE facility_id = \$1 AND status != 'DECOMMISSIONED'GROUP BY statusORDER BY status;

## Uptime Calculation (Per Facility, Last 30 Days)

\-- Calculate equipment uptime % for a facility over the last 30 daysSELECT e.id, e.serial_number, e.product_name, 30 AS total_days, COALESCE(SUM( EXTRACT(EPOCH FROM (COALESCE(d.resolve_date, CURRENT_DATE) - d.created_at::date)) / 86400 ), 0) AS downtime_days, ROUND( 100.0 - ( COALESCE(SUM(EXTRACT(EPOCH FROM (COALESCE(d.resolve_date, CURRENT_DATE) - d.created_at::date)) / 86400), 0) / 30 \* 100 ), 2 ) AS uptime_pctFROM equipment eLEFT JOIN downtime_records d ON d.equipment_id = e.id AND d.created_at >= NOW() - INTERVAL '30 days'WHERE e.facility_id = \$1 AND e.status = 'ACTIVE'GROUP BY e.id, e.serial_number, e.product_name;

## SLA Breach Detection (Background Job)

\-- Find tickets past SLA deadline with no response (runs every 15 min)SELECT ft.id AS ticket_id, ft.ticket_number, ft.equipment_id, ft.facility_id, ft.sla_deadline, ft.created_at, EXTRACT(EPOCH FROM (NOW() - ft.sla_deadline)) / 3600 AS hours_past_slaFROM fault_tickets ftWHERE ft.status = 'PENDING' AND ft.responded_at IS NULL AND ft.sla_deadline < NOW() AND NOT EXISTS ( SELECT 1 FROM downtime_records dr WHERE dr.ticket_id = ft.id AND dr.trigger_type = 'AUTO_SLA' )ORDER BY ft.sla_deadline ASC;

## Private Operational State (not exposed to the Data API)

| Table | Purpose | Access boundary | Lifecycle |
|---|---|---|---|
| `private.api_idempotency_records` | Durable mutation reservation, request fingerprint, replay response and reconciliation state | RLS enabled; no `anon`/`authenticated` table privileges; service-role-only RPCs | 24-hour completed/retryable retention; expired in-progress and reconciliation-required records are retained for investigation |

The table is intentionally omitted from the application entity graph because it is infrastructure state, not a user-managed business resource. Its canonical definition is migration `20261209020000_phase4a_idempotency_store.sql`; endpoint integration remains a Phase 4A follow-up.

End of Entity Relationship Diagram (ERD)

_IHSS Contributors | ihss.example.org | Version 1.0 — April 2026_
