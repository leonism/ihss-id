# ADR 0002: RBAC and RLS

- **Status:** Superseded by [ADR 0005](0005-rls-identity-propagation.md) for identity propagation. Role matrix and scope model remain in force.
- **Date:** 2026-12-03
- **Revised:** 2026-12-07

## Decision (as revised)

Enforce RBAC in the application layer and in Supabase Postgres RLS. Identity is derived from the verified Supabase JWT via `auth.uid()`. The original decision to set `app.user_id`, `app.role`, `app.facility_id`, and `app.region_id` session variables is withdrawn: it is vulnerable to client-set values and is no longer implemented.

Authorization uses the five fixed roles (`FACILITY_ADMIN`, `FIELD_ENGINEER`, `PLATFORM_ADMIN`, `DINAS_KESEHATAN`, `KEMENKES`) and helper functions defined in `supabase/migrations/20261207090900_rls_helpers.sql`.

## Consequences

- FE access is limited to active `engineer_facility_assignments`.
- Dinas Kesehatan scope comes from `user_jurisdictions` (province or kab/kota), not a single `users.region_id`.
- Audit-log read is limited to Platform Admin and Kemenkes.
- A user profile must exist and be active for any policy to pass.
- RLS coverage and identity propagation are regression-tested in `supabase/tests/database_contracts.test.sql`.
