# Incident Response Runbook

**Status:** Operational framework only. No on-call roster, paging integration, alert thresholds, or production incident automation is configured by this document.

## 1. Objectives

Preserve service safety, protect users and health-system operational data, contain the incident, maintain reliable evidence, restore service through an approved procedure, and communicate accurately. Never trade access-control or audit guarantees for a faster apparent recovery.

## 2. Incident severity

Severity is a classification framework. Response-time targets and escalation SLAs must be approved by the service owner and are intentionally not invented here.

| Severity | Classification | Examples | Required coordination |
|---|---|---|---|
| **SEV-1 Critical** | Suspected compromise, broad data exposure, unauthorized cross-facility access, destructive data loss, or core service unavailable with no safe workaround | RLS bypass, exposed service credential, audit tampering, recovery failure | Incident commander, security owner, data owner, engineering lead, product/business owner |
| **SEV-2 High** | Material business workflow unavailable or degraded, significant data-integrity risk, or security control failing for a limited scope | Auth/MFA failure, Storage authorization regression, failed migration, repeated job duplication | Engineering lead, security owner where relevant, product/service owner |
| **SEV-3 Moderate** | Limited feature degradation with a safe workaround and no evidence of data exposure | One module unavailable, notification delay, report export failure | Service owner and engineering support |
| **SEV-4 Low** | Cosmetic defect, isolated user issue, or non-urgent operational question | Minor UI issue, documentation error | Support owner and normal defect process |

Any credible indication of unauthorized access or secret exposure is handled as a security incident until disproven.

## 3. Roles

| Role | Responsibilities |
|---|---|
| Incident commander | Owns severity, priorities, timeline, coordination and go/no-go decisions |
| Technical lead | Coordinates diagnosis, containment, recovery and technical evidence |
| Security owner | Directs credential containment, access review, forensic preservation and security notification |
| Data owner/privacy lead | Determines data classification, exposure scope, legal/regulatory escalation and retention obligations |
| Communications lead | Maintains approved internal and external status updates |
| Recovery authority | Approves backup, restore, rollback or data-recovery operation |

Named individuals, contact routes, service hours, response SLAs and alternates must be entered in the service operations register before production release.

## 4. First response

1. Create an incident record and assign an incident commander.
2. Record UTC detection time, reporter, affected environment, affected component, observed behavior, exact commit/Worker version if known, and the first supporting evidence.
3. Classify the incident provisionally. Escalate to security/data owners where confidentiality, integrity, authorization or personal data may be involved.
4. Preserve relevant logs, audit records, CI runs, deployment versions and configuration metadata. Do not copy secrets, tokens, passwords or raw sensitive records into the incident ticket.
5. Determine whether writes, background jobs, exports, file access or traffic should be paused. This requires an authorized operator and change owner.
6. Communicate only verified facts. Distinguish confirmed impact, suspected impact and unknowns.

## 5. Security incident containment

For a suspected credential, key, session, or unauthorized-access event:

- Identify affected key/session classes and the systems that trust them.
- Have the security owner direct rotation/revocation through the approved secret-management and provider procedures.
- Invalidate affected sessions or access paths where supported and approved.
- Restrict access to compromised accounts, service identities or storage paths without deleting evidence.
- Preserve request IDs, audit event IDs, relevant time windows and access-control evidence.
- Review role/scope grants, database RLS outcomes, Storage policies, Worker bindings, service tokens and administrative activity.
- Determine whether data was accessed, modified, exported or deleted. Do not infer absence of impact from lack of an application error.

Do not paste key material, tokens, credentials, private keys or personal data into chat, GitHub comments, commit messages or ordinary logs.

## 6. Availability and data-integrity incidents

For failed migrations, stale/duplicate mutations, job retries, exports or suspected inconsistent records:

1. Stop or throttle the affected workflow through an approved operational control.
2. Preserve the exact request/correlation ID, idempotency operation identifier, database record references and job execution evidence.
3. Do not automatically retry operations with unknown external side effects. Follow the recorded idempotency reconciliation path.
4. Compare affected records and audit history against the last trusted state.
5. Obtain the data owner and recovery authority's decision before repairing or restoring data.
6. Validate RLS, audit behavior, downstream notifications and derived reports after recovery.

## 7. Recovery and return to service

1. Confirm the recovery target and environment independently.
2. Confirm that the recovery point and restore plan are approved by the recovery authority.
3. Follow `BACKUP_RESTORE_RUNBOOK.md`; the live project is never a rehearsal target.
4. Validate database, Auth, Storage, application configuration and Cloudflare resources separately.
5. Run positive and negative authorization tests with synthetic or explicitly approved UAT identities.
6. Verify audit integrity, request correlation, idempotency state and background-job behavior.
7. Obtain recovery-owner and service-owner sign-off before enabling writes or restoring traffic.
8. Monitor the agreed verification period and record the outcome.

The synthetic PostgreSQL 17 fixture does not prove that hosted Supabase Auth users, Storage bytes, project configuration, Cloudflare resources or secrets can be restored.

## 8. Communications

Every update must state:
- incident identifier and current severity;
- affected service and known scope;
- detection time and last verified update time;
- confirmed facts, assumptions and unknowns separately;
- user/business impact and current workaround, if any;
- actions underway and the next approved update point;
- named communication owner.

Do not speculate about breach scope, data loss, regulatory classification, recovery time or affected users.

## 9. Closure and post-incident review

Close only after:
- service owner confirms recovery and business workflows;
- security/data owner confirms required review and notifications;
- outstanding data reconciliation is assigned;
- root cause and contributing conditions are documented;
- remedial actions have owners, priority and due dates;
- monitoring and runbooks are updated;
- evidence is retained under the approved retention and legal-hold schedule.

## 10. Service operations register

Complete before production:

| Field | Owner / approved value |
|---|---|
| Incident commander primary/alternate | **OPEN** |
| Engineering on-call primary/alternate | **OPEN** |
| Security escalation route | **OPEN** |
| Data protection/privacy escalation route | **OPEN** |
| Provider/vendor escalation routes | **OPEN** |
| Paging/status communications channel | **OPEN** |
| Response and update SLAs by severity | **OPEN** |
| Evidence retention and legal hold | OD-08 |
| Recovery authority / rollback decision maker | **OPEN** |
| RPO/RTO and recovery window | OD-16 |
