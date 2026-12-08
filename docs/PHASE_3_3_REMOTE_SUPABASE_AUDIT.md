# Phase 3.3: Live Supabase Readiness and Security Audit

**Audit date:** 2026-12-09  
**Method:** Read-only Supabase project inventory, migration listing, table/extension/advisor inspection, and SELECT-only PostgreSQL queries.  
**Target:** `ihss` (`uitozuuuvypkqdnslsij`)  
**Status:** **Not ready for production migration or deployment.**  
**Tracking:** [Issue #34](https://github.com/leonism/ihss-id/issues/34)

> No remote DDL, DML, Auth, Storage, project configuration, migration, or deployment action was performed.

## 1. Executive finding

The live Supabase project is healthy and running PostgreSQL 17.11, but it is still the legacy prototype schema, not the repository's canonical IHSS schema. The current canonical migration set must not be pushed to this project until a complete object-level reconciliation and verified backup/restore plan have been approved.

A critical Supabase advisor finding also identifies 24 monthly child partitions under `audit.logs` where RLS is disabled. Direct privilege checks currently show no `SELECT` or `INSERT` grants to `anon` or `authenticated` on those child partitions. That mitigates immediate Data API access through those roles, but the RLS gap remains a critical defense-in-depth issue.

## 2. Verified project inventory

| Item | Live value |
|---|---|
| Project ref | `uitozuuuvypkqdnslsij` |
| Project status | `ACTIVE_HEALTHY` |
| Region | `ap-northeast-1` |
| PostgreSQL | `17.11.0.003` |
| Remote migration records | 52 |
| Latest remote migration | `20260505144513` |
| Public tables | 28 |
| Canonical public table names present | 3 of 21 |
| Canonical public table names absent | 18 |
| Auth users | 22 |
| Storage buckets | 1 |
| Custom audit schema | Present |
| Audit child partitions | 24 |
| Edge Functions | 0 |

The canonical repository baseline has 23 migrations dated 2026-12-07/08 and defines 21 application tables. Only three canonical table names overlap the current remote public schema. The remote schema includes legacy tables such as `products`, `distribution_logs`, `test_logs`, `training_logs`, `handover_records`, `issue_reports`, `maintenance_logs`, and `system_settings`.

The 22 Auth users and existing Storage bucket are preservation-sensitive assets. Do not delete, replace, or recreate them as part of schema reconciliation.

## 3. Critical RLS finding: audit partitions

The parent `audit.logs` has RLS enabled and two authenticated SELECT policies. Its 24 monthly partitions, `audit.logs_2026_01` through `audit.logs_2027_12`, have RLS disabled and no child-level policies.

Independent SELECT-only privilege checks found:

- `anon` and `authenticated` have USAGE on schema `audit`.
- Neither role has direct SELECT or INSERT privileges on the 24 child partitions.
- The Supabase advisor nevertheless flags the child partitions as critical because RLS is disabled.

This distinction matters: the advisor finding must be surfaced, but the direct ACL inspection did not corroborate the advisor's statement that these partitions are currently fully exposed to anon/authenticated. API exposed-schema configuration still requires independent confirmation.

### Advisor SQL (not executed)

The following statements were supplied by the Supabase advisor. They are recorded for review only:

```sql
ALTER TABLE audit.logs_2026_01 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_02 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_03 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_04 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_05 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_06 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_07 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_08 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_09 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_10 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_11 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2026_12 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_01 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_02 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_03 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_04 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_05 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_06 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_07 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_08 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_09 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_10 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_11 ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit.logs_2027_12 ENABLE ROW LEVEL SECURITY;
```

**Do not execute this SQL without policy design and a tested change plan.** Enabling RLS without policies blocks normal access for roles that have grants. First decide whether child partitions should only be accessed through the parent table, whether direct child access should be prohibited, and which trusted service role (if any) requires explicit policy/grants. Test on a clone first.

## 4. Additional live security advisor findings

### 4.1 SECURITY DEFINER functions

Supabase reports nine SECURITY DEFINER functions executable by `anon` and `authenticated`. The database inspection shows a mixture of ordinary scalar helpers and trigger/event-trigger functions. Trigger and event-trigger functions cannot be invoked as ordinary RPCs, so the advisor list must be triaged rather than bulk-revoked.

The directly callable helper candidates include:

- `public.get_auth_facility_id()`
- `public.get_auth_role()`
- `public.get_auth_vendor_id()`
- `public.get_user_facility_id()`
- `public.set_audit_context(text,text)`

`set_audit_context` accepts caller-supplied IP and user-agent strings and writes transaction-local settings. Review any code path consuming those settings before deciding whether this function should be callable by untrusted roles. Do not assume the caller-supplied values are trustworthy audit metadata.

### 4.2 Mutable search paths

Nine functions are flagged for mutable `search_path`. Review each function's body, dependencies, and invoker/definer intent. Pin a safe search path and schema-qualify references where appropriate. Do not apply blanket replacements to trigger functions without regression tests.

### 4.3 Auth password protection

Supabase Auth leaked-password protection is disabled. Review and enable the feature through the approved Auth configuration process after considering sign-in and password-reset policy.

### 4.4 Verified policy and grant findings (Phase 3.3-B)

The earlier pass checked only the `audit` child partitions. A full ACL and policy read found additional live exposures. Details and proposed SQL are in the [security remediation plan](REMOTE_SECURITY_REMEDIATION_PLAN.md).

| ID | Finding | Severity | Evidence |
|---|---|---|---|
| F-01 | `anon` can read `public.system_settings` | High | Anon probe returned 1 row; policy `Anon read system settings` is `SELECT … USING true` |
| F-02 | `anon` can read `public.products` | Medium | Anon probe returned 106 rows; policy `Public Read Access Products` |
| F-03 | Any authenticated user can write the product catalog and reference tables | High | `ALL` policies for role `PUBLIC` with `auth.role() = 'authenticated'` on `products`, `product_categories`, `product_manufacturers`, `product_models` |
| F-04 | Any authenticated user can read all `public.audit_logs` | High | Permissive policy `Authenticated users can view audit logs` with `USING true` |
| F-05 | `anon` and `authenticated` hold full DML grants on all 28 public tables | Medium | Supabase default ACL; RLS is the only gate |
| F-09 | `anon` and `authenticated` have `USAGE` on schema `audit` | Low | `nspacl` |

Both public views (`v_audit_logs`, `v_dashboard_stats`) use `security_invoker=on`; they do not bypass RLS. `anon` cannot read `audit.logs` (`42501`), so the `audit` partition exposure remains defense-in-depth, not a current read path.

### 4.5 Corrected counts

The remote migration count is **52** (latest `20260505144513`), not 51. The canonical baseline is **23 migrations** (`20261207090000`–`20261208015000`), not 16. Verified inventory: 28 public tables, 2 public views, 12 public enums, 15 functions (10 `SECURITY DEFINER`), 34 triggers, 50 foreign keys (42 unindexed), 7 extensions, 1 publication, 22 Auth users, 1 private Storage bucket with 0 objects, 24 audit partitions, 1427 `audit.logs` rows (all in `logs_2026_05`), 3696 `public.audit_logs` rows.

### 4.6 Performance observations

The advisor also reports 24 audit partitions without primary keys, 42 unindexed foreign keys, and 106 unused indexes. These are observations, not automatic change instructions. Review partition-key uniqueness, workload, and index usage before changing them.

## 5. Application and deployment state

The repository now contains an application authentication foundation, including:

- Supabase SSR client and cookie/session utilities
- login, logout, refresh, session and current-user endpoints
- password recovery/reset and password-change flows
- MFA enrollment, status, and verification routes
- global auth middleware and protected pages
- RBAC/permission utilities
- CSRF/Origin protection
- request audit helpers and rate-limit integration
- Cloudflare Worker configuration and a separate Durable Object rate-limit Worker

The Cloudflare application config expects:

- service binding `IHSS_RATE_LIMITER` to Worker `ihss-rate-limiter`
- application secret `IHSS_RATE_LIMIT_HMAC_SECRET`
- Supabase server secret `SUPABASE_SECRET_KEY`
- separate Durable Object binding `LIMITERS` and migration `v1` on the rate-limit Worker

The Worker and Durable Object are not deployed or bound in the live Cloudflare environment as part of this audit. The app's production auth and recovery routes intentionally fail closed if the required rate-limit service binding or HMAC secret is missing.

## 6. Mandatory sequence before any remote migration

1. Confirm API exposed schemas and remote grants, especially for `audit`.
2. Complete a row-by-row remote migration and object reconciliation matrix.
3. Review the 24 audit partition RLS configuration and function execute grants.
4. Review mutable search paths and Auth leaked-password protection.
5. Produce a full backup set: database schema/data, migration history, Auth inventory/config, Storage bucket definitions and object manifest/content as required, extensions, custom schemas, functions, triggers, policies, and grants.
6. Restore the backup to an isolated project and verify it.
7. Agree a migration plan that preserves the 22 Auth users and all required data/assets.
8. Obtain explicit approval for the exact target, operations, backup evidence, maintenance window, and rollback plan.
9. Apply reviewed changes only after those gates pass.

## 7. Prohibited until explicit approval

- `supabase db push` to the live project
- `supabase db reset --linked`
- `supabase migration repair`
- Remote DDL/DML or data cleanup
- Enabling/disabling RLS or changing policies/grants
- Auth provider, user, MFA, or password policy changes
- Storage bucket or object changes
- Cloudflare deployment, Durable Object provisioning, service binding, secret, or DNS changes

## 8. Evidence and limitations

Evidence was obtained from the Supabase project inventory, migration listing, table listing, security advisor, extension listing, edge-function listing, branch listing, and SELECT-only SQL queries. The Phase 3.3-B pass added full `pg_catalog`/`information_schema` reads for tables, columns, constraints, indexes, enums, functions, triggers, policies, grants, roles, sequences, publications, extensions, partitions, Auth counts, and Storage definitions, plus `BEGIN; SET LOCAL ROLE anon; SELECT …; ROLLBACK;` probes. The API exposed-schema configuration was not independently verified through the management API. Auth leaked-password protection was not re-read in this pass; it remains the earlier dashboard observation. No application login or production request was exercised against the live project.

Related documents:

- [Object reconciliation matrix](REMOTE_OBJECT_RECONCILIATION.md)
- [Security remediation plan](REMOTE_SECURITY_REMEDIATION_PLAN.md)
- [Backup and restore plan](REMOTE_BACKUP_RESTORE_PLAN.md)
- [Migration reconciliation manifest](MIGRATION_RECONCILIATION_MANIFEST.md)
- [Remote backup and recovery report](REMOTE_BACKUP_RECOVERY_REPORT.md)
- [Production config reference](PRODUCTION_CONFIG_REFERENCE.md)
- [Cloudflare rate-limit runbook](CLOUDFLARE_RATE_LIMIT_RUNBOOK.md)
- [Issue #34](https://github.com/leonism/ihss-id/issues/34)
