# Supabase Security Advisor Triage

**Scope:** isolated IHSS-ID staging project, reviewed 2026-12-26. This document records the security-linter findings and why they are or are not changed. It is not a production security acceptance.

## Mutable search-path warnings

Three immutable SQL helpers were flagged because their function-level search_path was not pinned:

- storage_bucket_type_ok(text, text)
- storage_entity_id(text)
- storage_entity_type(text)

Their bodies use only PostgreSQL built-ins, casts and operators; they do not resolve application tables or user-defined functions. Migration 20261226121247 pins each to an empty search_path. pgTAP verifies the configuration and canonical helper behavior.

## Authenticated SECURITY DEFINER RPC warnings

The advisor reports 22 public SECURITY DEFINER functions executable by authenticated users. These are intentional PostgREST RPC entry points called with the caller's JWT. They are not blanket service-role endpoints. The functions have a pinned empty search_path and perform server-side active-profile, role, facility/jurisdiction, state-transition, evidence-ownership or super-admin checks before changing or returning protected data.

Representative guards reviewed:

- User administration RPCs require an active PLATFORM_ADMIN and, for role assignment, current super-admin authority; they also reject self-change and require a reason plus optimistic-concurrency timestamp.
- Equipment lifecycle, distribution, handover, functional-test, training, ticket and PM RPCs validate active role and relevant facility scope, evidence registration/ownership, allowed state transitions and required metadata.
- Provisioning reconciliation reads require an active platform super-admin.
- Anonymous execution is revoked and is covered by the existing security invariant tests.

Revoking authenticated EXECUTE indiscriminately would break the caller-JWT workflow and is not a safe generic remediation. The warning remains visible as an intentional, reviewed RPC pattern. Each future SECURITY DEFINER RPC must include a corresponding authorization and negative pgTAP test.

## Remaining advisor findings

The following non-critical findings remain outside this focused migration and require separate, evidence-based triage before a release decision:

- 14 unindexed foreign keys
- 1 RLS init-plan warning
- 9 multiple-permissive-policy warnings
- 47 unused-index notices

Do not add indexes or rewrite policies in bulk based only on advisor counts. Each change requires query-plan or policy-equivalence evidence and regression tests. Unused indexes are not automatically safe to drop.

## Boundary

This triage concerns the isolated staging project only. No production database, DNS, secrets or live resources were changed. External penetration testing, owner sign-off and UAT remain separate release gates.
