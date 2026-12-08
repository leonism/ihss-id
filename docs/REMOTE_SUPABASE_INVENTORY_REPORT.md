# Remote Supabase Inventory Report

> **Status:** Not executed (no Supabase CLI/Docker/remote credentials/API access in this session). No remote project modified.
> **Target (confirmed):** Existing remote Supabase project. Project retained; app data disposable; region approved; no deletion/replacement.

## Known (from repo/docs only)

| Item | Value | Evidence |
|---|---|---|
| Project ref (documented) | `uitozuuuvypkqdnslsij` | `docs/` prior records |
| Reported region | `ap-northeast-1` (Tokyo) | prior docs; **actual config not verified this pass** |
| Reported migration history | 55 applied migrations | prior docs; not re-queried |
| Reported prototype tables | includes `distribution_logs`, `products` | prior docs; not re-queried |
| Canonical repo baseline | 14 migrations `20261207090000`–`20261207091300` | `supabase/migrations/` |

## Required inventory (must capture before any destructive action)

| Area | Command/source | Output artifact |
|---|---|---|
| Project identity/ref/region | Supabase dashboard/API/CLI `projects` | screenshot/JSON |
| Postgres version/extensions | `select version(); select * from pg_extension;` | SQL output |
| Schemas/tables/views/functions/triggers/types/sequences/policies | information_schema + pg_catalog queries (see runbook §3.1) | CSV/SQL dump |
| Migration history | `supabase_migrations.schema_migrations` | SQL export |
| Auth users/config | Dashboard/Auth admin API (count, providers, MFA, redirect URLs) | redacted inventory |
| Storage buckets/objects/policies | `storage.buckets`, `storage.objects`, policies | manifest |
| Edge Functions | dashboard/CLI function list | list |
| Realtime config/publication | `pg_publication*`, dashboard realtime settings | SQL/config |
| Roles/grants/exposed schemas | pg_roles/grants, API settings | redacted report |
| Secrets/env | dashboard config names only | names/checklist (no values) |

## Blocker

Remote inspection not performed: no authenticated Supabase access/tooling. This report cannot claim actual remote state.
