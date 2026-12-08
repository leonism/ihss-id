# Remote vs Repository Schema Divergence Report

> **Freshness (2026-12-08):** Remote observations below are historical (last inspected earlier; 51 remote migration records / 28 public tables observed then). No new remote inspection or destructive action performed in this session. Reinspect remote before reset planning execution.

> **Status:** Updated with owner-provided remote snapshot. No live re-inspection in this session. No remote project modified.

## Repository baseline (actual)

- 14 migrations: `20261207090000_enums.sql` ... `20261207091300_security_hardening.sql`
- 21 application tables expected.
- 16 enums.
- RLS helpers in `private`; RLS enabled on public tables; append-only audit/history; 6 storage buckets.

## Remote (observed snapshot)

- Project `ihss` (`uitozuuuvypkqdnslsij`), `ACTIVE_HEALTHY`, `ap-northeast-1`, PostgreSQL `17.11.0.003`.
- 51 applied migrations.
- 28 public application tables.
- 22 Auth users, 1 storage bucket, 0 storage objects.
- Legacy objects reported: `distribution_logs`, `products`, `product_categories`, `product_manufacturers`, `product_models`, `facilities`, `users`, `maintenance_logs`, `audit_logs`, `system_settings`, `handover_records`, `issue_reports`.
- `audit` schema with partitioned `logs` table + monthly partitions.

## Divergence

| Area | Remote | Repo | Action |
|---|---:|---:|---|
| Migrations | 51 | 14 | Reconcile history explicitly; do not blindly reset/repair. |
| Public tables | 28 | 21 | Object-level manifest required; classify legacy vs managed vs app. |
| DB version | PG17 | config was PG15, now set to PG17 | CI must validate PG17. |
| Auth users | 22 | none committed | Disposable per owner decision; bootstrap plan required before deletion. |
| Storage | 1 bucket, 0 objects | 6 buckets expected | Reconcile buckets/policies; preserve infra. |

## Required resolution

- Live object inventory and ownership classification.
- Migration-history reconciliation plan (no `db reset --linked`, no blind `schema_migrations` edits).
- Explicit reset manifest approval before any destructive remote action.
