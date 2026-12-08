# Remote Supabase Inventory Report

> **Freshness (2026-12-08):** Remote inventory below is historical snapshot evidence (project ref `uitozuuuvypkqdnslsij`, PG 17.11 observed earlier). No new remote inspection performed in this session. Reinspect and capture fresh evidence before any destructive/reset action.

> **Status:** Read-only snapshot provided by project owner/tooling context; not re-inspected by authenticated CLI in this session. No remote project modified.
> **Target (confirmed):** Existing remote Supabase project. Project retained; app data disposable; region approved; no deletion/replacement.

## Observed (owner-provided snapshot)

| Item | Value |
|---|---|
| Project ref | `uitozuuuvypkqdnslsij` |
| Project name | `ihss` |
| Status | `ACTIVE_HEALTHY` |
| Region | `ap-northeast-1` |
| PostgreSQL version | `17.11.0.003` |
| Applied remote migrations | 51 |
| Public application tables | 28 |
| Auth users | 22 |
| Storage buckets | 1 |
| Storage objects | 0 |
| Canonical repo migrations | 14 |
| Canonical repo application tables | 21 |

Legacy/prototype objects reported: `distribution_logs`, `products`, `product_categories`, `product_manufacturers`, `product_models`, `facilities`, `users`, `maintenance_logs`, `audit_logs`, `system_settings`, `handover_records`, `issue_reports`. Also `audit` schema with partitioned `logs` table + monthly partitions.

## Not re-verified this pass

Project identity/region live recheck, full schema object dump, functions/triggers/enums/sequences/FKs/grants, RLS policies, Auth provider config, storage policies, realtime publications, edge functions, secrets/config names.

## Required before destructive action

Reinspect live, export full object inventory, classify each object (Supabase-managed / IHSS app / legacy prototype / unknown), and attach to reset manifest.
