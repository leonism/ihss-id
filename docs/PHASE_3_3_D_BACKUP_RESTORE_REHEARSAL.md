# Phase 3.3-D Backup and Restore Rehearsal

**Status:** Synthetic PostgreSQL 17 rehearsal implemented for CI. No production backup/export, hosted connection, Supabase clone, or remote restore was performed.

## Scope

The rehearsal tests a narrowly scoped recovery chain using disposable PostgreSQL containers and synthetic data: artifact creation, SHA-256 inventory, Ed25519 signature verification, source destruction, restore to a separate target, schema comparison, row/data fingerprint validation, negative cases, and cleanup.

It does not prove recovery of Supabase Auth, Storage object bytes, project settings, Edge Functions/secrets, Cloudflare, DNS, or production services.

## Safety controls

The runner requires explicit opt-in; rejects generic PostgreSQL environment variables and Docker host/context overrides; inspects the active Docker context; accepts only a local Unix socket; publishes no database port; and uses postgres:17.11-bookworm containers. Ephemeral keys and temporary artifacts stay outside the repository. Only synthetic rows and a synthetic no-login role are used.

## Rehearsal flow

1. Create artifact folders for all nine inventory categories.
2. Generate an ephemeral Ed25519 test key pair.
3. Start a source PostgreSQL 17 container and create a synthetic schema, index, role, grants, and deterministic rows.
4. Export a custom-format database archive and schema-only snapshot.
5. Create and sign the backup manifest, then verify the fingerprint and every artifact checksum.
6. Destroy the source container and assert it no longer exists.
7. Start a separate PostgreSQL 17 target, recreate the role, restore the archive, and apply grants.
8. Compare the restored schema-only dump, row count, and deterministic data fingerprint.
9. Introduce schema drift and a wrong row-count expectation and verify detection.
10. Reject wrong target ID, wrong PostgreSQL major, corrupted artifact checksum, and failed restore.
11. Emit a sanitized report and verify cleanup removes containers, keys, and temporary files.

## Negative cases

| Case | Evidence |
|---|---|
| Invalid manifest type/version | Node test |
| Missing artifact | Node test |
| Corrupted checksum | Node test and fixture |
| Extra/unmanifested file | Node test |
| Path traversal and unsafe filename | Node test |
| Symlink artifact | Node test |
| Wrong target ID | Node test and fixture |
| Wrong PostgreSQL major | Node test and fixture |
| Schema mismatch | Fixture injects an extra table and compares schema output |
| Row-count mismatch | Fixture rejects an intentionally incorrect expected count |
| Restore failure | Corrupted archive must fail pg_restore |
| Missing owner trust anchor | Authorization test confirms stop before psql |
| Cleanup failure | EXIT trap fails if a named fixture container remains |

## Commands

~~~bash
node --check scripts/phase-3-3-d-evidence.mjs
node --test scripts/test-phase-3-3-d-evidence.mjs
bash -n scripts/run-phase-3-3-b-clone-verification.sh
bash -n scripts/run-phase-3-3-b-clone-verification-internal.sh
bash -n scripts/test-phase-3-3-d-runner-authorization.sh
bash -n scripts/test-phase-3-3-d-recovery-fixture.sh
bash scripts/test-phase-3-3-d-runner-authorization.sh
~~~

Run the PostgreSQL fixture only on a host with Docker and a verified local Unix-socket context:

~~~bash
IHSS_RUN_PHASE_3_3_D_RECOVERY_FIXTURE=1 bash scripts/test-phase-3-3-d-recovery-fixture.sh
~~~

GitHub Actions executes the container rehearsal on its hosted runner. A host without Docker can run the Node/shell tests but cannot claim that the restore rehearsal passed locally.

## Production exit gate

A synthetic fixture proves only that its own archive, restore command, checksums, and assertions behave as tested. Before any live operation, the owner and data/security owners must approve exact source, target, region, scope, operator, window, encryption/destination, PII handling, Auth/Storage method, retention, rollback authority, and restore validation. A real owner trust key/fingerprint and operation-specific signed approval are mandatory.

Do not infer RPO, RTO, backup frequency, retention, or recovery SLA from this fixture. These remain explicit owner decisions.
