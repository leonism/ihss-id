# Migration Reconciliation Manifest (Draft - Read-Only)

**No remote migration applied/repaired/reset.**

## Baseline
- Local canonical: 16 migrations `20261207090000`..`20261207091500` (main/350c225).
- Remote (verified read-only 2026-12-09): 51 migration records (latest `20260505144513`); 28 public tables; 22 Auth users; 1 Storage bucket; custom partitioned `audit` schema with 24 monthly child partitions. Only 3 of 21 canonical table names are present remotely; 18 canonical names are absent. See [Phase 3.3 Live Supabase Audit](PHASE_3_3_REMOTE_SUPABASE_AUDIT.md).
- Target project: `uitozuuuvypkqdnslsij` (`ihss`, ap-northeast-1).

## Required read-only comparison (partially inventoried 2026-12-09; object-level reconciliation remains blocked)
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
Complete a row-by-row migration/object diff against the clean-room canonical schema, including preservation classification for the 22 Auth users and existing Storage bucket. Complete backup and restore rehearsal. Obtain Gate A approval before any corrective migration. Do not run `supabase db push`, `supabase db reset --linked`, or `supabase migration repair`.
