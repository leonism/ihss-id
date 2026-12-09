# Phase 3.3-C Clone Verification Runbook (Harness)

Status: harness/build-only. **No real clone created. No hosted SQL executed. No production access.**

## Purpose
Read-only verification of an explicitly approved disposable Supabase clone against Phase 3.3-B findings (F-01..F-14). Produces sanitized JSON+Markdown evidence.

## Hard rules
- Never target production ref `uitozuuuvypkqdnslsij`.
- Never run `db push`, `db reset --linked`, `migration repair`, or remote DDL/DML.
- Default and only execution path: read-only SQL transaction (`BEGIN READ ONLY`).
- No rollback-mutation probes in this phase.
- No credentials in logs/artifacts.

## Required inputs (future approved session only)

- IHSS_RUN_CLONE_VERIFICATION=1
- IHSS_EXPECTED_CLONE_PROJECT_REF=<approved 20-character lowercase alphanumeric ref>
- IHSS_CLONE_DATABASE_URL=postgresql://<user>@db.<ref>.supabase.co:5432/postgres?sslmode=verify-full&sslrootcert=<path> (no password)
- IHSS_CLONE_DB_PASSWORD_FILE=<chmod 0600 file containing password only>
- IHSS_CLONE_SSLROOTCERT=<trusted CA file path>
- IHSS_CLONE_APPROVAL_MANIFEST_FILE=<signed pre-operation approval JSON>
- IHSS_CLONE_APPROVAL_SIGNATURE_FILE=<detached approval signature JSON>
- IHSS_CLONE_PROVENANCE_FILE=<signed post-operation provenance JSON>
- IHSS_CLONE_PROVENANCE_SIGNATURE_FILE=<detached provenance signature JSON>
- IHSS_CLONE_TRUSTED_PUBLIC_KEY_FILE=<owner public key obtained out of band>
- IHSS_CLONE_TRUSTED_KEY_FINGERPRINT=<independently verified SHA-256 SPKI fingerprint>
- IHSS_CLONE_EXPECTED_REGION=<region independently checked from project metadata>
- IHSS_CLONE_VERIFICATION_MODE=baseline|remediated

The expected approval scope is fixed in the runner to clone:read-only-verify. It cannot be overridden with an environment variable. A fingerprint copied from the signature envelope is not an external trust anchor. Approval/provenance structure is documented in PHASE_3_3_D_APPROVAL_AND_PROVENANCE_SPEC.md.

## Runner

~~~bash
IHSS_RUN_CLONE_VERIFICATION=1 \
IHSS_EXPECTED_CLONE_PROJECT_REF=<approved-ref> \
IHSS_CLONE_DATABASE_URL='postgresql://postgres@db.<ref>.supabase.co:5432/postgres?sslmode=verify-full&sslrootcert=/path/ca.crt' \
IHSS_CLONE_DB_PASSWORD_FILE=/secure/path/pgpass-secret \
IHSS_CLONE_SSLROOTCERT=/secure/path/ca.crt \
IHSS_CLONE_APPROVAL_MANIFEST_FILE=/secure/approval.json \
IHSS_CLONE_APPROVAL_SIGNATURE_FILE=/secure/approval.sig.json \
IHSS_CLONE_PROVENANCE_FILE=/secure/provenance.json \
IHSS_CLONE_PROVENANCE_SIGNATURE_FILE=/secure/provenance.sig.json \
IHSS_CLONE_TRUSTED_PUBLIC_KEY_FILE=/secure/owner-public.pem \
IHSS_CLONE_TRUSTED_KEY_FINGERPRINT=<out-of-band-fingerprint> \
IHSS_CLONE_EXPECTED_REGION=<independently-verified-region> \
IHSS_CLONE_VERIFICATION_MODE=baseline \
bash scripts/run-phase-3-3-b-clone-verification.sh
~~~

Preflight verifies both Ed25519 signatures, the out-of-band trusted fingerprint, approval timestamps and scope, source and target refs, target region, and legacy provenance contract before the internal read-only runner is invoked. The internal runner retains host/ref, TLS verify-full, PostgreSQL 17, database identity, password-file permission, read-only transaction, and sanitized report checks.

## Evidence outputs
- `artifacts/phase-3-3-c/phase-3-3-c-verification-<timestamp>.json`
- `artifacts/phase-3-3-c/phase-3-3-c-verification-<timestamp>.md`

Report contains F-01..F-14 statuses (`PASS|FAIL|BASELINE_EXPOSURE|MANUAL_REQUIRED|NOT_APPLICABLE|NOT_VERIFIED`), summary, limitations. No secrets/PII/row contents.

## Local synthetic fixture (no hosted target)
```bash
bash scripts/test-clone-verification-runner.sh
IHSS_RUN_CLONE_VERIFICATION_FIXTURE=1 bash scripts/test-clone-verification-fixture.sh
```

## Limitations
- Project ref/host identity is technical; clone lineage requires owner-attested provenance.
- F-10 manual (hosted Auth setting). F-11 requires DBA/perf review. F-12 row-level correlation unresolved.
- Catalog inspection only; no behavioral mutation probes.
- No real clone created/accessed in this phase. Production backup/recovery remains Designed only. The separate Phase 3.3-D PostgreSQL 17 fixture is synthetic-only and does not validate a hosted project.


## Read-only evidence limitations

The remediated synthetic fixture intentionally keeps F-03, F-04, F-07, F-08, F-10, F-11, F-12 and F-13 unresolved where row-level behavior, complete catalog scope, function-body review, hosted Auth settings, DBA review, audit event correlation or view dependency checks are not established. Do not treat a synthetic report's partial metadata checks as production remediation evidence.


## Local TLS integration evidence

The disposable PostgreSQL 17 fixture starts with SSL enabled and a generated certificate whose SAN is the synthetic direct database hostname. It verifies all three outcomes through the actual `psql/libpq` client: trusted CA + matching hostname succeeds, untrusted CA fails, and a mismatched hostname fails. The test container does not publish a database port. These tests are local fixture evidence only; they do not validate an actual hosted Supabase certificate or clone.


## Temporary credential cleanup

The runner removes its private temporary directory through an EXIT handler. SIGINT and SIGTERM cause explicit non-zero exits, which invoke the same cleanup path. The source password and provenance manifest remain owner-managed and are never deleted.


## Phase 3.3-D signed evidence controls

The public runner requires an externally trusted owner public key and independently verified SHA-256 fingerprint. Its pre-operation approval must authorize exactly clone:read-only-verify. An approval for clone creation, backup export, restore, Auth/Storage change, project configuration, or deployment cannot be substituted. Post-operation provenance is signed separately and includes fields for both the cryptographic validator and the Phase 3.3-C structural validator.

Without the real owner key/fingerprint, the public runner stops before invoking psql. No ephemeral CI key is trusted for real use. Invoke the public runner path above so signature checks run first.
