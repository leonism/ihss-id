# Phase 4B-02: Equipment Registry Core

**Status:** Implemented on branch codex/phase-4b-02-equipment-registry; pending exact-head CI and review. This is a stacked change that depends on Phase 4B-01 PR #54.

## Delivered

- GET /equipment: caller-JWT/RLS directory with bounded pagination, search, facility/category/status filters and stable sorting.
- GET /equipment/{id}: scoped equipment detail plus a short recent-history summary. RLS-hidden and missing records use the same 404 response.
- POST /equipment: Platform Admin only, strict field allowlist, server-owned initial status, CSRF and durable idempotency key. Database audit trigger records creation.
- PATCH /equipment/{id}: Platform Admin only, strict editable-field allowlist and If-Match/updated_at compare-and-swap. Serial number, product code, facility assignment and lifecycle fields cannot be patched through this route.
- POST /equipment/{id}/status: Platform Admin only, ETag-guarded transition through a caller-JWT database RPC. The existing database lifecycle validator remains authoritative.
- GET /equipment/{id}/history: RLS-scoped, paginated append-only history.
- Bilingual equipment directory, create form, detail/editor, lifecycle status form and history UI.
- Status reference metadata is validated and persisted by the same transaction that changes status. Supported references must point to a record belonging to the equipment.
- pgTAP assertions cover initial status, valid and invalid transitions, immutable history creation, audit action, invalid references and role restrictions.

## Explicitly deferred

- P7 QR PNG generation and signed download URL. The private bucket and metadata policy exist, but no approved QR encoder/generation pipeline is currently integrated. The API contract must not claim this is implemented until generated-file integrity, idempotency, authorization and cleanup are covered.
- P8 bulk CSV/Excel import. It remains blocked on the job store and validation-report design.
- Facility reassignment. The current equipment PATCH contract intentionally does not permit it; future reassignment must be a separately audited, scope-checked workflow.

## Security and data rules

- Equipment reads use the authenticated caller JWT and RLS. Regular writes use the caller JWT and the active-Platform-Admin equipment_write policy. Column-level privileges restrict direct inserts to create fields and direct updates to metadata fields; lifecycle status can be changed only through the active-Platform-Admin transition RPC, which performs the compare-and-swap and trigger-backed history/audit write. The idempotency store is the only service-role operation used in create. The equipment read helper and write RLS policy independently require an active app account. Writes also require Platform Admin, including when an Auth JWT outlives app-account deactivation.
- Platform Admin is the only role with create, edit and manual lifecycle-transition permissions in v1. API checks and database RLS/RPC checks both enforce that boundary.
- New records always start PENDING_DELIVERY; client-supplied lifecycle, maintenance counters, ASPAK registration and QR object paths are rejected.
- Status history is written only by the database trigger. No API-side duplicate history or audit rows are inserted.
- ETags prevent stale updates. The lifecycle RPC checks the expected updated_at inside the same transaction as the status update.
- Existing test fixtures include synthetic UUIDs whose version bits are not RFC-versioned; validation accepts PostgreSQL UUID syntax rather than imposing a UUID version restriction.
- No seed data or remote environment is changed.

## Acceptance

The slice is accepted after all repository CI jobs pass on its exact final commit, including clean-room Supabase migrations, pgTAP and schema-contract verification. It remains dependent on PR #54 and must not be merged ahead of its base.
