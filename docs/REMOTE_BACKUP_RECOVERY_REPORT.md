# Remote Backup and Recovery Report

> **Status:** Not executed. No remote access/credentials used. No backup taken by this session.

## Required backup set (before any remote reset)

| Asset | Required | Verification |
|---|---|---|
| DB full dump (schema+data) | yes | checksum + restore test/list |
| Schema-only dump | yes | readable diff |
| `supabase_migrations.schema_migrations` export | yes | version list captured |
| Auth user inventory/config (no secrets) | yes | counts/providers recorded |
| Storage bucket definitions | yes | bucket list captured |
| Storage object manifest | yes | counts per bucket |
| Storage object content backup | yes if objects needed; else approved discard record | manifest/count signed off |
| Edge functions/config names | yes | inventory captured |
| Env/secret names (no values) | yes | checklist only |

## Recovery

- Restore target: separate recovery project or local Postgres/Supabase.
- Restore order: schema/extensions context -> data -> storage objects -> auth/config reconciliation.
- If backup verification fails: stop, no destructive action.

## Current blocker

No remote session; no backup artifacts. All items pending.
