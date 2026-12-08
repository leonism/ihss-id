# Migration Reconciliation Manifest (Draft - Read-Only)

**No remote migration applied/repaired/reset.**

## Baseline
- Local canonical: 23 migrations `20261207090000`..`20261208015000` (current branch; the earlier 16-migration count described `main/350c225`).
- Remote (historical, unreverified this session): 51 migration records in `supabase_migrations.schema_migrations`; 28 public tables; custom `audit` schema; 1 storage bucket.
- Target project: `uitozuuuvypkqdnslsij` (`ihss`, ap-northeast-1).

## Required read-only comparison (blocked)
For each remote record/object capture:
| remote migration/version | local file | object(s) | present local | present remote | app-owned/managed | data impact | treatment | approval |
|---|---|---|---|---|---|---|---|---|

## Classification rules
1. Confirmed equivalent migration
2. Confirmed remote-only legacy migration
3. Confirmed local-only migration
4. Partially applied migration
5. Migration with conflicting effects
6. Unresolved discrepancy

## Prohibited until approved
- `supabase db push`
- `supabase db reset --linked`
- `supabase migration repair`
- remote DDL/DML, auth/storage/config changes

## Recommended next action
Read-only inventory export + object diff against clean-room canonical schema; produce row-by-row manifest; obtain Gate A approval before any corrective migration.
