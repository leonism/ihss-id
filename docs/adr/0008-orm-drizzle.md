# ADR 0008 — ORM and Data-Access Boundary

- **Status:** Accepted
- **Date:** 2026-12-08
- **Deciders:** Engineering
- **Supersedes:** none
- **Related:** ADR 0004, ADR 0005, ADR 0006

## Context

IHSS needs typed queries against a schema that is owned by timestamped Supabase SQL migrations and protected by row-level security (RLS). The application runs on Cloudflare Workers. Two candidate ORMs were evaluated: Prisma and Drizzle.

Constraints that decide the question:

1. **One migration owner.** Supabase CLI SQL is canonical. Policies, triggers, grants, `SECURITY DEFINER` functions, and Storage policies must stay reviewable SQL. A second migration engine would create drift and split ownership.
2. **RLS identity.** Supabase derives `auth.uid()` from the request JWT. A direct Postgres connection has no JWT unless the application sets local claims inside a transaction.
3. **Worker runtime.** Workers have no long-lived module-scope TCP pool. Direct database access needs Hyperdrive/Supavisor and a driver compatible with Workers.
4. **Cost of a wrong abstraction.** The data model has 21 tables, enums, generated audit rows, and trigger-enforced lifecycle gates. Query expressiveness matters more than a client API.

## Decision

**Use Drizzle ORM for typed schema definitions and server-side query building. Keep Supabase CLI SQL migrations as the only schema-migration mechanism.**

Prisma is rejected for this project:

| Criterion | Drizzle | Prisma |
|---|---|---|
| Migration ownership | Schema files can mirror SQL; SQL stays canonical | `prisma migrate` wants to own history; second system |
| SQL control | Direct SQL-like builder; raw SQL is first class | Abstraction hides policies/triggers; raw escape hatches |
| RLS-aware access | Works naturally behind the Supabase client or an explicit transaction wrapper | Same problem, more machinery |
| Workers | Small runtime; edge-compatible drivers | Engine/binary model adds deployment friction |
| Generated types | `drizzle-kit pull` from the migrated DB | `prisma db pull` from the migrated DB |
| Trigger/function support | Schema files ignore them; SQL remains the source | Same, with pressure to model them in Prisma |

## Access matrix

| Path | Mechanism | Identity | RLS |
|---|---|---|---|
| User request (read/write) | Supabase JS client with the user's access token | JWT | Enforced |
| Server-side typed query for user request | Supabase client + Drizzle query builder over the same HTTP/PostgREST path where supported | JWT | Enforced |
| Reporting and exports | Drizzle over direct Postgres via Hyperdrive/Supavisor, read-only role | Service scope | Bypassed; queries are aggregate and contain no per-user mutation |
| Background jobs | Drizzle over direct Postgres, service role | System actor | Bypassed; every job writes `actor_type = SYSTEM` audit rows |
| Schema changes | Supabase CLI timestamped SQL | — | — |

### Hard rules

1. A direct Postgres connection **must not** serve an ordinary user request in v1. If a future path needs it, it must open a transaction, run `SET LOCAL ROLE authenticated`, set `request.jwt.claims` from a verified token, execute, and commit; integration tests must prove RLS on that path first.
2. The service-role key is server-only, never in the client bundle, never in `wrangler.json` plain vars.
3. `drizzle-kit push` is forbidden against any shared environment.
4. No Prisma dependency, schema, or migration directory is added.

## Schema synchronization

- `supabase/migrations/*.sql` is canonical.
- Drizzle schema files live in `server/database/schema/` and are produced with `drizzle-kit pull` after a successful `supabase db reset`.
- CI runs a drift gate: regenerate into a temporary directory and fail when it differs from the committed schema. This gate is **not implemented yet**; it is part of the first data-backed feature, not of the current shell.
- Drizzle schema files never contain policies, triggers, or grants. Those live only in SQL.

## Consequences

- One migration owner; no dual history.
- Typed queries and SQL control in the same layer.
- Reporting can use a direct pooled connection without weakening user-path RLS.
- Cost: Drizzle types must be regenerated after each schema change; the drift gate must exist before teams depend on the types.
- Risk: a developer may be tempted to use the direct connection for user queries. The access matrix above and the review checklist forbid it.

## Verification required before first use

1. `drizzle-kit pull` produces schema files that compile.
2. A test proves a user-scoped query through the Supabase client returns only RLS-visible rows.
3. A test proves the reporting connection is read-only and cannot mutate.
4. CI fails on schema drift.
