# Supabase Baseline

This directory contains the IHSS database baseline: 23 ordered SQL migrations, UAT seeds, pgTAP tests, and an enforceable schema-contract script.

**No migration in this repository has been executed against the hosted Supabase project in this phase.** Local execution happens only in GitHub Actions (`Database (Supabase clean-room)` job) and, where Docker is available, on a developer machine.

## Actual contents

| Path | Contents |
|---|---|
| `migrations/20261207090000_*` .. `20261207091300_*` | 14 baseline migrations: enums, regions/facilities, identity, equipment, distribution, commissioning, tickets/downtime/PM/notifications, files/history/assignments, audit, RLS helpers, RLS policies, triggers, storage buckets, security hardening |
| `migrations/20261207091400_*` | OD-13: `distribution-receipts` and `uji-fungsi-docs` buckets, bucket/entity mapping, attachment identity immutability trigger |
| `migrations/20261207091500_*` | ADR 0009: `users.is_super_admin`, `private.current_is_super_admin()`, `private.guard_super_admin_flag()` |
| `migrations/20261207091600_*` | ADR 0005: inactive profile cannot resolve an authorization identity |
| `migrations/20261208010000_*` .. `20261208015000_*` | Auth audit hardening: anonymous `LOGIN_FAILURE` audit exception, audit read scope, boolean-safe constraint fix, auth-only personal audit scope, full payload-shape constraint |
| `seeds/001`..`006` + `seed.sql` | UAT/reference seed files. Not authoritative national BPS data (OD-03). |
| `tests/*.test.sql` | 4 pgTAP files, 104 planned assertions: `database_contracts` 26, `security_authorization` 30, `audit_security` 42, `rls_scope` 6 |
| `scripts/verify_schema_contract.sql` | Enforceable contract: 21 tables, 16 enums, 8 buckets, 11 required functions, 8 required triggers, grants, RLS, policy predicates |
| `rollbacks/` | Empty. Rollback is forward-fix or restore, never ad-hoc SQL. |
| `config.toml` | Local Supabase CLI config: `project_id = "ihss"`, PostgreSQL 17, signup disabled, 10 MiB Storage limit |

## Canonical schema counts

| Object | Count | Source |
|---|---:|---|
| Migrations | 23 | `supabase/migrations/` |
| Public tables | 21 | schema contract |
| Enums | 16 | schema contract |
| Storage buckets | 8 | schema contract |
| Required functions | 11 | schema contract |
| Required triggers | 8 | schema contract |
| pgTAP assertions | 104 | `SELECT plan(n)` in 4 test files |

## Validate locally

```bash
supabase start
supabase db reset --yes
supabase db lint
supabase test db
psql "$DB_URL" -v ON_ERROR_STOP=1 -f supabase/seeds/seed.sql
psql "$DB_URL" -v ON_ERROR_STOP=1 -f supabase/seeds/seed.sql
psql "$DB_URL" -v ON_ERROR_STOP=1 -f supabase/scripts/verify_schema_contract.sql
```

The same sequence runs in the `Database (Supabase clean-room)` CI job and asserts PostgreSQL 17 before reset.

## Important limits

- No hosted reset, migration repair, or `db push` was executed. See [`docs/SUPABASE_RESET_RUNBOOK.md`](../docs/SUPABASE_RESET_RUNBOOK.md).
- The hosted project has historical migration divergence (OD-01). Do not treat a green local reset as permission to reset or push to it.
- 104 assertions are written. That is not proof of full RLS coverage; the negative-case matrix in [`docs/RLS_MATRIX.md`](../docs/RLS_MATRIX.md) remains the coverage target.
- Seeds are UAT fixtures. They are not authoritative national geography (OD-03).
- Storage bucket names, size limits, and MIME types are canonical in migrations; `.env.example` only mirrors the bucket names.
