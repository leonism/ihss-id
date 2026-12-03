# ADR 0004: Auth Identity Mapping

- **Status:** Accepted (baseline, confirm before production)
- **Date:** 2026-04-03

## Context
PRD UX allows login with username/facility code. TECH_STACK/implementation target uses Supabase Auth as canonical identity provider. Supabase Auth natively supports email/password; facility-code login must not create a separate password store.

## Decision
- Supabase Auth is the only identity/password system.
- Each user has a provisioned Supabase Auth identity (email). Facility code/username is an application profile field in `users`.
- Login flow: user enters `identifier` (email or facility code/username) + password.
  - If identifier is email, call Supabase Auth sign-in directly.
  - If identifier is facility code/username, trusted Nitro server route resolves it to the user's provisioned email, then performs Supabase Auth sign-in; do not expose email enumeration to unauthenticated clients.
- First-login password change uses Supabase Auth password update/recovery flow.
- RBAC claims come from trusted user profile/role mapping; enforce in app middleware and RLS.

## Consequences
- Requires user provisioning workflow with email (real or managed alias) and facility/role assignment.
- Adds a small trusted server lookup endpoint; must be rate-limited and audited.
- Avoids custom auth and keeps RLS/JWT integration with Supabase.
