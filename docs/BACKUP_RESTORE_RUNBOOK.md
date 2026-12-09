# Backup and Restore Runbook

**Status: designed / not executed against the hosted Supabase project.**  
The repository contains synthetic PostgreSQL 17 backup/restore rehearsal evidence only. It has not created, exported, cloned, restored, or verified a production backup.

The detailed inventory and Supabase-specific backup design remain in `REMOTE_BACKUP_RESTORE_PLAN.md`. This runbook defines the operational gate and evidence required before any real backup or recovery.

## 1. Recovery authority and scope

Before a production backup/export or recovery, record written approval from the project owner, data owner, security owner and named recovery authority. Approval must identify the exact existing project reference and verified region; purpose and asset scope; operator and reviewer; time window and expected impact; encrypted destination and access list; data-protection classification and retention rule; recovery target; rollback authority; and communications lead.

The existing hosted project must be preserved. No project replacement, remote reset, destructive cleanup, blind migration push, or migration-history repair is authorized by this runbook.

## 2. Recovery assets are separate

| Asset | Backup/recovery evidence |
|---|---|
| Application PostgreSQL schemas/data | Approved application-only export/managed backup, manifest and isolated restore validation |
| Supabase Auth | Vendor-supported project clone/backup behavior and Auth configuration inventory; a CSV is not a credential restore |
| Supabase Storage | Bucket metadata/policies and actual object bytes, with a per-object integrity manifest |
| Functions and platform configuration | Inventory and approved reconfiguration procedure |
| Cloudflare Workers and Durable Objects | Configuration/source, version evidence, binding/secret inventory (names only), state-retention/recovery plan |
| Secrets and signing keys | Separate secret-manager custody, rotation and recovery process; never in dumps or this repository |
| Audit evidence | Retention and legal-hold treatment; audit stores are inventoried and reconciled separately |

Do not restore raw Supabase-managed `auth`, `storage`, or extension-owned schemas using an application database dump.

## 3. Pre-backup checks

1. Verify the current project ref and actual region using an independently approved read-only method.
2. Capture migration history, schema/object inventory, per-table row counts, RLS/policy/grant/function/trigger inventory, Storage bucket/object listing, Auth configuration inventory and platform integrations.
3. Compare the new inventory with the approved reconciliation baseline. Abort if unexplained changes are present.
4. Confirm the approved backup method and CLI/tool versions against current vendor documentation and pinned tool help.
5. Confirm encrypted destination capacity and restricted access.
6. Confirm no production secret or PII will be written to the repository, CI logs, or public artifacts.
7. Confirm RPO/RTO, backup cadence, retention, legal-hold and restore rehearsal objectives have been approved under OD-16/OD-08.
8. Capture operator, reviewer, start/end times, change ID and approval references.

## 4. Backup creation and integrity

The authorized operator follows the reviewed procedure in `REMOTE_BACKUP_RESTORE_PLAN.md`. The resulting restricted backup set must include approved database assets, migration history, ACL/RLS/function/trigger evidence, Auth inventory, Storage metadata and object bytes where present, platform configuration inventory, and a manifest.

For every artifact: record source, method, UTC timestamp, size and recovery classification; calculate SHA-256 and record the checksum; encrypt using the approved organizational method; store copies in separately recoverable approved locations; separate encryption/decryption keys from the backup; verify the authorized recovery custodian can retrieve and decrypt the archive; and retain access and transfer logs.

A hash demonstrates integrity against the recorded manifest. It does not prove completeness or successful restoration.

## 5. Restore rehearsal

A production restore must never target the live project during a rehearsal. Use an explicitly authorized disposable target, isolated from production routes and credentials.

Validate at minimum: target identity and PostgreSQL major version; per-table counts, constraints, sequences and referential integrity; application roles, grants, RLS policies, partition policies, functions, triggers and extensions; migration history differences without ledger spoofing; Auth user/identity recovery through a vendor-supported method; Storage bucket policies and every object byte/checksum; required Cloudflare bindings/configuration without exposing secret values; and application smoke tests plus positive/negative RBAC scenarios using synthetic or approved UAT accounts.

The recovery owner signs the evidence and records exclusions or limitations.

## 6. Incident recovery

1. Declare an incident and identify the incident commander and recovery authority.
2. Stop further destructive or write activity where safe and approved.
3. Preserve logs, audit evidence and the current state needed for investigation.
4. Select the last verified recovery point consistent with approved RPO/RTO.
5. Confirm target isolation, project identity and recovery approvals.
6. Execute the approved restore/clone procedure with the named operator and reviewer.
7. Verify database, Auth, Storage, configuration, security and application behavior separately.
8. Obtain recovery-owner sign-off before traffic is redirected or writes are enabled.
9. Record the data-loss window, reconciliation actions, communications and follow-up work.

Do not infer recovery permission from a passing CI fixture or an example command in a document.

## 7. Evidence and approval record

| Field | Required value |
|---|---|
| Approval/change ID | Written reference |
| Project reference and region | Independently verified |
| Operator / reviewer / recovery authority | Named owners |
| Backup timestamp / manifest | Restricted reference |
| Artifact checksums | Complete |
| Encryption and decryption verification | Evidence reference |
| RPO / RTO / cadence / retention | Approved values, not assumptions |
| Restore target and PostgreSQL version | Isolated and recorded |
| Database / Auth / Storage / platform checks | Separate results |
| Exceptions and residual risks | Documented |
| Final recovery status | DESIGNED / CREATED / RESTORED / VERIFIED |

Current status remains **DESIGNED** for the hosted project. Synthetic CI rehearsal is not a production backup or restore.
