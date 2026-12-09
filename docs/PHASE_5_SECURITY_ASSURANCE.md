# Phase 5 Security Assurance Plan

**Status:** Assurance framework. This document is not a penetration-test certificate, privacy approval, or production security sign-off.

## 1. Goals

Verify that security controls remain effective across the application, PostgreSQL/RLS, Supabase Auth/Storage, Cloudflare Workers, CI/CD, dependency supply chain, secrets, support operations and recovery. Security evidence must be tied to an exact commit, environment and test result.

## 2. Current evidence

| Area | Evidence | Current interpretation |
|---|---|---|
| Authentication and MFA | Phase 3 auth routes and tests; super-admin MFA/AAL2; CSRF/Origin and rate-limit foundations | Repository implementation exists; provider configuration and hosted verification remain open |
| RBAC and RLS | Canonical PostgreSQL migrations and pgTAP role/scope/security tests | Clean-room CI verifies the repository schema, not the divergent hosted project |
| Audit | Row-trigger and auth audit; HMAC-pseudonymized login-failure identifiers | Audit persistence and read scope tests exist; request/actor correlation gaps must remain tracked |
| Idempotency | Private Postgres store; service-only RPC; request hashing and reconciliation state | Foundation exists; consuming mutation endpoints must prove transaction/saga correctness |
| Storage | Private bucket definitions, entity policies and attachment identity constraints | Canonical policies tested in disposable CI; hosted bucket configuration must be independently checked |
| CI supply chain | Blocking production-only npm audit; report-only full dependency audit artifacts | Production dependency audit passed with zero findings on Phase 5A/5B PR; full tree has a documented high-severity dev-only `tar` finding |
| Release workflow | Manual deployment no-op with shell-safe inputs, read-only token permissions and tests | Guarded repository workflow only; no deploy capability is configured |
| Backup and recovery | Signed synthetic PG17 backup/restore fixture | Synthetic test only; production backup/restore remains designed, not executed |

See `DEPENDENCY_SECURITY.md`, `REMEDIATION_REGISTER.md`, `RLS_MATRIX.md`, `AUDIT.md` and `REMOTE_BACKUP_RESTORE_PLAN.md` for detailed findings.

## 3. Dependency vulnerability handling

The current full-tree npm audit record identifies a high-severity transitive development dependency:

```text
nuxt -> nitropack -> @vercel/nft -> @mapbox/node-pre-gyp@2.0.3 -> tar@7.5.24
```

The production-only audit has no reported vulnerabilities. The full dependency tree must nevertheless remain visible in audit reports and the high finding must not be suppressed or reclassified as harmless.

The canonical `DEPENDENCY_SECURITY.md` records the compatibility assessment: `@mapbox/node-pre-gyp@2.0.3` declares `tar ^7.4.0` and the repository currently avoids a forced major override because compatibility of the binary-install path has not been proven. A compatible upstream fix or an independently tested override is required before marking the finding closed. The security owner must review current advisories and the exact dependency lock before release.

## 4. Required recurring assurance checks

### Source and build
- Exact-head typecheck, lint, unit tests, build and Worker dry-run.
- Blocking production dependency audit and archived full dependency audit.
- Review dependency changes, overrides, lifecycle scripts and lockfile consistency.
- Generate an SBOM for each release candidate and retain it with build provenance.
- Secret scanning across the commit diff and, where enabled, repository history.
- Static analysis and license checks using approved tools.

### Authentication and authorization
- Verify MFA enforcement for super-admins and first-login restrictions.
- Verify CSRF and strict Origin handling for all unsafe routes.
- Verify rate limits for login and password recovery, including dependency outage fail-closed behavior.
- Exercise every role and scope boundary against both API and direct database access.
- Verify users cannot elevate their role, change their own role, or remove the last eligible super-admin.
- Verify audit records are append-only, readable only by authorized roles, correlated to requests, and do not contain credentials.

### Storage and data protection
- Test private bucket access, signed URL expiry, MIME/size restrictions and cross-scope denial.
- Verify attachment object identity is immutable after upload.
- Confirm data classes, retention rules, legal hold and deletion authorization before purge workflows exist.
- Keep patient-identifiable data out of the current operational dataset unless separately approved.

### Cloudflare and CI/CD
- Verify Worker service bindings and Durable Object migration history in staging.
- Restrict CI token permissions and use protected environments for deployment identities.
- Keep production secrets out of build artifacts, public runtime config, logs and pull requests.
- Review deployment workflow source and approvals before any production deploy capability is added.

## 5. Threat-model review checklist

Review at least:
- identity/session theft and MFA bypass;
- horizontal/vertical privilege escalation;
- tenant/facility/jurisdiction scope bypass;
- CSRF, Origin spoofing, request smuggling and unsafe redirects;
- Storage object enumeration, signed URL leakage and path manipulation;
- SQL/metadata injection, mass assignment and unsafe query filters;
- idempotency replay, concurrent claims and unknown side effects;
- audit log tampering, missing correlation and sensitive log leakage;
- CI token misuse, dependency compromise and secret exposure;
- backup theft, restore to wrong target and key-custody failure;
- resource exhaustion, retry storms, queue duplication and rate-limit failure.

For each threat record likelihood, impact, preventive controls, detection evidence, owner, residual risk and accepted treatment.

## 6. External assessment and release evidence

Before production approval, commission or approve:
- independent application/API penetration test;
- PostgreSQL RLS and privilege review against the actual approved hosted target;
- Cloudflare Worker and Durable Object configuration review;
- privacy/data-protection impact assessment as required by the data owner;
- dependency/SBOM review and security advisory triage;
- secret custody, rotation and incident-response tabletop;
- restore and rollback rehearsal on an isolated approved target.

Record findings with severity, reproducibility, affected version, mitigation, remediation owner and retest evidence. A written risk acceptance requires a named authority, scope, expiry/review date and compensating controls.

## 7. Exit criteria

Phase 5 security assurance can be marked accepted only when:
1. no unresolved critical/high production dependency finding remains without formal documented risk acceptance;
2. the full-tree high `tar` finding is fixed with compatibility proof or explicitly accepted by the authorized security owner;
3. access-control, audit, Storage and idempotency regressions pass exact-head CI;
4. hosted project security and migration reconciliation are independently verified under OD-01/OD-14 approval;
5. external assessment findings are closed or formally accepted;
6. secrets, keys, retention and incident escalation have named owners and procedures;
7. evidence is linked to the exact release candidate and environment.

Do not infer these conditions from CI alone.
