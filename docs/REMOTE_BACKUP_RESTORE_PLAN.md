# Remote Backup and Restore Plan — Phase 3.3-B

**Status:** Designed, not executed. No backup has been taken from `uitozuuuvypkqdnslsij` in this phase.
**Project:** `ihss` — `uitozuuuvypkqdnslsij`, `ap-northeast-1`, PostgreSQL `17.11.0.003`, 28 MB.
**Companion:** [reconciliation matrix](REMOTE_OBJECT_RECONCILIATION.md), [security remediation plan](REMOTE_SECURITY_REMEDIATION_PLAN.md).

This plan produces a restore-verifiable backup set before any remote change. It covers database, migration history, Auth, Storage, and configuration. It does not authorize a production backup run; that requires the approvals in §9.

## 1. Assets and recovery targets

| Asset | Size / count | Method | Recovery target |
|---|---|---|---|
| `public` schema (28 tables, 2 views, 13 241 rows) + `audit.logs` (1 427 rows) | 28 MB total | `pg_dump` schema + data | RPO 0 for the backup instant; RTO ≤ 4 h |
| `audit` schema (1 parent + 24 partitions, 1427 rows) | included | `pg_dump` | Same |
| Migration history (`supabase_migrations.schema_migrations`, 52 rows) | 52 rows | `pg_dump --table` + CSV | Exact 52 rows |
| Roles, grants, schema ACLs | 16 roles | `pg_dumpall --roles-only` + ACL export | Exact |
| Functions, triggers, policies, extensions, sequences, publications | 15 functions, 35 non-internal public table triggers (0 audit, 7 event triggers cataloged separately), 85 policies | included in schema dump + catalog CSV | Exact |
| Auth users | 22, all confirmed | Supabase-supported user export/Admin path + dashboard backup evidence; raw `auth` SQL dump reference-only | 22 users, identities intact |
| Auth configuration | providers, password policy, leaked-password setting, signing-key/session settings | Management API export / dashboard record | Documented |
| Storage bucket `ihss` | 1 private bucket, 0 objects | bucket metadata export + object manifest; object-content export via Storage API/S3 path when non-empty | Definition exact; object count/checksums exact |
| Project configuration | API exposed schemas, JWT/anon key presence, pooler mode | management metadata | Documented |

## 2. Backup set layout

```
ihss-backup-<UTC timestamp>/
  00-manifest.json
  00-manifest.sha256
  01-globals.sql              # roles, role memberships
  02-schema-public.sql        # DDL only, public + audit
  03-schema-auth-storage.sql  # DDL only, auth + storage
  04-data-public.dump         # custom format, public + audit
  05-data-auth.dump           # custom format, auth (users, identities)
  06-data-storage.dump        # custom format, storage metadata
  07-migrations.csv           # schema_migrations exact rows
  08-acl.csv                  # schema/table/function ACLs
  09-policies.csv             # pg_policies full text
  10-functions.csv            # identity, secdef, proconfig, acl, def hash
  11-triggers.csv             # trigger defs
  12-enums.csv                # enum labels and order
  13-sequences.csv            # current values
  14-extensions.csv           # name, schema, version
  15-publication.csv          # publication + tables
  16-storage-buckets.csv      # bucket definitions
  17-storage-objects.csv      # object manifest (path, size, mime, checksum)
  18-rowcounts.csv            # per-table exact counts
  19-auth-config.md           # Auth settings export/record
  20-restore-log.txt
```

`00-manifest.json` records: project ref, region, PG version, backup start/end UTC, tool versions (`pg_dump`, `supabase`), object counts, per-file SHA-256, and the operator identity.

## 3. Pre-backup checks (read-only)

```sql
select current_database(), version();
select count(*) from auth.users;                      -- expect 22
select count(*) from public.users;                    -- expect 22
select count(*) from audit.logs;                      -- expect 1427
select count(*) from public.audit_logs;               -- expect 3696
select count(*) from storage.objects;                 -- expect 0
select count(*) from supabase_migrations.schema_migrations; -- expect 52
```

Abort if any value differs from the recorded baseline. Reconcile before dumping.

## 4. Database backup

Use the session pooler or direct connection string from the Supabase dashboard; never commit it. Set `PGSSLMODE=require`.

