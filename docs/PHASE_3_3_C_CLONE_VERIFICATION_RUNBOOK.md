# Phase 3.3-C Clone Verification Runbook (Harness)

Status: harness/build-only. **No real clone created. No hosted SQL executed. No production access.**

## Purpose
Verify an explicitly approved disposable Supabase clone against Phase 3.3-B findings (F-01..F-14) with fail-closed target checks and sanitized evidence.

## Hard rules
- Never target production ref `uitozuuuvypkqdnslsij`.
- Never run `db push`, `db reset --linked`, `migration repair`, or remote DDL/DML.
- Rollback probes only in explicit `BEGIN...ROLLBACK` session on approved disposable clone.
- No credentials in logs/artifacts.

## Inputs (future approved session only)
- `IHSS_RUN_CLONE_VERIFICATION=1`
- `IHSS_EXPECTED_CLONE_PROJECT_REF=<approved 20-char ref>`
- `IHSS_CLONE_DATABASE_URL=<connection url for that ref only>` (not printed)
- `IHSS_CLONE_VERIFICATION_MODE=baseline|remediated`
- `IHSS_CLONE_ROLLBACK_PROBES=0|1` (default 0)

## Runner
```bash
IHSS_RUN_CLONE_VERIFICATION=1 \
IHSS_EXPECTED_CLONE_PROJECT_REF=<approved-ref> \
IHSS_CLONE_DATABASE_URL='postgresql://...' \
IHSS_CLONE_VERIFICATION_MODE=baseline \
bash scripts/run-phase-3-3-b-clone-verification.sh
```

Preflight refuses: missing opt-in/ref, production ref, host/ref mismatch, bad mode, malformed URL, missing psql, non-PG17, unexpected DB identity.

## Local synthetic fixture (no hosted target)
```bash
IHSS_RUN_CLONE_VERIFICATION_FIXTURE=1 bash scripts/test-clone-verification-fixture.sh
bash scripts/test-clone-verification-runner.sh
```

## Evidence
- SQL inventory/probes: `supabase/scripts/verify_phase_3_3_b_clone.sql`
- Runner: `scripts/run-phase-3-3-b-clone-verification.sh`
- Guards: `scripts/lib/clone-verification-guards.sh`
- Report output (sanitized): `artifacts/phase-3-3-c-clone-verification-<timestamp>.md/.json`

## Manual-required gates
- F-10 leaked-password protection (Supabase Auth dashboard/Management API evidence).
- Any real clone existence/identity/backup/restore evidence (owner-approved future session).
