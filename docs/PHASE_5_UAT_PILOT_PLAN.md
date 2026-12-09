# Phase 5 UAT and Controlled Pilot Plan

**Status:** Planning template. UAT dates, pilot locations, participants, sample sizes, business acceptance and production rollout are not approved or scheduled.

## 1. Relationship to existing UAT

This plan extends `UAT.md` for Phase 5 release, operational, security, resilience and rollout acceptance. The existing UAT remains the canonical source for module-level functional test cases. It must be reconciled with the final implemented modules before execution; a test case in a document is not proof that the feature exists.

## 2. Entry gates

UAT may start only when:
- the candidate commit has exact-head CI success;
- all included modules are implemented, or formally approved exclusions are listed;
- API, UI, RBAC, RLS, audit, idempotency, bilingual UX and automated E2E contracts agree;
- a separate staging/UAT Supabase project and Cloudflare resources are approved and verified;
- test users, role/scope assignments and synthetic dataset are ready;
- backup/recovery and incident escalation procedures are understood by the test lead;
- the security owner has reviewed open findings and approved any test risk;
- UAT participants, schedule, test environment, sign-off authorities and defect owners are named.

No real patient-identifiable data is included in the baseline UAT dataset.

## 3. UAT coverage matrix

| Area | Required acceptance |
|---|---|
| Authentication | Login, logout, recovery, first-login password change, MFA/AAL2, expired/revoked sessions |
| User administration | Listing, profile, invitation/provisioning, role/scope changes, deactivate/reactivate, last-super-admin protections |
| Reference data/equipment | Facility/region scope, equipment create/update, QR resolution, lifecycle transitions and status history |
| Distribution and commissioning | Dispatch, receipt evidence, retries, functional testing, verification and attachment authorization |
| Training and handover | Attendance/outcomes, verification, complete handover evidence and equipment activation |
| Tickets/downtime/SLA | Ticket creation, messages, follow-up, resolution, downtime coupling, SLA transitions and notifications |
| Preventive maintenance | Schedule, due reminders, checklist evidence, completion, next-cycle generation and retry safety |
| Notifications/reporting/export | Recipient scope, read state, KPI definitions, export permission, row scope, audit and idempotency |
| Audit/RBAC | Positive and negative tests across every role, facility, region and national scope; immutable audit evidence |
| Operations | Health vs readiness checks, incident escalation, dependency failure, backup/recovery drill and rollback exercise |
| Security/privacy | No cross-scope access, secret/log leakage, retention policy, Storage signed URL and session/MFA enforcement |
| Accessibility/bilingual UX | Indonesian/English, loading/empty/error/forbidden/validation states, keyboard/mobile behavior and readable error messages |

## 4. Pilot selection and governance

Pilot facilities/regions must be selected by the programme owner using representative operational needs, connectivity conditions, equipment categories, local support capacity and data readiness. Do not select or name facilities from assumptions.

Record:
- approved pilot scope and rationale;
- participating institutions and named role representatives;
- local implementation owner and support contact;
- data readiness and fixture/data-sharing approvals;
- onboarding and training materials;
- pilot start/end criteria and change-freeze policy;
- incident/escalation channel;
- rollback authority and communications plan;
- criteria for expanding, pausing or ending the pilot.

National rollout must not be inferred from pilot success. Expansion requires separate approval and capacity evidence.

## 5. Defect management and exit rules

Use the severity taxonomy in `UAT.md`. Security, data-integrity, cross-scope, audit and destructive workflow defects are blockers.

Pilot/UAT exit requires:
- no open blocker/critical defects;
- high/major defects resolved or formally accepted by a named business owner with mitigation and due date;
- all mandatory role/scope negative cases pass;
- core end-to-end workflows pass using synthetic/approved UAT records;
- audit and idempotency behavior is verified under retry/concurrency;
- operator training, incident response and rollback exercise complete;
- service, security, data and product owners sign the result.

## 6. UAT record

| Field | Approved value |
|---|---|
| UAT coordinator / alternate | **OPEN** |
| Product/business approver | **OPEN** |
| Engineering lead | **OPEN** |
| Security approver | **OPEN** |
| Data/privacy approver | **OPEN** |
| Staging project and region | **OPEN** |
| App/Worker commit and versions | **OPEN** |
| UAT dates / session schedule | **OPEN** |
| Participant list / roles | **OPEN** |
| Included modules / approved exclusions | **OPEN** |
| Defect register reference | **OPEN** |
| Final decision | **NOT RUN** |
| Pilot approval and scope | **NOT APPROVED** |
| National expansion decision | **NOT APPROVED** |

## 7. Sign-off

| Sign-off | Name / organization | Decision | Date | Evidence |
|---|---|---|---|---|
| Product / programme owner | **OPEN** | **PENDING** | **OPEN** | **OPEN** |
| Engineering lead | **OPEN** | **PENDING** | **OPEN** | **OPEN** |
| Security owner | **OPEN** | **PENDING** | **OPEN** | **OPEN** |
| Data/privacy owner | **OPEN** | **PENDING** | **OPEN** | **OPEN** |
| UAT coordinator | **OPEN** | **PENDING** | **OPEN** | **OPEN** |

Until all required approvals and release gates are satisfied, status is **NO-GO for production rollout**.