```bash
# 1. Roles and memberships (cluster-level)
pg_dumpall --roles-only --no-role-passwords \
  --dbname "$SUPABASE_DB_URL" > 01-globals.sql

# 2. Schema only, application schemas
pg_dump --schema-only --schema=public --schema=audit \
  --no-owner --no-privileges \
  --dbname "$SUPABASE_DB_URL" > 02-schema-public.sql

# 3. Schema only, managed schemas needed for restore fidelity
pg_dump --schema-only --schema=auth --schema=storage \
  --no-owner --no-privileges \
  --dbname "$SUPABASE_DB_URL" > 03-schema-auth-storage.sql

# 4. Data, custom format (compressed, restorable selectively)
pg_dump --data-only --schema=public --schema=audit \
  --format=custom --compress=9 \
  --dbname "$SUPABASE_DB_URL" > 04-data-public.dump

# 5. Auth data (users + identities only; not sessions/tokens)
pg_dump --data-only --table=auth.users --table=auth.identities \
  --format=custom --compress=9 \
  --dbname "$SUPABASE_DB_URL" > 05-data-auth.dump

# 6. Storage metadata
pg_dump --data-only --schema=storage \
  --format=custom --compress=9 \
  --dbname "$SUPABASE_DB_URL" > 06-data-storage.dump
```

Notes:
- `--no-owner` keeps the dump portable to a clone; owners are reapplied from `01-globals.sql` or left to the clone's managed roles.
- Do not dump `auth.sessions`, `auth.refresh_tokens`, or `storage.objects` content through SQL; sessions are not restorable evidence and object content is served by the Storage API.
- Exclude `realtime` runtime state; it is rebuilt by the platform.

## 5. Catalog evidence export

```sql
\copy (select * from supabase_migrations.schema_migrations order by version) to '07-migrations.csv' csv header
\copy (select n.nspname, c.relname, c.relkind, pg_get_userbyid(c.relowner) owner,
              coalesce(array_to_string(c.relacl,','),'') acl
       from pg_class c join pg_namespace n on n.oid=c.relnamespace
       where n.nspname in ('public','audit') order by 1,2) to '08-acl.csv' csv header
\copy (select schemaname, tablename, policyname, cmd, roles::text, coalesce(qual,''), coalesce(with_check,'')
       from pg_policies where schemaname in ('public','audit') order by 1,2,3) to '09-policies.csv' csv header
\copy (select n.nspname, p.proname, pg_get_function_identity_arguments(p.oid) args,
              p.prosecdef, coalesce(array_to_string(p.proconfig,','),'') proconfig,
              md5(pg_get_functiondef(p.oid)) def_md5
       from pg_proc p join pg_namespace n on n.oid=p.pronamespace
       where n.nspname in ('public','audit') order by 1,2,3) to '10-functions.csv' csv header
\copy (select n.nspname, c.relname, t.tgname, pg_get_triggerdef(t.oid)
       from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace
       where not t.tgisinternal and n.nspname in ('public','audit') order by 1,2,3) to '11-triggers.csv' csv header
\copy (select n.nspname, t.typname, e.enumlabel, e.enumsortorder
       from pg_type t join pg_namespace n on n.oid=t.typnamespace join pg_enum e on e.enumtypid=t.oid
       where n.nspname='public' order by 1,2,4) to '12-enums.csv' csv header
\copy (select schemaname, sequencename, data_type, start_value, increment_by, last_value
       from pg_sequences where schemaname in ('public','audit')) to '13-sequences.csv' csv header
\copy (select extname, extversion from pg_extension order by 1) to '14-extensions.csv' csv header
\copy (select pubname, puballtables from pg_publication) to '15-publication.csv' csv header
\copy (select id, name, public, file_size_limit, allowed_mime_types from storage.buckets) to '16-storage-buckets.csv' csv header
\copy (select bucket_id, name, (metadata->>'size')::bigint size_bytes, (metadata->>'mimetype') mimetype
       from storage.objects order by 1,2) to '17-storage-objects.csv' csv header
```

Row counts (exact) are captured with the query pattern in §3 and written to `18-rowcounts.csv`; compare every table, not just totals.

## 5.1 Supabase-hosted feasibility limits (design review; not a restore rehearsal)

- `pg_dumpall --roles-only` is not directly restorable on Supabase hosted targets (managed roles/superuser grants differ). Keep as reference; reconstruct app grants via reviewed SQL.
- Managed schemas (`auth`, `storage`, `realtime`, `extensions`, `vault`, `graphql*`, `supabase_migrations`) are platform-owned. Dump for evidence/diff only; do not replay blindly into another Supabase project.
- Auth users/identities: preserve via approved Supabase-supported export/Admin path; raw `auth` table dumps are reference-only unless a supported restore path requires them.
- Storage object content: export via Storage API/S3-compatible path with manifest + SHA-256; metadata SQL dump alone is insufficient.
- "Verified" backup = actual restore rehearsal on isolated target with all §9 checks passed. No rehearsal executed this phase.

