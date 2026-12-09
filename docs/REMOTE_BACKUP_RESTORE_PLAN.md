# Remote Backup and Restore Plan: Phase 3.3-B

**Production status: Designed only.** Phase 3.3-D adds a synthetic PostgreSQL 17 backup/restore fixture and integrity-manifest verifier. No production backup, Auth export, Storage export, clone, restore, or remote database operation has been performed.

**Target inventory reference:** project ihss (uitozuuuvypkqdnslsij), region ap-northeast-1, PostgreSQL 17.11.0.003. These identifiers are a baseline, not authorization to connect.

**Companion documents:** [object reconciliation](REMOTE_OBJECT_RECONCILIATION.md), [security remediation design](PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md), [remote security remediation plan](REMOTE_SECURITY_REMEDIATION_PLAN.md), and [backup recovery report](REMOTE_BACKUP_RECOVERY_REPORT.md).

This document is a recovery design and execution checklist. It is not an instruction to run a production export now. Any production backup/export requires separate written authorization, a named operator, an approved window, a secure destination, and data-owner approval.

## 1. Recovery principles

1. Preserve the live Supabase project and all existing Auth identities. No project replacement or deletion is contemplated.
2. Keep application database objects, Auth user records, Auth configuration, Storage metadata, Storage object bytes, and project configuration as distinct recovery assets.
3. Never replay raw SQL dumps of Supabase-managed schemas (auth, storage, or extension-owned schemas) into a hosted Supabase project.
4. Treat role-only dumps, ACL exports, catalog extracts, and Auth CSV exports as evidence/reference artifacts unless a supported restoration procedure explicitly applies.
5. A backup is not a rollback path until a disposable recovery target has been restored and validated.
6. Keep backups encrypted, access-restricted, integrity-checked, and outside the repository. Never commit production exports or secrets.

## 2. Inventory baseline to re-check before an approved backup

The read-only audit recorded this snapshot on 2026-12-09. Re-run counts immediately before an approved backup; abort and reconcile if they differ.

| Asset | Recorded baseline |
|---|---:|
| PostgreSQL | 17.11.0.003 |
| Public tables / views | 28 / 2 |
| Public rows | 13,241 |
| audit.logs | 1 parent + 24 partitions; 1,427 rows |
| public.audit_logs | 3,696 rows |
| Migration history | 52 records; latest 20260505144513 |
| Auth users | 22 |
| Storage buckets | 1 private bucket, ihss |
| Storage objects | 0 |
| Custom/non-pg_* roles | 16 |
| Public enums | 12 |
| Public + audit functions | 15 |

The distinct audit table counts must not be combined or assumed to describe the same event set. F-12 requires row-level reconciliation on a separately approved clone.

Before any backup operation, record exact row counts by table, Auth-user inventory counts, Storage object listing, migration versions, function definitions, grants, policies, triggers, enum labels, sequences, extensions, and publications. Keep evidence in the restricted backup set, not Git.

## 3. Required backup set

Use a unique timestamped directory outside the repository and restrict access to the named operator and recovery owners.

~~~text
ihss-backup-<UTC timestamp>/
  00-manifest.json
  00-checksums.sha256
  01-application-schema.sql
  02-application-data.sql
  03-roles-reference.sql
  04-migration-history.csv
  05-acl-inventory.csv
  06-rls-policies.csv
  07-functions.csv
  08-triggers.csv
  09-enums.csv
  10-sequences.csv
  11-extensions-publications.csv
  12-row-counts.csv
  13-auth-user-inventory.csv       # approved, restricted, reference only
  14-auth-config-checklist.md      # no secrets or signing keys
  15-storage-buckets.csv           # metadata evidence only
  16-storage-object-manifest.csv
  storage-objects/                 # actual bytes, only if objects exist
  17-project-config-checklist.md   # names/status only, no secret values
  18-restore-log.md
~~~

The manifest should record project ref, region, database version, backup start/end UTC, operator, tool versions, source/target identifiers, row/object counts, artifact hashes, encryption method, access-control location, and each asset's recovery status.

Do not place connection strings, passwords, API keys, JWT signing keys, refresh tokens, SMTP credentials, service-role keys, or other secrets in the manifest.

## 4. Supabase CLI version and target preflight

The repository's CI pins Supabase CLI 2.62.10. Current CLI documentation has evolved, so the exact pinned binary must be checked before any production backup. This phase did not have the pinned CLI binary available for a local help inspection. The commands below are proposed v2-style commands, not verified executions.

On the approved operator workstation, run:

~~~bash
supabase --version
supabase db dump --help
supabase storage --help
supabase storage ls --help
supabase storage cp --help
~~~

