# Remote vs Repository Schema Divergence Report

> **Freshness (2026-12-09):** Re-verified read-only in Phase 3.3-B. Remote: **52** migration records, 28 public tables, 2 views, 12 enums, 15 functions, 35 triggers, 22 Auth users, 1 private bucket with 0 objects, `audit.logs` with 24 children. No destructive action performed. See [object reconciliation](REMOTE_OBJECT_RECONCILIATION.md).

> **Status:** Owner-provided snapshot plus Phase 3.3-B read-only verification. No remote project modified.

## Repository baseline (actual)

- 23 migrations: `20261207090000_enums.sql` ... `20261208015000_audit_login_failure_payload_shape.sql`
- 21 application tables expected.
- 16 enums.
- RLS helpers in `private`; RLS enabled on public tables; append-only audit/history; 8 storage buckets.

## Remote (verified snapshot)

- Project `ihss` (`uitozuuuvypkqdnslsij`), `ACTIVE_HEALTHY`, `ap-northeast-1`, PostgreSQL `17.11.0.003`.
- 52 applied migrations (latest `20260505144513`).
- 28 public application tables.
- 22 Auth users, 1 storage bucket, 0 storage objects.
- Legacy objects reported: `distribution_logs`, `products`, `product_categories`, `product_manufacturers`, `product_models`, `facilities`, `users`, `maintenance_logs`, `audit_logs`, `system_settings`, `handover_records`, `issue_reports`.
- `audit` schema with partitioned `logs` table + monthly partitions.

## Divergence

| Area | Remote | Repo | Action |
|---|---:|---:|---|
| Migrations | 52 | 23 | Reconcile history explicitly; do not blindly reset/repair. |
| Public tables | 28 | 21 | Object-level manifest required; classify legacy vs managed vs app. |
| DB version | PG17 | PG17 | CI validates PG17. |
| Auth users | 22 | none committed | Disposable per owner decision; bootstrap plan required before deletion. |
| Storage | 1 bucket, 0 objects | 8 buckets expected | Reconcile buckets/policies; preserve infra. |

## Required resolution

- Live object inventory and ownership classification.
- Migration-history reconciliation plan (no `db reset --linked`, no blind `schema_migrations` edits).
- Explicit reset manifest approval before any destructive remote action.
