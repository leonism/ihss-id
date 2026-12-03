# ADR 0005: RLS Identity Propagation

- **Status:** Accepted (target baseline)
- **Date:** 2026-04-03

## Context
ERD/MIGRATION examples used `current_setting('app.*')` session variables. This is unsafe if any untrusted SQL client can set them. Supabase RLS should derive identity from verified JWT/auth context.

## Decision
- Canonical RLS identity source is verified Supabase JWT (`auth.uid()` / `auth.jwt()` claims).
- User role/facility/region are stored in trusted DB tables; policies may use helper functions/views that map `auth.uid()` to user profile. If claims are denormalized into JWT app metadata, they are treated as cache and validated against DB for sensitive operations.
- `SET app.*` session variables are not used by client-exposed queries. Any transitional server-only use must be in trusted service context and documented.
- Audit log writes use `auth.uid()` where available; background jobs use service role and set `actor_type='SYSTEM'`, `user_id NULL`.

## Consequences
- RLS policies in migrations must be rewritten from `app.*` examples to JWT/auth.uid()-based policies before production.
- Requires Supabase auth uid linkage in `users` table.
- Simplifies security model and aligns with Supabase best practices.