Confirm the output is exactly the pinned CLI release and that the expected flags are present. For CLI v2.62.10, verify linked, schema, data-only, role-only, file, recursive, and experimental flags before using the examples below. If any flag differs, stop and revise the runbook for that binary. Do not upgrade the production backup CLI ad hoc during the backup window.

The examples use a linked project target. Before every export, independently verify the active project ref in the CLI output and Supabase Dashboard. A successful link operation is not proof that the linked project is the intended project.

No db push, linked db reset, migration repair, DDL/DML, or policy/grant change is part of a backup.

## 5. Application database schema and data

Supabase CLI db dump defaults to a local database unless the remote/linked target flag is supplied. The dump excludes Supabase-managed schemas such as auth, storage, and extension-created schemas by default. Its default output is schema-only; data and custom roles require explicit flags. These exclusions are intentional and must not be bypassed to create a raw managed-schema restore.

After authorization and CLI preflight, create an application-only schema dump and data dump:

~~~bash
# Proposed for repository-pinned Supabase CLI v2.62.10.
# Check supabase db dump --help before executing.
supabase db dump --linked --schema public,audit \
  --file 01-application-schema.sql

supabase db dump --linked --data-only --schema public,audit \
  --file 02-application-data.sql
~~~

The output is plain SQL. Review the dump for:
- only approved application schemas and objects;
- no managed auth or storage definitions;
- no secrets embedded in function bodies, settings, or rows;
- complete inclusion of required data, sequences, policies, triggers, functions, and partitions;
- absence of unsupported ownership or privileged statements before any clone restore.

If an object is absent because of CLI exclusions, extension ownership, permissions, or unsupported dump behavior, record the gap and define a supported separate recovery method. Do not expand the dump to managed schemas by guesswork.

### 5.1 Roles and grants

A role-only export may be useful for forensic comparison:

~~~bash
supabase db dump --linked --role-only --file 03-roles-reference.sql
~~~

This is a **reference artifact only**, not a script to replay wholesale into another Supabase project. Managed roles, ownership, membership, passwords, default privileges, and hosted-superuser restrictions differ between projects. Reconstruct application-owned roles and grants from a reviewed, least-privilege matrix on the recovery target. Never overwrite managed role passwords or grants.

Also export application ACL and default-privilege evidence. PostgreSQL default privileges on the destination can grant broader permissions than the source dump. The clone procedure must compare and constrain destination defaults before restoring application schema/data.

## 6. Migration history and catalog evidence

Export migration history for comparison, not to force a clone's migration ledger to match by manually inserting records. The approved clone process should retain platform migration metadata and record differences in the reconciliation log.

Capture at minimum:
- migration version/name rows;
- schema, table, column, constraint, and index inventories;
- schema/table/sequence/function ACLs and default privileges;
- RLS enabled/forced state and every policy definition;
- function identity arguments, language, owner, security-definer flag, configuration/search path, ACL, and definition hash;
- trigger definitions and enabled state;
- enum labels/order;
- sequence ownership and current values;
- extensions and versions;
- publications and publication table membership;
- partition parent/child bounds, RLS state, and indexes.

The SQL catalog extracts in the earlier plan can be retained as query templates, but validate them against the PostgreSQL 17 catalog and execute them only in the approved backup context. Save each CSV with a stable column header and checksum.

Do not use total table counts alone. Record per-table counts and compare the two audit stores independently.

## 7. Auth: user data is not the same as Auth recovery

Supabase manages the auth schema. The standard CLI db dump intentionally excludes it. Do not use raw pg_dump of auth.users, auth.identities, sessions, refresh tokens, MFA factors, or other internal Auth tables as a normal hosted restore procedure.

### 7.1 Auth inventory export

Supabase documents that auth.users and auth.identities can be queried through the SQL Editor and exported as CSV. Treat such exports as **restricted inventory/evidence**, not as a supported round-trip restore format.

Do not use SELECT * for an operational report. Export only the minimum fields approved by the data owner. Do not export password hashes, bearer/session tokens, MFA secrets, recovery codes, or other credentials to the inventory CSV. Any identity attributes or email addresses are personal data and must be encrypted and access-restricted.

A CSV export does not prove that password hashes, provider identities, MFA state, sessions, refresh tokens, or authentication behavior can be restored from CSV.

### 7.2 Auth recovery path

The preferred documented Supabase project-clone path is currently Beta and creates a database-only copy. The documentation states that clone transfers database schema/data/roles and Auth user records, including hashed passwords and authentication records. It also transfers the encryption root key. This can preserve Auth data more faithfully than treating CSV as a backup.

The clone path still requires manual reconfiguration of Auth settings and API keys, as well as other project configuration. It must not be assumed to preserve all operational state. Check current plan eligibility, physical-backup prerequisites, feature availability, and exact clone behavior immediately before an approved rehearsal.

