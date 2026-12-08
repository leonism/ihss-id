# Remote Backup and Recovery Report

> **Status (Phase 3.3-B, 2026-12-09):** Designed and rehearsed on paper only. **No backup was taken and no restore was executed.** No production artifact was transferred.
> **Executable procedure:** [REMOTE_BACKUP_RESTORE_PLAN.md](REMOTE_BACKUP_RESTORE_PLAN.md).

## 1. Verified remote scope

| Asset | Value |
|---|---|
| Project | `uitozuuuvypkqdnslsij` (`ihss`, `ap-northeast-1`, PG `17.11.0.003`) |
| Database size | 28 MB |
| Public schema | 28 tables, 2 views, 13 241 rows (exact, 2026-12-09) |
| `audit` schema | 1 partitioned parent + 24 children, 1427 rows (all `logs_2026_05`) |
| `public.audit_logs` | 3696 rows (separate legacy audit store) |
| Migration history | 52 rows, latest `20260505144513` |
| Roles | 16 non-`pg_*` roles |
| Extensions | 7 |
| Publications | 1 (`supabase_realtime`: `facilities`, `dashboard_metrics`) |
| Auth users | 22, all confirmed |
| Storage | 1 private bucket `ihss`, 5 MiB limit, **0 objects** |
| Edge Functions | 0 |

## 2. Required backup set

| Asset | Required | Method | Verification |
|---|---|---|---|
| Globals (roles, memberships) | yes | `pg_dumpall --roles-only --no-role-passwords` | diff against `pg_roles` export |
| Schema, `public` + `audit` | yes | `pg_dump --schema-only` | readable, replayable on clone |
| Schema, `auth` + `storage` | yes | `pg_dump --schema-only` | readable |
| Data, `public` + `audit` | yes | `pg_dump --format=custom --compress=9` | per-table row counts |
| Auth data (`auth.users`, `auth.identities`) | yes | `pg_dump --data-only` | 22 / 22 |
| Storage metadata | yes | `pg_dump --data-only --schema=storage` | bucket definition equal |
| Storage object content | not required today (0 objects) | Storage API copy if objects appear | SHA-256 per object |
| Migration history | yes | `\copy` of `supabase_migrations.schema_migrations` | 52 rows, exact versions |
| ACLs, policies, functions, triggers, enums, sequences, extensions, publications | yes | catalog CSV exports | counts and `def_md5` |
| Auth configuration | yes | dashboard/Management API record, no secrets | providers, password policy, leaked-password flag |
| Project config | yes | exposed schemas, pooler mode, key names (not values) | reviewed |
| Edge function names | yes (0 today) | inventory | empty list recorded |
| Env/secret names | yes | checklist, no values | reviewed |

## 3. Created versus verified

| State | Meaning | Evidence | Satisfies execution gate |
|---|---|---|---|
| Designed | procedure written | this report + plan | no |
| Created | files exist, checksums recorded | `00-manifest.sha256` | no |
| Restored | restore ran on disposable target | `20-restore-log.txt` | no |
| **Verified** | every count, hash, Auth, Storage, and smoke check passed | signed restore log | **yes** |

A backup that exists but has never been restored is **not** a rollback path.

## 4. Recovery

- Restore target: disposable project or isolated schema. Never restore over the live project.
- Order: roles → schema → data → Auth data → Storage metadata → configuration.
- Compare per-table counts, `auth.users` = 22, `audit.logs` = 1427, `public.audit_logs` = 3696, 52 migration rows, function `def_md5`, enum labels, bucket definition.
- If any check fails: stop. No destructive action, no partial continuation.

## 5. Integrity and custody

- SHA-256 manifest for every file.
- Whole-set encryption (`age`) with the public key held by the security owner; private key stored separately.
- Two copies: one restricted-bucket object, one offline encrypted copy.
- Decryption access limited to the security owner and the named rollback authority; log every decryption.
- Retention: until the change is accepted and the legacy retention window closes.

## 6. Current blocker

Remote read access exists, but backup execution on production is **not authorized** in this phase. No backup artifacts exist. Every item above is pending the approvals in [REMOTE_BACKUP_RESTORE_PLAN.md](REMOTE_BACKUP_RESTORE_PLAN.md) §11.
