# Remote Supabase Inventory Report

> **Freshness (2026-12-09):** Re-verified read-only in Phase 3.3-B. Full object-level inventory: 28 public tables, 2 views, 12 enums, 15 functions, 35 triggers, 50 FKs (42 unindexed), 24 `audit.logs` children, 22 Auth users, 1 private bucket with 0 objects. See [object reconciliation](REMOTE_OBJECT_RECONCILIATION.md). No remote project modified.

> **Status:** Read-only verification complete. No DDL/DML/Auth/Storage/config write executed.
> **Target (confirmed):** Existing remote Supabase project. Project retained; app data disposable; region approved; no deletion/replacement.

## Observed (owner-provided snapshot)

| Item | Value |
|---|---|
| Project ref | `uitozuuuvypkqdnslsij` |
| Project name | `ihss` |
| Status | `ACTIVE_HEALTHY` |
| Region | `ap-northeast-1` |
| PostgreSQL version | `17.11.0.003` |
| Applied remote migrations | 52 (latest `20260505144513`) |
| Public application tables | 28 (+2 views), 13 241 rows total |
| Auth users | 22 |
| Storage buckets | 1 (`ihss`, private, 5 MiB) |
| Storage objects | 0 |
| Canonical repo migrations | 23 |
| Canonical repo application tables | 21 |

Legacy/prototype objects reported: `distribution_logs`, `products`, `product_categories`, `product_manufacturers`, `product_models`, `facilities`, `users`, `maintenance_logs`, `audit_logs`, `system_settings`, `handover_records`, `issue_reports`. Also `audit` schema with partitioned `logs` table + monthly partitions.

## Verified this pass

Schemas, tables, views, columns, enums, functions (including bodies for the 15 public/audit functions), triggers, policies, ACLs, role privileges, sequences, foreign keys, indexes, extensions, publications, `audit.logs` partitions and row counts, `public.audit_logs` row count, Auth user count/confirmation state, Storage bucket definition and object count, migration history.

## Not verifiable via SQL

PostgREST exposed-schema list, Auth provider/password configuration (including leaked-password protection), SMTP configuration, Edge Function inventory (reported 0), secret names/values, DNS.

## Required before destructive action

Verified encrypted backup with a successful restore rehearsal, clone probe matrix, value-level data mapping sign-off, and explicit execution approval. See [Phase 3.3-B design](PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md) §10–11.