## 6. Auth export

Database dump covers `auth.users` and `auth.identities`. Also record, without changing anything:

- Provider configuration (email, OAuth providers enabled).
- Password policy: minimum length, required character classes, leaked-password protection state.
- MFA factors per user count (`auth.mfa_factors`), if any.
- Email templates and SMTP configuration presence (not secrets).
- JWT expiry and refresh-token rotation settings.
- `auth.users` row count, confirmed count, last sign-in distribution.

Store as `19-auth-config.md`. Do not export password hashes to a lower-trust location; they stay inside the encrypted backup.

## 7. Storage export

Bucket `ihss` is private with 0 objects, so content export is a no-op today. Still record the definition and, if objects appear before execution, export them with the Storage API:

```bash
supabase storage cp --recursive "ss:///ihss" "./storage/ihss"
```

Verify each object's SHA-256 against `17-storage-objects.csv`. Do not rely on SQL alone for object content.

## 8. Integrity, encryption, and retention

```bash
# Per-file checksums
shasum -a 256 * > 00-manifest.sha256

# Encrypt the whole set (recipient key held by security owner)
tar -czf ihss-backup.tar.gz ihss-backup-*/
age -r "$BACKUP_PUBLIC_KEY" -o ihss-backup.tar.gz.age ihss-backup.tar.gz

# Verify encryption round-trip on a scratch host
age -d -i "$BACKUP_PRIVATE_KEY" ihss-backup.tar.gz.age | tar -tzf - | head
```

- Two copies: one encrypted object in a restricted bucket, one offline encrypted copy.
- Retention: keep until the change is accepted and the legacy retention window closes, then per the records policy.
- Access: security owner and rollback authority only. Record who decrypted and when.
- Never store the private key beside the backup.

## 9. Restore rehearsal (mandatory before production)

Restore to a disposable project or an isolated schema. Do not restore over the live project.

```bash
# 1. Create disposable project; capture its connection string.
# 2. Restore roles (review conflicts with managed roles first).
psql "$CLONE_DB_URL" -v ON_ERROR_STOP=1 -f 01-globals.sql

# 3. Restore application schema and data.
psql "$CLONE_DB_URL" -v ON_ERROR_STOP=1 -f 02-schema-public.sql
pg_restore --dbname "$CLONE_DB_URL" --no-owner --exit-on-error 04-data-public.dump

# 4. Restore Auth data after the clone's auth schema exists.
pg_restore --dbname "$CLONE_DB_URL" --no-owner --exit-on-error 05-data-auth.dump

# 5. Restore Storage metadata.
pg_restore --dbname "$CLONE_DB_URL" --no-owner --exit-on-error 06-data-storage.dump
```

`01-globals.sql` may conflict with clone-managed roles (`supabase_admin`, `authenticator`, `service_role`). Review, then restore only the application-owned roles; never overwrite managed role passwords.

### 9.1 Restore validation

| Check | Expected |
|---|---|
| `auth.users` count | 22 |
| `public.users` count | 22, same ids as `auth.users` |
| `audit.logs` count | 1427 |
| `public.audit_logs` count | 3696 |
| Per-table counts | equal to `18-rowcounts.csv` |
| `schema_migrations` | 52 rows, latest `20260505144513` |
| Functions / triggers / policies | counts equal to 15 / 35 / 85; `def_md5` equal for functions |
| Enums | 12 public enums, labels and order equal |
| Extensions | 7, versions equal |
| Bucket `ihss` | private, 5 MiB, 0 objects |
| RLS state | parent on, 24 children off (pre-remediation baseline) |
| App smoke on clone | login, dashboard, one read per core table |

Record results in `20-restore-log.txt`. A restore that fails any check is not a valid rollback path.

## 10. Ordering

1. Pre-backup counts (§3).
2. Dump schema, then data, then Auth, then Storage metadata.
3. Export catalog evidence.
4. Checksums, encrypt, copy twice.
5. Restore to clone.
6. Validate (§9.1).
7. Only then request execution approval.

Never run the backup and the remediation in the same window without a verified restore between them.

## 11. Approvals

| Approval | Owner | Evidence required |
|---|---|---|
| Backup execution on production | Project owner | This plan + maintenance window |
| Encryption key custody | Security owner | Named key holders, rotation rule |
| Restore rehearsal | Engineering lead | `20-restore-log.txt` with all checks green |
| Rollback authority | Named person | Written authority in the change ticket |
| Data-retention window for legacy objects | Data owner | Retention decision recorded |

No backup, restore, or remote change was performed in Phase 3.3-B.
