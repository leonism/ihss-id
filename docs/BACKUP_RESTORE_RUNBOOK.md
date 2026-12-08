# Backup and Restore Runbook

> **Status:** planning document. **No backup, restore, reset, or remote database operation was executed in this phase.**
> **Scope:** staging rehearsal now; production reconciliation only after the approval gates in [`OPEN_DECISIONS.md`](OPEN_DECISIONS.md) OD-01 and [`SUPABASE_RESET_RUNBOOK.md`](SUPABASE_RESET_RUNBOOK.md).

## 1. Why this exists

The hosted production project has historical migration divergence. A verified backup and a restore rehearsal are preconditions for any approved reconciliation. A green local `supabase db reset` is **not** a backup and **not** permission to reset the hosted project.

## 2. Backup set

| Item | Method | Evidence to record |
|---|---|---|
| Database schema + data | `pg_dump` custom format from the project connection string, or Supabase dashboard backup | Dump filename, size, SHA-256, timestamp, PostgreSQL version |
| Roles and grants | `pg_dumpall --roles-only` or captured role/grant query output | Role list, membership list, grant matrix |
| Migration history | Read-only export of `supabase_migrations.schema_migrations` | Row count, ordered list, checksum |
| Auth configuration | Read-only Auth settings export (providers, redirect URLs, JWT expiry, signup flags) | Screenshot or API JSON without secrets |
| Auth users | Read-only user inventory (id, email, created_at, last_sign_in_at); no password hashes exported | Count and export timestamp |
| Storage | Bucket list, policies, object manifest (bucket, path, size, checksum) | Manifest file and object count |
| Extensions and custom schemas | `pg_dump` covers them; verify `private`, `audit`, `storage`, `auth` schemas are present in the dump | Schema list |
| Secrets | **Not** part of the backup. Record names and owners only. | Secret inventory, no values |

Never place a dump, connection string, service key, or Auth user export in the repository or a CI artifact with broad access.

## 3. Restore rehearsal (staging only)

1. Create a disposable restore target: a staging database or a separate staging project used only for the rehearsal.
2. Restore the dump with `pg_restore --clean --if-exists --no-owner` into the disposable target.
3. Run verification queries:
   - table count matches the source (21 public tables expected from canonical migrations; the hosted project may differ until reconciled);
   - enum count and labels match;
   - `storage.buckets` rows match the manifest;
   - `pg_policies` count and names match;
   - `audit_log` row count and append-only trigger exist;
   - `users.is_super_admin` and its guard trigger exist;
   - row counts for a sample of reference tables match.
4. Run `supabase db lint` and the pgTAP suite against the restored target where the schema matches the repository.
5. Record restore duration and every mismatch.
6. Destroy the disposable target only after the evidence is stored.

A staging rehearsal does **not** authorise a production restore.

## 4. Restore verification checklist

- [ ] Dump checksum matches the recorded value.
- [ ] Restore completes without unresolved errors.
- [ ] Table, enum, function, trigger, policy, and bucket counts match the source.
- [ ] RLS is enabled on every public table.
- [ ] `anon` has no public table privileges.
- [ ] `audit_log` rejects update and delete.
- [ ] Auth user count matches the exported inventory.
- [ ] Storage object count and manifest checksums match.
- [ ] Application smoke tests pass against the restored staging target.
- [ ] Restore duration recorded.
- [ ] Evidence stored outside the repository.

## 5. Recovery objectives (to be approved)

| Objective | Proposed value | Owner |
|---|---|---|
| RPO (maximum data loss) | 24 hours for staging; production value requires owner approval | Project owner |
| RTO (time to restore) | 4 hours for staging; production value requires owner approval | Platform owner |
| Backup retention | 30 days for staging; production value requires compliance approval | Compliance owner |
| Restore test cadence | Before each staging release and quarterly for production | Platform owner |

These are proposals. Do not present them as approved.

## 6. Production gate (not executed)

Before any production restore or reconciliation:

1. Fresh read-only inventory.
2. Complete schema and migration-history export.
3. Auth and Storage inventory.
4. Verified database backup with checksum.
5. Successful restore rehearsal in an isolated environment.
6. Reviewed reset/reconciliation manifest.
7. Explicit project-owner approval, maintenance window, and rollback plan.

Prohibited until then:

- `supabase db push` against production;
- `supabase db reset --linked`;
- `supabase migration repair`;
- destructive remote SQL;
- Auth user deletion;
- Storage bucket or object deletion;
- production migration application.

## 7. Evidence template

| Field | Value |
|---|---|
| Environment | staging / production (must be stated) |
| Project ref | recorded, not a secret |
| PostgreSQL version | |
| Backup timestamp (UTC) | |
| Dump SHA-256 | |
| Restore target | |
| Restore start/end (UTC) | |
| Verification result | pass / fail with mismatch list |
| Operator | |
| Approver | |
