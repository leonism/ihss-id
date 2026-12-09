# Phase 3.3-C Acceptance Matrix

| Criterion | Status | Evidence |
|---|---|---|
| Clone runner fail-closed + identity-verified | Implemented (synthetic/local tests; no real clone) | `scripts/run-phase-3-3-b-clone-verification.sh`, `scripts/lib/clone-verification-guards.sh`, `scripts/test-clone-verification-runner.sh` |
| Valid alnum ref accepted; production ref rejected | Pass (guard tests) | `scripts/test-clone-verification-runner.sh` |
| TLS verify-full + sslrootcert required; verify-ca/require rejected | Pass (guard tests) | guard tests; runner enforces sslmode verify-full + root cert file |
| No URL password / no secrets in args | Pass (guard tests + runner design) | URL password rejected; pgpass temp file 0600; `--no-password` |
| Generic PG env rejected | Pass (guard tests) | rejects PGHOST/PGPASSWORD/PGSERVICE/etc. |
| Read-only SQL transaction | Implemented | `supabase/scripts/verify_phase_3_3_b_clone.sql` uses `BEGIN READ ONLY` |
| F-01..F-14 structured probe evaluation | Implemented catalog probes; several findings intentionally remain unverified | SQL evidence + renderer; read-only metadata is not behavioral authorization proof |
| Baseline/remediated modes distinct | Pass (synthetic fixture) | `scripts/test-clone-verification-fixture.sh` (Docker PG17) |
| JSON + Markdown reports from same evidence | Pass (synthetic fixture) | renderer outputs both |
| Missing evidence/manual cannot be PASS | Pass (renderer rules) | F-10 MANUAL_REQUIRED, F-11 NOT_VERIFIED |
| Synthetic fixture covers baseline+remediated | Pass in CI (disposable PG17) | workflow job `Clone verification synthetic fixture` |
| F-10 manual until real config evidence | MANUAL_REQUIRED | report/runbook |
| F-11 no automatic index changes | Read-only only | SQL/report/docs |
| No real clone/prod operation performed | True | no hosted commands executed |
| Existing CI jobs intact | Preserved | workflow keeps App/Database/Legacy jobs |

## Not claimed
- Actual clone created/connected/verified: **no**.
- Backup created/restored/verified: **no** (Designed only).
- Production remediation: **no**.
- F-10 verified: **no** (manual).
- F-12 row-level correlation: **no**.


## Evidence limitations and correctness rules

- F-04 requires the authenticated SELECT grant and a scoped administrator policy shape. The evaluator does not execute JWT-based positive/negative row reads, so that behavior remains a manual verification item.
- F-08 accepts only an explicit `search_path=pg_catalog` setting for this automated check. A non-empty search path is not sufficient.
- F-12 remains `NOT_VERIFIED` in both modes until row-level correlation is supplied.
- An exact-head CI run must pass before any acceptance status is changed to complete.


## Findings intentionally unresolved by read-only evidence

F-03, F-04, F-07, F-08, F-10, F-11, F-12 and F-13 must not be reported as fully remediated based only on catalog inspection. The synthetic remediated scenario expects these items to remain `NOT_VERIFIED` or `MANUAL_REQUIRED`, while confirming that the available ACL/RLS and view metadata is collected.


The fixture's TLS integration uses a generated synthetic CA and certificate, a container-internal hostname mapping, and no published database port. Its results validate libpq behavior only for the disposable local fixture.


F-06 now checks both `audit.logs` and every discovered child partition. Missing parent or partition evidence is `NOT_VERIFIED`, not a passing result. F-08 function signatures are matched by canonical argument types rather than names embedded in PostgreSQL's display string.


F-05 remains `NOT_VERIFIED` in remediated mode until an owner-approved effective privilege matrix is available. The harness inventories relation, sequence, schema, routine, database and default ACLs, but it does not invent the intended access matrix.
F-11 now includes foreign-key leading-index coverage, index validity/usage and partition-key metadata. DBA/performance sign-off remains required.


- Temporary credential and connection files are removed by an EXIT cleanup trap. INT and TERM handlers exit with signal-specific codes so the EXIT cleanup executes once.
- F-14 requires a scoped parent SELECT policy in remediated mode. Absence of all policies is not accepted as remediation evidence.
