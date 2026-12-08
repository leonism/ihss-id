# Remote vs Repository Schema Divergence Report

> **Status:** Partial/static. Remote side not re-inspected this pass. No remote project modified.

## Repository baseline (actual)

- 14 migrations: `20261207090000_enums.sql` ... `20261207091300_security_hardening.sql`
- 21 application tables expected (per ERD/readiness): regions, facilities, roles, users, user_jurisdictions, engineer_facility_assignments, equipment_categories, equipment, distributions, distribution_items, functional_tests, trainings, handovers, fault_tickets, ticket_messages, downtime_records, maintenance_schedules, notifications, audit_log, file_attachments, equipment_status_history.
- 16 enums.
- RLS helpers in `private`; RLS enabled on public tables; append-only audit/history; storage buckets 6.

## Remote (reported, unverified this pass)

- 55 applied migrations.
- Prototype tables reported: `distribution_logs`, `products` (others unknown).
- Project ref/region as previously documented.

## Divergence classification (required during inventory)

| Class | Action |
|---|---|
| Supabase-managed (`auth`,`storage`,`realtime`,`supabase_functions`,`extensions`,`vault`,`graphql*`, migration infra) | **Preserve.** Never blanket-drop. |
| Canonical IHSS app objects matching repo | Reconcile/replace via canonical migrations after manifest+approval. |
| Legacy prototype app objects (`distribution_logs`,`products`, unknowns) | Candidate for removal only after backup and manifest approval. |
| Repo objects missing remotely | Created by canonical migration apply. |
| Remote objects missing from repo but required | Must be classified before destructive action; do not assume removable. |
| Conflicting types/policies/triggers/functions | Resolve by explicit manifest; prefer clean app-schema rebuild inside preserved project. |

## Known conflicts/gaps (repo-side)

- OD-13: `DISTRIBUTION`/`UJI_FUNGSI` in metadata but no bucket mapping (design proposed, migration not applied).
- ADR 0009: `users.is_super_admin` absent.
- OD-11: no idempotency/export state table.
- Audit request_id/IP/UA not populated by trigger path.

## Blocker

Actual remote object diff cannot be produced without remote inspection. Run inventory SQL first.
