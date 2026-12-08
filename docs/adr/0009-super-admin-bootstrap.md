# ADR 0009 — Super-Admin Model and Bootstrap

- **Status:** Accepted
- **Date:** 2026-12-08
- **Related:** ADR 0002, ADR 0004, ADR 0005

## Context

Some operations must be reserved for a single accountable account rather than every administrative user:

- creating or removing `PLATFORM_ADMIN` accounts,
- changing a user's role,
- reading the full audit log across tenants,
- changing system configuration.

The role model is fixed at five roles. Adding a sixth `SUPER_ADMIN` role would break the role contract, RLS helper predicates, seed data, and the permission matrix.

The system also needs a first administrator to exist before any administrator can log in. Hardcoded credentials, a committed password hash, or a public "create first admin" endpoint are all unacceptable.

## Decision

1. **No sixth role.** `PLATFORM_ADMIN` remains the administrative role.
2. **Super-admin is a protected subset of `PLATFORM_ADMIN`**, identified by `users.is_super_admin BOOLEAN NOT NULL DEFAULT false`. The flag is additive: a super-admin passes every `PLATFORM_ADMIN` policy and additionally passes privileged checks.
3. The flag is **not** self-service. RLS exposes it to read for the account itself and for super-admins. Only a super-admin can set it on another account. No account can clear its own flag.
4. The first super-admin is provisioned by an **offline bootstrap script** that runs with a service key supplied through the environment. Credentials are never in the repository, in a seed, or in the client bundle.
5. MFA is required for every `is_super_admin` account. Enforcement is an application login gate plus a Supabase Auth MFA enrollment requirement. Until MFA is enrolled, the account can authenticate but reaches only the MFA setup screen.

## Schema change

This decision requires a migration that adds `is_super_admin` to `users`, plus a guard that only a super-admin can change the flag. The migration is **not yet written**; it is the first schema change of the next implementation slice. Until it lands, the schema has no super-admin flag and the bootstrap script cannot set it.

Planned migration shape (expand-only, no data loss):

```sql
ALTER TABLE users ADD COLUMN is_super_admin BOOLEAN NOT NULL DEFAULT false;

-- Partial index keeps the privileged lookup cheap.
CREATE INDEX users_super_admin_idx ON users (id) WHERE is_super_admin;

-- Guard: only a super-admin may grant or revoke the flag; nobody may revoke their own.
CREATE OR REPLACE FUNCTION private.guard_super_admin_flag() ...
```

The guard function belongs in `private` with `SECURITY DEFINER` and an empty `search_path`, matching ADR 0005.

## Bootstrap procedure

Script: `scripts/bootstrap-super-admin.mjs`. It is idempotent and safe to re-run.

Inputs (environment only):

| Variable | Purpose |
|---|---|
| `SUPABASE_URL` | Project URL |
| `SUPABASE_SECRET_KEY` | Service-role/secret key; never committed |
| `BOOTSTRAP_EMAIL` | First administrator's email |
| `BOOTSTRAP_PASSWORD` | Initial password; must be rotated at first login |
| `BOOTSTRAP_USERNAME` | App login identifier |
| `BOOTSTRAP_FULL_NAME` | Display name |

Algorithm:

1. Fail closed unless `SUPABASE_URL` and `SUPABASE_SECRET_KEY` are present and the URL is not a production URL unless `BOOTSTRAP_ALLOW_PRODUCTION=true`.
2. Create the Auth user through the Auth Admin API with `email_confirm = true`. If the email already exists, resolve its id instead of creating a duplicate.
3. Upsert the `users` row by `auth_user_id`: role `PLATFORM_ADMIN`, `is_super_admin = true`, `is_first_login = true`, `is_active = true`.
4. Never log the password or the key. Print only the user id and email.
5. Re-running with the same email is a no-op; re-running with a different email creates a second super-admin only when `BOOTSTRAP_ALLOW_SECOND=true`.

The script must not be part of `supabase/seeds/seed.sql`. Local development uses the same script against the local stack, not a committed credential.

## Safeguards

| Risk | Control |
|---|---|
| Anyone can become admin | Script requires service key and explicit environment |
| Credential leak | No credentials in repo; password rotated at first login |
| Accidental production run | URL check and `BOOTSTRAP_ALLOW_PRODUCTION` gate |
| Two super-admins diverge | Re-run is idempotent by email |
| Self-escalation | RLS + guard trigger; only super-admin grants the flag |
| Lockout | At least one super-admin must remain; revoking the last one is rejected |
| Audit | Bootstrap writes `ROLE_ASSIGNED` and `SUPER_ADMIN_GRANTED`, `actor_type = SYSTEM` |

## Consequences

- The five-role contract holds.
- Privileged operations have a single, auditable gate.
- Cost: one schema migration and MFA enforcement before production.
- Risk: a compromised super-admin is a full-system compromise; MFA and audit review are mandatory controls, not optional hardening.

## Verification required

1. pgTAP: a non-super `PLATFORM_ADMIN` cannot set `is_super_admin`.
2. pgTAP: a super-admin cannot clear its own flag when it is the last one.
3. pgTAP: a `FACILITY_ADMIN` cannot read `is_super_admin` for another user.
4. Integration: bootstrap runs twice with the same email and produces one Auth user and one `users` row.
5. Manual: login without MFA reaches only the MFA setup screen.
