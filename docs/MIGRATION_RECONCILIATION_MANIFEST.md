# Migration Reconciliation Manifest (Read-Only)

**No remote migration applied, repaired, or reset.** Phase 3.3-B is investigation, documentation, and test design only.

## Baseline (verified 2026-12-09)

| Item | Value |
|---|---|
| Target project | `uitozuuuvypkqdnslsij` (`ihss`, `ap-northeast-1`, PG `17.11.0.003`) |
| Remote migration records | **52** (latest `20260505144513`) |
| Canonical migrations | **23** (`20261207090000`–`20261208015000`) |
| Remote public tables / views | 28 / 2 |
| Canonical public tables | 21 |
| Canonical table names present remotely | 3 (`facilities`, `roles`, `users`) |
| Remote enums / functions / triggers | 12 / 15 / 34 |
| Remote foreign keys | 50 (42 unindexed) |
| Auth users | 22 (all confirmed) |
| Storage | 1 private bucket `ihss`, 5 MiB limit, 0 objects |
| `audit.logs` | partitioned, 24 children, 1427 rows (all in `logs_2026_05`) |

Full evidence: [object reconciliation matrix](REMOTE_OBJECT_RECONCILIATION.md). Live audit: [Phase 3.3 audit](PHASE_3_3_REMOTE_SUPABASE_AUDIT.md).

## Classification rules

1. Confirmed equivalent migration/object
2. Confirmed remote-only legacy migration/object
3. Confirmed local-only migration/object
4. Partially applied migration
5. Migration/object with conflicting effects or shape
6. Unresolved discrepancy

## Object-level matrix (summary)

Row-by-row tables, enums, functions, triggers, partitions, and all 52 migrations are in [REMOTE_OBJECT_RECONCILIATION.md](REMOTE_OBJECT_RECONCILIATION.md). Summary:

| Class | Count | Objects |
|---|---|---|
| 1 equivalent | 0 | No remote object matches canonical |
| 2 remote-only legacy | 52 migrations, 10 tables, 2 views, 8 enums, 15 functions, 34 triggers, 1 bucket, 1 publication | Legacy prototype surface |
| 3 local-only | 23 migrations, 18 tables, 12 enums, 11 functions, 8 triggers, 7 buckets | Canonical surface not yet remote |
| 4 partially applied | 0 confirmed | Needs per-migration replay diff |
| 5 conflicting | 18 tables, 4 enums, 2 audit trigger families, 1 bucket | Shared names with incompatible shape |
| 6 unresolved | — | API exposed schemas, Auth config, value-level data maps |

### Migration history

All 52 remote migration versions are class 2. None matches the canonical `20261207…`/`20261208…` sequence. They are history evidence; do not repair or rewrite them without approval.

### Shared-name conflicts (class 5)

`users`, `roles`, `facilities`, `audit_logs`↔`audit_log`, and every legacy log table share a name or role with canonical objects but have different columns. `distribution_status`, `equipment_status`, `facility_type`, and `test_result` share names with different enum labels. A rename-before-create or explicit column mapping is required.

## Prohibited until approved

- `supabase db push`
- `supabase db reset --linked`
- `supabase migration repair`
- Remote DDL/DML, data cleanup, policy/grant changes
- Auth/user/MFA/password-policy changes
- Storage bucket/object changes
- Cloudflare deploy, binding, secret, or DNS changes

## Recommended next action

1. Complete the value-level data mapping per table (owner input required).
2. Produce and verify the encrypted backup set per [REMOTE_BACKUP_RESTORE_PLAN.md](REMOTE_BACKUP_RESTORE_PLAN.md).
3. Rehearse Strategy A on a disposable clone per [REMOTE_SECURITY_REMEDIATION_PLAN.md](REMOTE_SECURITY_REMEDIATION_PLAN.md).
4. Obtain Gate A approval for the exact SQL, target, window, and rollback.
5. Execute only after the clone rehearsal is green.
