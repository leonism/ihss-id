# Supabase Baseline

This directory contains the IHSS database baseline: 14 SQL migrations, UAT seeds, and pgTAP contract tests. **Nothing here has been executed against the remote Supabase project in this review.**

## Actual contents

| Path | Contents |
|---|---|
| `migrations/20261207090000_*` .. `20261207091300_*` | 14 baseline migrations (enums -> regions/facilities -> identity -> equipment -> distribution -> commissioning -> tickets/downtime/PM/notifications -> files/history/assignments -> audit -> RLS helpers -> RLS policies -> triggers -> storage buckets -> security hardening) |
| `seeds/001`..`006` + `seed.sql` | UAT/reference seed files. Do not treat as authoritative national BPS data (OD-03). |
| `tests/database_contracts.test.sql` | 1 pgTAP file, 22 assertions (`SELECT plan(22)`). |
| `config.toml` | Local Supabase CLI config (`project_id = "ihss"`, Postgres 15). |
| `rollbacks/` | Rollback notes/scripts (if present); validate before use. |

## Validate locally

```bash
supabase start
supabase db lint
supabase test db
```

## Important limits

- No remote reset/migration was executed. See `docs/SUPABASE_RESET_RUNBOOK.md`.
- 22 pgTAP assertions exist; 24 negative-test cases are listed in `docs/RLS_MATRIX.md` (some planned/unwritten). "Written assertions" is not "all cases covered" and not "passing in CI/remote".
- `users.is_super_admin` (ADR 0009) is not yet in the baseline migration; super-admin bootstrap is blocked.
- OD-13: `DISTRIBUTION`/`UJI_FUNGSI` file entity types exist in schema but no matching storage buckets exist yet; proposed fix documented, not applied.
- RLS/Storage policies must be revalidated after any schema change.
