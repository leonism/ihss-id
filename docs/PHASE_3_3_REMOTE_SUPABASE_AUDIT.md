# Phase 3.3: Live Supabase Readiness and Security Audit

**Audit date:** 2026-12-09  
**Method:** Read-only Supabase project inventory, migration listing, table/extension/advisor inspection, and SELECT-only PostgreSQL queries.  
**Target:** `ihss` (`uitozuuuvypkqdnslsij`)  
**Status:** **Not ready for production migration or deployment.** This is the first-pass Phase 3.3 audit report. Its earlier migration and canonical-schema counts have been superseded by the Phase 3.3-B read-only reconciliation below and in the companion documents.  
**Tracking:** [Issue #34](https://github.com/leonism/ihss-id/issues/34)

> No remote DDL, DML, Auth, Storage, project configuration, migration, or deployment action was performed.
>
> **Current source of truth:** [Phase 3.3-B security remediation design](PHASE_3_3_B_SECURITY_REMEDIATION_DESIGN.md), [object reconciliation](REMOTE_OBJECT_RECONCILIATION.md), [security traceability](PHASE_3_3_B_SECURITY_TRACEABILITY.md), and [backup/recovery plan](REMOTE_BACKUP_RESTORE_PLAN.md).

## 1. Executive finding

The live Supabase project is healthy and running PostgreSQL 17.11, but it is still a legacy prototype schema, not the repository's canonical IHSS schema. The later Phase 3.3-B reconciliation recorded 52 remote migration records and 23 canonical repository migrations (rather than the initial 51 / 16 snapshot recorded in this first-pass audit). The current canonical migration set must not be pushed to this project until a complete object-level reconciliation and verified backup/restore plan have been approved.

A critical Supabase advisor finding also identifies 24 monthly child partitions under `audit.logs` where RLS is disabled. Direct privilege checks currently show no `SELECT` or `INSERT` grants to `anon` or `authenticated` on those child partitions. That mitigates immediate Data API access through those roles, but the RLS gap remains a critical defense-in-depth issue.

## 2. Verified project inventory

| Item | Live value |
|---|---|
| Project ref | `uitozuuuvypkqdnslsij` |
| Project status | `ACTIVE_HEALTHY` |
| Region | `ap-northeast-1` |
| PostgreSQL | `17.11.0.003` |
| Remote migration records | **52** (latest `20260505144513`) |
| Latest remote migration | `20260505144513` |
| Public tables / views | **28 / 2** |
| Canonical public table names present | 3 of 21 |
| Canonical public table names absent | 18 |
| Public rows | **13,241** (reconciled later snapshot) |
| Audit stores | `audit.logs`: **1,427**; `public.audit_logs`: **3,696** (distinct stores) |
| Audit child partitions | **24** (`2026_01`–`2027_12`) |
| Public + audit functions | **15** (10 `SECURITY DEFINER`) |
| Non-internal public table triggers | **35** (event triggers tracked separately) |
| Foreign keys | **50** (42 without a covering index) |
| Auth users | 22 |
| Storage buckets | 1 |
| Custom audit schema | Present |
| Audit child partitions | 24 |
| Edge Functions | 0 |

The initial audit recorded 16 canonical migrations. The consolidated Phase 3.3-B inventory now records **23 canonical migrations** (`20261207090000` through `20261208015000`) and 21 application tables. Only three canonical table names overlap the current remote public schema. The remote schema includes legacy tables such as `products`, `distribution_logs`, `test_logs`, `training_logs`, `handover_records`, `issue_reports`, `maintenance_logs`, and `system_settings`.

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

The initial advisor result flagged nine functions with executable grants for `anon` and/or `authenticated`. The later complete catalog inventory records 15 public/audit functions, 10 of them `SECURITY DEFINER`. These are different counts: the total `SECURITY DEFINER` inventory is not the same as the subset exposed to a particular role. Inspect each function signature, ACL, and caller path individually. Do not bulk-revoke helpers used by RLS policies.

The directly callable helper candidates identified in the initial review include:

- `public.get_auth_facility_id()`
- `public.get_auth_role()`
- `public.get_auth_vendor_id()`
- `public.get_user_facility_id()`
- `public.set_audit_context(text,text)`

`set_audit_context` accepts caller-supplied IP and user-agent strings and writes transaction-local settings. Review any code path consuming those settings before deciding whether this function should be callable by untrusted roles. Do not assume the caller-supplied values are trustworthy audit metadata.

### 4.2 Mutable search paths

Nine functions are flagged for mutable `search_path`. Review each function's body, dependencies, and invoker/definer intent. Pin a safe search path and schema-qualify references where appropriate. Do not apply blanket replacements to trigger functions without regression tests.

### 4.3 Auth password protection

The earlier Auth dashboard snapshot reported leaked-password protection disabled. The later SQL-only reconciliation did not re-check this hosted Auth setting. Treat its present value as **unverified** until checked in the Dashboard/Management API, then change it only through an approved Auth configuration process.

### 4.4 Performance observations

The earlier advisor snapshot reported 24 audit partitions without primary keys, 42 unindexed foreign keys, and 106 unused indexes. The later reconciliation confirmed 50 foreign keys, 42 without a covering index. These are observations, not automatic change instructions. Review partition-key uniqueness, workload, and index usage before changing them.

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
5. Create the approved backup set using supported methods: application-owned schema/data, catalog and migration inventory, separate Auth recovery evidence/path, Storage bucket metadata and object bytes, extensions, functions, triggers, policies, and grants. Do not treat raw managed-schema dumps or Auth CSV inventory as restorable backups.
6. Restore the supported backup to an isolated project/clone and verify it. The current backup plan remains designed only; no backup or restore rehearsal has been completed.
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

Evidence was obtained from the Supabase project inventory, migration listing, table listing, security advisor, extension listing, edge-function listing, branch listing, and SELECT-only SQL queries. The API exposed-schema configuration was not independently verified through the management API. No application login or production request was exercised against the live project. The current object-level inventory, trigger-count reconciliation, and F-01 through F-14 traceability are maintained in the Phase 3.3-B companion documents; prefer those for current counts and execution gates.

Related documents:

- [Migration reconciliation manifest](MIGRATION_RECONCILIATION_MANIFEST.md)
- [Remote backup and recovery report](REMOTE_BACKUP_RECOVERY_REPORT.md)
- [Production config reference](PRODUCTION_CONFIG_REFERENCE.md)
- [Cloudflare rate-limit runbook](CLOUDFLARE_RATE_LIMIT_RUNBOOK.md)
- [Issue #34](https://github.com/leonism/ihss-id/issues/34)
