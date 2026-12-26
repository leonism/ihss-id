# Phase 5 Implementation Plan

**Programme:** Production Readiness, Operational Resilience and Controlled Rollout  
**Status:** Planning baseline; repository-only implementation proceeds in isolated branches and disposable CI. This plan does not authorize a live Supabase operation, Cloudflare deployment, secret change, DNS change, production data export, or user-facing rollout.

## 1. Purpose

Phase 5 converts the application and its operational workflows into a system that can be released, monitored, recovered, supported, and rolled out under explicit governance.

It is an engineering and operational programme, not a claim that the product's Phase 1–4 roadmap is complete. Phase 4 business modules remain prerequisites for production acceptance. Phase 5 can build and verify independent release controls, runbooks, test harnesses, environment contracts, and synthetic recovery evidence while those modules continue.

## 1.1 Current repository implementation status (2026-12-26)

**Repository foundations merged; main CI green.**

- **5A-01 to 5B-01:** merged in PR #45. The manual production workflow is shell-safe, least-privilege and remains a deliberate no-op. Deployment and backup/restore runbooks are published. `GET /api/ready` checks configuration presence without probing dependency reachability.
- **5C-01 to 5G-01:** merged in PR #46. The repository now includes allowlisted structured logging, incident-response procedures, security assurance, performance/resilience validation and UAT/pilot acceptance templates.
- **PR #45 verification:** all six exact-head CI jobs passed in [run #48226467639](https://github.com/leonism/ihss-id/actions/runs/48226467639). Merge commit: `61402cce45a5b8988fc945747a9768a0cff8438b`.
- **PR #46 verification:** all six exact-head CI jobs passed in [run #48227665440](https://github.com/leonism/ihss-id/actions/runs/48227665440). Merge commit: `c42232efa5a561a09ce5602be6789cd8c8c4eca8`.
- **Phase 4D-02 verification:** PR #59 merged as `274c7bfde7f372db79df9bc5c436f8c82805cdfb`; all six exact-head gates passed in [run #402](https://github.com/leonism/ihss-id/actions/runs/51882784130), and all six post-merge main gates passed in [run #403](https://github.com/leonism/ihss-id/actions/runs/51883151134).
- **Post-merge verification:** the final `main` commit `c42232efa5a561a09ce5602be6789cd8c8c4eca8` passed all six CI jobs in [run #48228134061](https://github.com/leonism/ihss-id/actions/runs/48228134061), including the clean-room PostgreSQL 17 reset, database lint, pgTAP, seed-repeatability and enforceable schema-contract checks.
- **Release status: NOT READY / NO-GO.** Phase 4A through Phase 4D-02 are implemented and merged (latest: PR #59, merge commit `274c7bf`). Phase 4E notifications/dashboards/reporting and Phase 4F AI/decision support remain incomplete or gated. Repository engineering completion is not production approval: hosted Supabase reconciliation, real backup/recovery, production configuration, owner decisions, UAT and pilot sign-off remain open.
- **Owner-controlled blockers:** tracked in [Issue #47: Phase 5 production-readiness blockers and owner approvals](https://github.com/leonism/ihss-id/issues/47).
- **Dependency risk:** the full-tree high-severity build-time `tar@7.5.24` finding remains documented in `DEPENDENCY_SECURITY.md`. The production-only audit is a separate CI gate; do not suppress the full audit or force an unverified major override.

## 2. Current baseline and carry-over

- Phase 4A-01 durable idempotency foundation is merged to `main` in PR #43 after six of six exact-head CI jobs passed.
- Phase 4A-02 read-only user APIs are merged to `main` in PR #44 after six of six exact-head CI jobs passed. The slice includes user list/detail/self reads, strict filter parsing, caller-JWT/RLS reads, safe DTOs, tests, and API documentation.
- Phase 4A-03 through 4A-06, Phase 4B-01/02, Phase 4C-01/02 and Phase 4D-01/02 are merged to `main` (latest Phase 4 merge: PR #59). Phase 4E and 4F remain incomplete; continue tracking them in `PHASE_4_IMPLEMENTATION_PLAN.md`. They are not silently reclassified as Phase 5 deliverables.
- The canonical database has a passing clean-room PostgreSQL 17 CI path. This is not proof that the existing hosted Supabase project has been reconciled or remediated.
- The production deploy workflow is intentionally a guarded no-op. It is not a deployment pipeline.
- The repository has synthetic PostgreSQL 17 backup/restore rehearsal evidence. No production backup set, hosted clone, or hosted restore has been verified.

## 3. Workstreams

| Workstream | Scope | Exit evidence |
|---|---|---|
| **5A. Release governance and deployment controls** | Safe workflow dispatch, least-privilege CI identity, environment separation, deployment approvals, artifact provenance, release checklist, deterministic rollback procedure | Exact-head tests, reviewed release workflow, signed artifact/build provenance, approved deployment runbook, no shell-injection path |
| **5B. Runtime configuration and platform integration** | Staging/production configuration contract, Cloudflare app and rate-limiter Worker topology, required bindings/secrets, service health, Supabase Auth/Storage integration checks | Environment contract tests, binding checks, staging smoke evidence, no secret exposure |
| **5C. Observability and incident operations** | Structured request-correlated logs, liveness/readiness distinction, metrics, alert thresholds, incident severity, on-call/escalation and runbooks | No-secret log tests, health/readiness tests, operational dashboard/alert evidence, incident simulation |
| **5D. Security and compliance assurance** | Threat model refresh, dependency/SBOM and secret scanning, security headers/CSP review, access review, audit verification, vulnerability/penetration testing plan, privacy/retention controls | Security regression suite, findings register, owner sign-off, evidence and remediation SLA |
| **5E. Business continuity and data recovery** | Owner-approved backup scope, encryption and custody, RPO/RTO, backup cadence/retention, restore test, recovery access and rollback rehearsal | Approved values, protected backup manifest, restore evidence on isolated target, signed recovery acceptance |
| **5F. Performance and resilience** | Application/API/database load tests, concurrency and idempotency pressure tests, rate-limit behavior, timeouts/retries, graceful degradation and capacity model | Repeatable load reports, error/latency thresholds, capacity assumptions and resilience test evidence |
| **5G. UAT, pilot and controlled rollout** | Bilingual role-based UAT, representative pilot cohort, operational training/support, staged release, feature/rollback controls, exit and expansion criteria | Signed UAT, resolved blockers, pilot outcome report, rollback proof, named business/security sign-off |

## 4. Execution order

### 5A — Release governance and deployment controls

1. **5A-01: harden the manual release guard.** Remove untrusted GitHub dispatch values from inline shell interpolation, use environment variables, set least-privilege workflow permissions and a timeout, and add regression tests proving the workflow remains a no-op.
2. **5A-02: publish deployment and backup/restore runbooks.** State exact preconditions, owner approvals, evidence requirements, rollback authority, and prohibited actions. Do not provide unreviewed production commands.
3. **5A-03: make release evidence reproducible.** Tie release candidates to exact Git commit, CI run, dependency audit, migration inventory, build artifact and reviewer sign-off.
4. **5A-04: design environment promotion.** Separate development, staging/UAT and production configuration and credentials. Production promotion remains blocked until the approved deployment path and GitHub environment protections exist.

### 5B — Runtime and platform integration

1. Validate all required runtime variables and Cloudflare bindings without logging secret values.
2. Distinguish process liveness from dependency readiness.
3. Verify the app Worker and the `ihss-rate-limiter` Worker/service binding in a non-production environment.
4. Verify Supabase Auth, RLS, Storage and notification integrations against staging/test identities and synthetic records.
5. Record platform owner, key rotation, quota, alert and rollback evidence.

### 5C–5G — Operational acceptance

Proceed only after the previous workstream's acceptance evidence is recorded. Do not invent availability targets, alert thresholds, RPO/RTO, retention durations, UAT dates, pilot facilities, or national rollout counts. Those values require named owners and approval.

## 5. Hard dependencies and release gates

| Gate | Required evidence | Current status |
|---|---|---|
| Product completeness | Phase 4 workflows accepted against API, UI, RLS, audit, idempotency, bilingual states and E2E tests | **Open:** Phase 4A-03–4F remain |
| Hosted migration reconciliation | OD-01/OD-14 approved strategy, complete object/migration matrix and reviewed change set | **Blocked:** execution approval absent |
| Backup and restore | OD-15 trust anchor, OD-16 recovery objectives, approved backup set, isolated restore and owner verification | **Blocked:** synthetic rehearsal only |
| Production configuration | Verified region, Auth provider configuration, Storage buckets/policies, Worker bindings/secrets, least-privilege deploy identity | **Not verified** |
| Background jobs and email | OD-06 owner/runtime and OD-09 delivery capacity, retry/alert/runbook evidence | **Open** |
| Retention and privacy | OD-08 document-class retention, legal hold and deletion authority; privacy/security review | **Blocked** |
| UAT sign-off | OD-10 named participants, dates, environment, acceptance authority and defect closure | **Blocked** |
| Business data/KPIs | OD-03 approved BPS geography; OD-04 approved utilization numerator/denominator and source | **Blocked/deferred** |

A passing CI run is necessary but is not a production release approval.

## 6. Safety boundaries

- Keep the existing hosted Supabase project. Do not create a replacement or run remote reset/push/repair commands.
- Use disposable CI databases for schema and authorization tests.
- Do not connect to the hosted database or Auth/Storage for Phase 5 repository work unless a separately approved operation is in scope.
- Do not deploy either Cloudflare Worker, modify DNS, configure secrets, or trigger production deployment from this programme without explicit approval and complete gates.
- Never commit production exports, credentials, owner private keys, or real signing keys.
- Keep synthetic test keys and datasets separate from production trust anchors and data.
- Do not claim backup, restore, uptime, performance, compliance, or UAT verification without executed evidence.

## 7. Definition of done

Phase 5 is complete only when:
1. Phase 4 product prerequisites are accepted, or any explicitly deferred module has written product approval and a documented impact.
2. Release workflows are protected, reproducible, least-privilege, and tested on exact commits.
3. Development, staging/UAT, and production are separated with validated configuration and documented ownership.
4. Application and dependencies expose safe liveness/readiness signals and useful request-correlated observability.
5. Security/privacy reviews and vulnerability remediation are evidenced.
6. RPO/RTO, backup cadence, retention and recovery authority are approved and an isolated restore is verified.
7. Performance/reliability targets are approved and measured under representative load.
8. UAT and pilot acceptance are signed by named business, engineering and security owners.
9. Deployment and rollback are exercised in a non-production environment before production approval.
10. All production release gates are signed off; otherwise release status remains **NOT READY**.
