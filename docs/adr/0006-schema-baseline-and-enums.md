# ADR 0006: Schema Baseline and Enum Separation

- **Status:** Accepted
- **Date:** 2026-12-07

## Context

The draft migrations were never applied to a shared environment and diverged from `ERD.md`. They reused `equipment_status` for distribution batches, created the audit trigger before `file_attachments` existed, and encoded lifecycle rules only in documentation.

## Decision

1. `ERD.md` is the canonical data contract. The migration baseline was rewritten to match it.
2. Each concept gets its own enum:
   - `equipment_status` — device lifecycle.
   - `distribution_status` (`ON_DELIVERY`, `SELESAI`) — shipment state.
   - `handover_status` (`PENDING`, `SELESAI`) — handover record state.
   - `training_status`, `pm_status`, `ticket_status`, `test_result`, `downtime_status` — their own domains.
3. Failed functional tests and training attempts are stored as rows, never overwritten. Lifecycle gates read the latest verified `LULUS` attempt.
4. Lifecycle transitions, audit capture, status history, ticket/downtime coupling, and PM successor creation are enforced by database triggers, not only by application code.
5. Migrations are Supabase CLI timestamped files. The baseline is `20261207090000` through `20261207091300`.

## Consequences

- A clean `supabase db reset` is the required validation.
- Adding an enum value requires a new migration.
- The application may not write `equipment.status` directly without satisfying the transition trigger.
- `audit_log` and `equipment_status_history` are append-only, enforced by privileges and a mutation-rejecting trigger.
