# ADR 0003: Audit Log

- **Status:** Accepted
- **Date:** 2026-12-03

## Decision
Use immutable `audit_log` with INSERT-only privileges for app role, RLS enabled, and triggers mapping TG_OP INSERT->CREATE.

## Consequences
- `audit_log.user_id` nullable for system/cron actions.
- No UPDATE/DELETE grants to app role.