If cloning is unavailable, obtain a vendor-supported recovery procedure for preserving Auth users, identities, and credentials. Do not design a raw managed-table import as a fallback.

### 7.3 Auth configuration inventory

Record configuration separately, without secret values:
- enabled providers and signup/confirmation settings;
- password policy and leaked-password protection status;
- MFA policy and supported factors;
- JWT expiry and refresh-token rotation/reuse settings;
- email templates and sender configuration;
- SMTP configuration presence and operator ownership;
- redirect URLs and site URL;
- rate limits and related Auth settings;
- signing-key configuration identifiers and rotation/key-custody procedure.

Signing keys, SMTP secrets, and API keys must be provisioned through the approved secret-management process, not embedded in this backup set.

## 8. Storage: bucket metadata and object bytes are separate

The database contains Storage metadata, but a database backup does not include the actual objects served through the Storage API. Restoring database data does not recover object bytes deleted after that backup.

The audited baseline recorded one private bucket, ihss, with zero objects. Re-check this immediately before the approved export. A zero-object snapshot still needs a timestamped listing as evidence.

### 8.1 Bucket and object inventory

Record bucket definitions and policies through supported Supabase APIs/dashboard evidence. Record the object listing, bucket/path, size, MIME type, and available checksum metadata. Treat metadata as inventory, not file content.

### 8.2 Object-content export

The Storage CLI copy command is experimental and requires the experimental flag. The current v2-style CLI reference documents linked, recursive, and experimental flags. Validate those exact flags using the pinned binary before use.

For a non-empty bucket, the proposed command is:

~~~bash
# Run only after the Storage listing is reviewed and the export is authorized.
supabase storage cp --linked --experimental --recursive \
  "ss:///ihss" "./storage-objects/ihss"
~~~

Verify the downloaded object list against the manifest. Calculate SHA-256 locally for every downloaded file and compare against a trusted source checksum where available. Storage metadata's size or ETag is not automatically equivalent to a SHA-256 checksum.

Do not execute storage rm, storage mv, or upload/copy in the reverse direction during backup. These are not required for export.

## 9. Project configuration and integrations

Neither a logical database dump nor a database-only clone necessarily reconstructs the full project. Record and separately reconfigure, as applicable:
- Auth settings and API keys;
- signing keys and key rotation;
- SMTP and email delivery;
- Storage bucket settings and object bytes;
- Edge Functions and their secrets;
- Realtime configuration;
- database settings, extensions, and extension versions;
- network restrictions, SSL enforcement, compute/disk attributes;
- integrations, log drains, add-ons, read replicas, and scheduled jobs;
- Cloudflare Workers, Durable Objects, service bindings, secrets, routes, and DNS.

Record names, status, and required owner only. Do not export actual secret values into the backup directory or Git.

## 10. Integrity, encryption, and retention

After all exports complete:
1. Generate SHA-256 checksums for every file and object.
2. Create a manifest that lists each asset and its source, method, timestamp, count, checksum, and recovery classification.
3. Encrypt the backup using the organization's approved encryption tooling and named recipient key(s).
4. Store two independently recoverable encrypted copies, one in an approved restricted storage location and one offline.
5. Verify the encrypted archive can be decrypted by the authorized recovery owner in a controlled environment.
6. Keep the private decryption key separate from the backup.
7. Record access, transfer, and decryption events.
8. Apply retention and deletion rules only after data-owner approval.

A checksum proves that an artifact has not changed relative to its recorded checksum. It does not prove that the artifact is complete or restorable.

## 11. Restore rehearsal and acceptance

The restore target must be a disposable Supabase project/clone or another explicitly approved isolated environment. Creating such a project or clone is a separate owner-authorized operation. Do not restore to the live project.

### 11.1 Preferred clone-assisted rehearsal

If the current Supabase Beta clone workflow is available and approved:
1. Create a disposable clone from an approved backup point.
2. Record clone source project/ref, backup timestamp, target ref, PostgreSQL version, and clone workflow result.
3. Verify the transferred Auth user inventory and authentication-critical attributes without disclosing credentials.
4. Manually reconfigure target Auth settings, API keys, Storage configuration, Storage object bytes, Edge Functions, secrets, Realtime, and other required project settings.
5. Compare application schema, data, roles, ACLs, policies, functions, triggers, partitions, and migrations to the source manifest.
6. Perform application smoke tests only against the isolated clone.

The clone is Beta and database-only. Confirm current supported features and limitations at execution time. Do not treat the availability of a clone operation as proof the whole application is recovered.

### 11.2 Logical application-schema rehearsal

