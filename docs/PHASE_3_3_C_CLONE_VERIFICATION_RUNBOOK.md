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
- `IHSS_RUN_CLONE_VERIFICATION=1`
- `IHSS_EXPECTED_CLONE_PROJECT_REF=<approved 20-char lowercase alnum ref>`
- `IHSS_CLONE_DATABASE_URL=postgresql://<user>@db.<ref>.supabase.co:5432/postgres?sslmode=verify-full&sslrootcert=<path>` (no password)
- `IHSS_CLONE_DB_PASSWORD_FILE=<chmod 0600 file containing password only>`
- `IHSS_CLONE_SSLROOTCERT=<trusted CA file path>`
- `IHSS_CLONE_PROVENANCE_FILE=<owner-attested provenance manifest path>`
- `IHSS_CLONE_VERIFICATION_MODE=baseline|remediated`

## Runner
```bash
IHSS_RUN_CLONE_VERIFICATION=1 \
IHSS_EXPECTED_CLONE_PROJECT_REF=<approved-ref> \
IHSS_CLONE_DATABASE_URL='postgresql://postgres@db.<ref>.supabase.co:5432/postgres?sslmode=verify-full&sslrootcert=/path/ca.crt' \
IHSS_CLONE_DB_PASSWORD_FILE=/path/pgpass-secret \
IHSS_CLONE_SSLROOTCERT=/path/ca.crt \
IHSS_CLONE_PROVENANCE_FILE=/path/provenance.json \
IHSS_CLONE_VERIFICATION_MODE=baseline \
bash scripts/run-phase-3-3-b-clone-verification.sh
```

Preflight refuses: missing opt-in/ref/provenance/password/CA, production ref, invalid ref, host/ref mismatch, pooler/ambiguous host, URL password, non-verify-full TLS, missing sslrootcert, bad mode, generic PG env vars, bad password-file perms, non-PG17, unexpected DB identity, connect failure.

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
- No real clone created/accessed in this phase. Backup/recovery remains Designed only.


## Read-only evidence limitations

The remediated synthetic fixture intentionally keeps F-03, F-04, F-07, F-08, F-10, F-11, F-12 and F-13 unresolved where row-level behavior, complete catalog scope, function-body review, hosted Auth settings, DBA review, audit event correlation or view dependency checks are not established. Do not treat a synthetic report's partial metadata checks as production remediation evidence.


## Local TLS integration evidence

The disposable PostgreSQL 17 fixture starts with SSL enabled and a generated certificate whose SAN is the synthetic direct database hostname. It verifies all three outcomes through the actual `psql/libpq` client: trusted CA + matching hostname succeeds, untrusted CA fails, and a mismatched hostname fails. The test container does not publish a database port. These tests are local fixture evidence only; they do not validate an actual hosted Supabase certificate or clone.


## Temporary credential cleanup

The runner removes its private temporary directory through an EXIT handler. SIGINT and SIGTERM cause explicit non-zero exits, which invoke the same cleanup path. The source password and provenance manifest remain owner-managed and are never deleted.
