# Remote Backup and Recovery Report

> **Status (Phase 3.3-B, 2026-12-09): Designed only. No backup was taken, no Auth or Storage export was performed, no clone was created, and no restore was executed. No production artifact was transferred.**
>
> **Execution procedure:** [REMOTE_BACKUP_RESTORE_PLAN.md](REMOTE_BACKUP_RESTORE_PLAN.md).

## 1. Verified remote inventory snapshot

The read-only audit recorded this baseline. Recheck it at the time of any separately approved backup.

| Asset | Recorded value |
|---|---|
| Project | uitozuuuvypkqdnslsij (ihss, ap-northeast-1, PostgreSQL 17.11.0.003) |
| Database size | 28 MB |
| Public schema | 28 tables, 2 views, 13,241 rows |
| audit.logs | 1 partitioned parent + 24 children, 1,427 rows |
| public.audit_logs | 3,696 rows |
| Migration history | 52 rows, latest 20260505144513 |
| Non-pg_* roles | 16 |
| Public enums | 12 |
| Public + audit functions | 15 |
| Auth users | 22 |
| Storage | 1 private bucket ihss, 5 MiB limit, 0 objects |
| Edge Functions | 0 |

The two audit stores are separate sources. Their row-count difference has not been reconciled.

## 2. Recovery asset classification

| Asset | Designed method | Important limitation |
|---|---|---|
| Application schema/data (public, audit) | Supabase CLI db dump using the explicitly selected target and schema/data flags | CLI excludes managed schemas and extension-created schemas by default; pinned CLI flags must be checked before execution |
| Roles and grants | Role-only dump and catalog ACL/default-privilege inventory | Reference-only; do not replay managed roles or full role dump into hosted Supabase |
| Auth users and identities | Restricted minimal inventory; supported Supabase clone path where available | CSV export is not a restorable Auth backup; raw managed Auth SQL must not be replayed |
| Auth configuration | Dashboard/API settings checklist without secret values | Must be reconfigured separately |
| Storage bucket metadata | Supported Storage/API/dashboard inventory | Metadata is not object bytes |
| Storage object bytes | Storage API/S3-compatible/CLI copy with per-object manifest and hashes | Database backup does not include object contents; current inventory snapshot had zero objects |
| Project configuration | Names/status and configuration checklist | Auth settings, API keys, Edge Functions, secrets, Realtime, integrations, network settings, and other items need separate handling |

## 3. Created versus restored versus verified

| State | Meaning | Evidence | Current state |
|---|---|---|---|
| Designed | Recovery procedure is documented | This report and the plan | **Complete** |
| Created | Backup/export artifacts exist and are checksummed | Timestamped backup manifest and checksums | **Not done** |
| Restored | Recovery ran on a disposable target | Restore log and target identity | **Not done** |
| Verified | Integrity, security, Auth, Storage, configuration, and app checks all passed | Signed recovery log | **Not done** |

A database dump, CSV export, or clone task that has not been restored and tested is not a verified rollback path.

## 4. Supabase recovery limitations

- Supabase database dumps exclude managed schemas including Auth and Storage by default. Do not restore raw managed-schema SQL into a hosted target.
- Auth users can be queried and exported as CSV, but a CSV file is an inventory/export artifact, not proof that password hashes, identities, MFA, sessions, and authentication behavior can be restored.
- Supabase's current Beta project-clone workflow can transfer database schema/data/roles and Auth user data including hashed passwords and authentication records. It is a database-only copy and still requires manual reconfiguration of Auth settings/API keys, Storage settings/objects, Edge Functions, Realtime, database settings, integrations, and other project settings. Verify current eligibility and feature behavior before use.
- Storage API object bytes are separate from database metadata and need their own copy and integrity manifest.
- Supabase CLI storage cp is experimental. Verify flags in the exact pinned CLI before use.

## 5. Current blocker

The backup procedure is designed, but production backup/export and clone creation have not been authorized. No backup artifacts exist. No restore path has been rehearsed. Production security remediation remains blocked until the recovery assets have been created, restored, and verified under a separately approved change process.

See [REMOTE_BACKUP_RESTORE_PLAN.md](REMOTE_BACKUP_RESTORE_PLAN.md) section 12 for required approvals.