If a logical dump is used, restore only approved public and audit application objects into a supported disposable Supabase target whose managed schemas are already provisioned by the platform. Use the plain SQL files with the appropriate PostgreSQL client only after a DBA has reviewed ownership, default ACLs, extensions, sequences, and dependencies. Do not replay the reference role-only export or managed Auth/Storage SQL.

Before schema/data restore, inspect destination default privileges and revoke any unintended default grants from anon and authenticated. Reapply only the reviewed application ACL matrix. Validate all RLS policies and application role behavior after restore.

Do not assume that a successful SQL command is a successful restore.

### 11.3 Validation matrix

| Asset | Acceptance evidence |
|---|---|
| PostgreSQL | expected major version, target identity recorded |
| Application tables/data | per-table row counts and key integrity match the manifest |
| Audit stores | audit.logs and public.audit_logs separately counted and reconciled |
| Migrations | migration history compared, differences explained; no ledger spoofing |
| Roles and grants | app-owned role/ACL matrix reviewed; no unnecessary PUBLIC/anon/authenticated rights |
| Functions/triggers | function definition hashes, owner, security mode, configuration, grants, trigger behavior checked |
| RLS | parent and all 24 child partition states and policies validated; no child bypass path |
| Auth | user count and identity inventory reconciled; supported sign-in/recovery/MFA checks completed without exposing credentials |
| Storage | bucket definitions plus every object byte verified; SHA-256 manifest matches |
| Project configuration | all required Auth, Storage, Realtime, Edge Function, secret, network, and integration settings recorded and reconfigured |
| Application | authenticated smoke tests for required roles and core workflows pass |
| Operational recovery | authorized owner can access encrypted backup and recovery credentials |

For the pre-remediation audit snapshot, the recorded baseline was parent RLS enabled and 24 child partitions with RLS disabled. The expected state in a post-remediation clone must instead match the approved remediation specification. Do not blindly assert the insecure baseline as the desired post-remediation state.

### 11.4 Recovery state labels

Every artifact and subsystem must be labelled separately:

- **Designed:** procedure documented.
- **Created:** export/backup artifact generated and checksummed.
- **Restored:** recovery executed on an isolated target.
- **Verified:** every required integrity, security, Auth, Storage, configuration, and application check passed and the recovery owner signed the record.

The current Phase 3.3-B state is **Designed** only. No backup set has been created, restored, or verified.

## 12. Approvals required before execution

| Approval | Owner | Evidence |
|---|---|---|
| Production backup/export | Project owner + data owner | Written scope, date/window, operator, data handling destination |
| Auth/PII export | Data protection owner | Approved minimal fields, encryption, access, retention |
| Storage export | Storage/data owner | Bucket/object scope, destination, checksum process |
| Clone/recovery target | Project owner | Explicit approval to create a disposable target and expected cost/retention |
| Restore rehearsal | Engineering lead + DBA | Restore log, integrity results, application checks |
| Encryption key custody | Security owner | Named custodians, recovery test, rotation plan |
| Rollback authority | Named incident/change owner | Written authorization and activation criteria |

## 13. Explicit prohibitions for Phase 3.3-B

No production backup/export, linked database operation, clone creation, remote DDL/DML, Auth/Storage modification, project configuration change, Cloudflare deployment, DNS, secrets, or production deployment is authorized by this document.

No one may infer permission to execute from the presence of example commands. A separate explicit authorization is required.


## Phase 3.3-D synthetic rehearsal and integrity controls

The repository adds a local-only PostgreSQL 17 fixture and a versioned backup manifest verifier. The fixture uses synthetic rows, a no-login role, a custom-format database dump, and a schema-only snapshot. It signs the manifest with an ephemeral Ed25519 key, removes the source container before restore, restores to a separate target, and checks schema, role/grants, row count, and a deterministic data fingerprint. Negative tests cover target/major mismatches, changed or missing artifacts, path traversal, symlinks, checksum corruption, failed restore, schema drift, and a wrong row-count expectation.

This is evidence for the fixture and verifier only. It does not export or restore the connected Supabase project, Auth identities, Storage object bytes, project settings, Edge Functions, Cloudflare resources, or secrets. Artifact checksums do not encrypt artifacts. Real backups still require an approved encrypted destination, owner-authorized scope, data-protection approval, retention policy, recovery key custody, and separately tested service-level recovery.

The read-only clone runner requires a valid signed pre-operation approval and signed post-operation provenance, plus an independently trusted owner public key/fingerprint. The repository has no configured owner trust anchor; therefore real approval remains MANUAL_REQUIRED. The runner is pinned to clone:read-only-verify and does not grant clone creation, backup export, restore, Auth/Storage mutation, project configuration, or deployment authority.

RPO, RTO, backup frequency, retention durations, and restore-test cadence remain owner decisions. All prohibitions in Section 13 remain in force.
