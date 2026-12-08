# Local Database Validation Report

> **Status:** Blocked. No local Supabase execution.

## Environment

- Node v22.23.5 / npm 10.5.0: present.
- `supabase` CLI: not installed.
- Docker: not installed.
- `psql` (ServBay) 17.9: present, but not a clean disposable Supabase stack.

## Execution results

| Step | Result |
|---|---|
| `supabase start` | not run locally (missing CLI+Docker). CI workflow updated to run on hosted runner. |
| `supabase db reset` | not run locally. CI workflow configured. |
| `supabase db lint` | not run locally. CI workflow configured. |
| `supabase test db` | not run locally. CI workflow configured. |
| Migration/enum/table/trigger/RLS runtime verification | not run locally. CI schema-contract step added. |
| Seed run + idempotency (2x) | not run locally. CI runs seed.sql two extra times after reset. |
| Storage runtime policy test | not run. |

## Static evidence

- 14 migration files present.
- 1 pgTAP file, 22 assertions, 0 executed.
- Seed files 001-006 use `ON CONFLICT DO NOTHING` (idempotent pattern, unproven by run).

## Next runnable command set (when tooling available)

```bash
supabase start
supabase db reset
supabase db lint
supabase test db
# run seed flow twice; compare counts
```
