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


## Phase 3.3-D signed approval and recovery additions

| Criterion | Implementation / evidence | Live-operation state |
|---|---|---|
| Ed25519 canonical signatures | Node built-in crypto, signed CLI and unit tests | Real trust anchor absent; MANUAL_REQUIRED |
| Trusted key fingerprint | SHA-256 SPKI fingerprint compared with external value | Owner/security out-of-band confirmation required |
| Pre-operation approval | Owner/operator, source/target/region, evidence ref, scope, expiry, recovery, privacy, rollback and retention | Real approval not supplied |
| Exact operation scope | Allowlist; read-only runner pinned to clone:read-only-verify | No elevated scope granted |
| Post-operation provenance | Signed refs, region evidence, backup digest, restore evidence and legacy aliases | No real clone provenance exists |
| Backup inventory | All nine categories, v1 manifest, asset sizes and SHA-256 | Production inventory NOT_VERIFIED |
| File/path safety | Reject sensitive fields/paths, traversal, symlinks and unmanifested files | Synthetic tests only |
| Wrong target / PostgreSQL major | Unit and container fixture tests | Synthetic only |
| Schema / row mismatch | Schema comparison, row count and data fingerprint | Synthetic only |
| Restore failure | Corrupted archive must fail pg_restore | Synthetic only |
| Cleanup | EXIT trap inspects/removes named containers and temporary files | CI fixture gate |
| Runner authorization | Both signatures and trusted key required before psql | No real trust anchor configured |
| Existing CI | Additive job; previous App, canonical DB, legacy DB and clone jobs retained | Exact PR-head CI required |

## Recovery statuses

PASS, FAIL, MANUAL_REQUIRED, NOT_VERIFIED, NOT_APPLICABLE.

Manifest category CREATED means only that an inventory file exists and is checksummed. It is not a service recovery result.

## Not claimed

- No production backup/export.
- No real Supabase clone or hosted database connection.
- No live restore or production security remediation.
- No Auth identity, password, session or MFA recovery.
- No Storage object byte export/restore.
- No project settings, Edge Function, secret, Cloudflare or DNS recovery.
- No approved RPO/RTO, cadence, retention SLA, or real owner signing key.
- No production deployment.

Phase acceptance is limited to offline/synthetic implementation after exact-head CI passes. OD-01/OD-14 remain open; OD-15/OD-16 track owner-key and recovery-objective decisions.


## Final merged harness verification

The TLS integration, clone runner guard, synthetic PostgreSQL 17 baseline/remediated fixture, report sanitization and read-only transaction checks passed in post-merge main CI run #48215447610. This accepts the harness only. It does not resolve findings whose evidence requires a real clone, approved owner trust anchor, DBA assessment or live behavioral authorization testing.
