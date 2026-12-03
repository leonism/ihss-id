# ADR 0002: RBAC and RLS

- **Status:** Accepted
- **Date:** 2026-12-03

## Decision
Enforce RBAC at app layer and Supabase Postgres RLS. Session variables (`app.user_id`, `app.role`, `app.facility_id`, `app.region_id`) must be set from verified server-side identity; do not trust client-set SQL session vars.

## Consequences
- FE access limited to `engineer_facility_assignments`.
- DK scope derived from `users.region_id`.
- Audit log read limited to Platform Admin/Kemenkes by default.
