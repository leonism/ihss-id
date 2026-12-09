# Phase 3.3-E Super-Admin Lifecycle and Role Authorization Guard

**Status:** Forward migration and regression tests are implemented on the Phase 3 hardening branch. Exact-head CI is the merge gate. No hosted project changes were made.

## Objective

Protect the final usable platform administrator and prevent direct Supabase table access from bypassing the application permission map. The users table permits scoped Platform Admin updates, so role assignment and lifecycle invariants must also be enforced in PostgreSQL.

## Canonical invariants

An eligible active super-admin is a user profile where is_super_admin=true, is_active=true, and the joined role is PLATFORM_ADMIN.

The database now enforces:
1. At least one eligible active super-admin must remain. The final active super-admin cannot lose the flag, be deactivated, or move out of the PLATFORM_ADMIN role.
2. A super-admin cannot revoke their own flag or deactivate their own account.
3. Eligibility-loss checks are serialized with a transaction-scoped PostgreSQL advisory lock before counting remaining active super-admins.
4. Direct role changes require an active super-admin actor. A user cannot change their own role.
5. Creating a PLATFORM_ADMIN profile requires a super-admin actor when the request has an end-user JWT.
6. is_super_admin=true is rejected for any role other than PLATFORM_ADMIN, including on profile insert.
7. A trusted non-JWT migration/bootstrap context remains supported. The existence of that path does not approve or execute a hosted bootstrap.

## Implementation

Migration: supabase/migrations/20261209010000_super_admin_lifecycle_guard.sql.

It replaces the protected super-admin update trigger function and hardens public.guard_user_role(). It does not change table shape or create a new role. The existing five-role model remains unchanged.

The trigger layer complements private.current_is_super_admin(), RLS on users, the server permission map and requireSuperAdmin helper, and the guarded project-pinned offline bootstrap script.

## Regression coverage

The supabase/tests/security_authorization.test.sql pgTAP suite declares 39 assertions. New cases cover:
- Ordinary Platform Admin cannot directly assign another user's role or change their own role.
- Ordinary Platform Admin cannot create a PLATFORM_ADMIN profile.
- is_super_admin=true cannot be assigned to a non-Platform-Admin profile.
- A super-admin can change another user's role and deactivate another super-admin when a survivor remains.
- Self-deactivation and self-revocation are denied.
- Final active super-admin deactivation and role demotion are denied.

These tests run against the disposable canonical PostgreSQL 17 clean-room environment in CI. They do not prove that the legacy hosted project has received the migration.

## Operational boundaries

- This is a new forward-only canonical migration. Do not edit or replay an already-applied historical migration.
- No direct SQL, Supabase Management API, remote migration, user provisioning or privilege change was performed against the existing project.
- A hosted super-admin bootstrap requires OD-14 approval and the Phase 3.3-D operational authorization gate.
- Green CI is not a substitute for an owner-approved production change, verified backup/restore, rollback authority or maintenance window.

## Acceptance

Phase 3.3-E is accepted for the repository when the exact PR-head run passes App typecheck/test/build, canonical clean-room reset/lint/pgTAP/seed idempotency/schema contract, legacy PostgreSQL 17 security tests, clone guards/fixture and Phase 3.3-D signed-evidence/synthetic restore tests.

Production acceptance remains blocked by OD-01/OD-14/OD-15/OD-16 and separate UAT and data-source decisions.
