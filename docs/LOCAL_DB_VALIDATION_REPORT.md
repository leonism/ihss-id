# Local / CI Database Validation Report

> **Status:** Not executed in this session (no local Docker/Supabase CLI). CI workflow updated for PG17 clean-room validation.

## Environment (this session)

- Node v22.23.5 / npm 10.5.0: present.
- `supabase` CLI: not installed locally.
- Docker: not installed locally.
- GitHub API: unauthenticated rate-limited during this session; new CI run not polled.

## CI workflow (current repo state)

`.github/workflows/ci.yml` performs on GitHub-hosted Ubuntu runner:
1. npm ci / typecheck / unit test / build
2. Supabase CLI setup (`SUPABASE_CLI_VERSION=2.62.10`)
3. `supabase start --debug`
4. Capture DB URL + assert PostgreSQL 17 (`server_version` must start with `17.`)
5. `supabase db reset --yes` (migrations + configured seeds)
6. `supabase db lint`
7. `supabase test db` (pgTAP: `database_contracts.test.sql` plan 26, `security_authorization.test.sql` plan 22)
8. Seed idempotency: run `supabase/seeds/seed.sql` twice more with `ON_ERROR_STOP=1`
9. Enforceable schema contract: `psql -f supabase/scripts/verify_schema_contract.sql`
10. `supabase stop` (always)

## Local execution results (this session)

| Step | Result |
|---|---|
| `supabase start` | not run locally |
| `supabase db reset` | not run locally |
| `supabase db lint` | not run locally |
| `supabase test db` | not run locally |
| Seed idempotency rerun | not run locally |
| Enforceable schema contract script | not run locally |
| Storage runtime policy test | not run locally |

## Static evidence (this session)

- 16 migration files present (`20261207090000`–`20261207091500`).
- 2 pgTAP files, 48 assertions total, 0 executed this session.
- `supabase/config.toml` sets `db.major_version = 17`.
- Schema contract script added: `supabase/scripts/verify_schema_contract.sql`.
- Previous green DB CI claimed as run #20 before this pass; changes after that require a new green run.

## Required next evidence

- CI run URL + commit SHA showing PG17, reset, lint, pgTAP (26+22), seed rerun, schema contract PASS.
