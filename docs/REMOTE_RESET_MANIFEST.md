# Remote Reset Manifest (Draft)

> **Status:** Draft. No destructive remote action executed. Requires remote inventory + backup verification + explicit project-owner execution approval.

## Target

- Existing remote Supabase project (confirmed). Retain project. No deletion/replacement.
- App data disposable (confirmed). Region approved (confirmed); actual region must be verified.

## Preserve (must not drop/reset)

- Supabase project, project ref, API config, approved region, secrets/env config.
- Managed schemas/services: `auth`, `storage`, `realtime`, `supabase_functions`, `extensions`, `vault`, `graphql`, `graphql_public`, `supabase_migrations` (handle with repair plan, not blind drop).
- Auth provider config, JWT config, URL config.
- Storage bucket definitions (reconcile policies/config; objects disposable only per approved inventory).
- Required extensions.

## Intended destructive/reconcile scope (after approval)

| Object class | Candidate action | Precondition |
|---|---|---|
| Legacy prototype public tables (`distribution_logs`, `products`, others found by inventory) | Drop after backup | Inventory + backup verified + manifest approval |
| Conflicting app tables/types/functions/triggers/policies in `public`/`private` | Drop/recreate per canonical baseline | Same |
| Existing app data rows | Discard | Confirmed disposable |
| Auth users (app test/prototype) | Clear/recreate initial admin only per bootstrap procedure | Approved; backup/export done |
| Storage app objects | Clear after inventory/backup | Approved |
| Migration history rows | Reconcile via explicit repair plan only | Never hand-edit blindly |

## Do not do

- No `DROP SCHEMA auth/storage/realtime/vault/extensions/... CASCADE`
- No project deletion
- No secret/key exposure in logs
- No execution without verified backup

## Execution gate

Signed approval required for: manifest, backup verification, maintenance window, auth/storage clear scope, remote command execution.
