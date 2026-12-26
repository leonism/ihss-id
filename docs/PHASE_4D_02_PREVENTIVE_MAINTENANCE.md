# Phase 4D-02: Preventive Maintenance Completion

**Status:** Merged to `main` in PR #59 on 2026-12-26. Merge commit: `274c7bfde7f372db79df9bc5c436f8c82805cdfb`. Exact-head CI #402 passed all six gates, including 49 Vitest files / 305 tests and 15 pgTAP files / 375 assertions. Post-merge main CI #403 is recorded in the Phase 4 implementation plan.

## 1. Objective

Turn the existing preventive-maintenance schema and API contract into an executable workflow. A cycle may be completed only by an active, scoped Platform Admin, Facility Admin or assigned Field Engineer, with a registered private proof file and a valid checklist.

The workflow is online-first in this slice. A persistent offline queue is not implemented until OD-17 is approved.

## 2. Delivered scope

- PM schedule directory with facility/equipment/status/due-date/overdue filters and pagination.
- PM schedule detail with equipment/facility summary, cycle history and registered proof metadata.
- Structured checklist capture (1–100 items), unique keys, explicit result values and mandatory notes for every flagged item.
- Server-mediated PM proof upload through the existing `PM/PM_PROOF` file contract and private `pm-proofs` bucket.
- Guarded, idempotent completion API using `complete_maintenance_schedule`.
- Atomic successor generation, counter increment, actual-date stamp and equipment reactivation from `UNDER_MAINTENANCE`.
- Bilingual UI, permission-aware navigation, loading/empty/error/stale states and private signed file downloads.

## 3. Checklist contract

The repository contains no approved equipment-category-specific PM checklist templates. The UI therefore captures inspection item labels supplied from the facility-approved SOP rather than inventing technical procedures.

Each checklist item has:

- `key`: unique stable key, 1–64 characters.
- `label`: item description, 2–250 characters.
- `result`: `PASS`, `FLAGGED` or `NOT_APPLICABLE`.
- `notes`: optional, max 2,000 characters; required for `FLAGGED`.

A completion contains 1–100 items. Unknown fields, duplicate keys, invalid results and missing flagged-item notes are rejected by both API validation and the database RPC. Completed checklists are immutable.

## 4. Completion rules and state integrity

1. The schedule must exist and be `BELUM_SELESAI`.
2. The caller must be active and hold `pm.complete`; database checks additionally require an allowed role and facility scope.
3. The equipment must belong to the schedule facility and be `ACTIVE` or `UNDER_MAINTENANCE`.
4. The schedule counter must equal `equipment.maintenance_counter + 1`.
5. `actual_date` cannot be in the future or precede the previous completed PM date.
6. A registered `PM` attachment in `pm-proofs` is required. The file must be uploaded by the caller, backed by a Storage object owned by that caller, PDF/JPEG/PNG and no larger than 5 MiB.
7. Schedule completion, proof path registration, checklist persistence, equipment counter/date update, optional `UNDER_MAINTENANCE → ACTIVE` transition and successor creation occur in one transaction.
8. The successor uses `counter + 1` and `due_date = actual_date + equipment category maintenance interval` (default 180 days).
9. Only one open `BELUM_SELESAI` cycle per equipment is permitted.
10. Authenticated direct INSERT/UPDATE/DELETE on `maintenance_schedules` is revoked. The only application write path is the completion RPC.

The API returns safe DTOs and `proof_file_id`; it never returns a Storage object path or signed URL.

## 5. Permissions and privacy

- `pm.read`: role-scoped schedule and file metadata reads through caller-JWT/RLS.
- `pm.complete`: Platform Admin, own-facility Facility Admin and assigned Field Engineer.
- Dinas/Kemenkes users may read within their approved jurisdiction but cannot complete.
- Anonymous RPC execution is revoked.
- The `pm-proofs` bucket remains private. File downloads use the existing short-lived signed URL endpoint.
- No automatic Storage deletion or retention policy is introduced; OD-08 remains authoritative.

## 6. Verification

The clean-room pgTAP suite contains 39 assertions and covers:

- No direct authenticated DML and no direct PM write policies.
- Authenticated-only completion RPC privilege.
- Required checklist shape and flagged-item notes.
- Future and pre-previous completion date rejection.
- Missing proof and Storage ownership enforcement.
- Facility scope rejection.
- Successful Field Engineer completion with private proof.
- Equipment reactivation/history reference, counter and actual-date updates.
- Successor counter/date and audit rows.
- Repeated completion rejection.
- Forced successor-insert failure proving atomic rollback of schedule status, equipment status/counter/date, successor row and audit record.

Vitest covers validation helpers and PM directory/detail permission, rendering and stale-data behavior. All six existing CI gates remain mandatory on the exact final PR head.

## 7. Explicit boundaries and open decisions

- **OD-06:** no scheduled PM reminders, SLA scans or background job is claimed until runtime ownership, scheduler, secret handling, alerting and runbook are approved.
- **OD-08:** no automatic proof-object deletion or retention purge.
- **OD-17 (new):** persistent offline PM completion queue is deferred until local data protection, encryption/key lifecycle, cache limits, expiry, logout cleanup and shared-device policy are approved. The application must not mark a locally queued record complete before server confirmation.
- **OD-18 (new):** PM schedule deferral is not exposed until allowed roles, deferral window, reason/evidence, approval requirements, maximum deferrals, audit mapping and successor-interval semantics are approved.
- No equipment-specific checklist template is invented without a facility-approved SOP.
- No hosted Supabase migration, Auth/Storage mutation, Cloudflare deployment, DNS, secrets or production resource changes are included.

## 8. UAT acceptance checklist

Run against an approved disposable or staging environment with synthetic accounts and equipment. Do not use production records or real operational proof documents until the environment owner approves.

1. Platform Admin can list all PM schedules, paginate, filter by status and overdue state, and open cycle detail.
2. Field Engineer sees only schedules within active facility assignments; Facility Admin sees only their facility; Dinas/Kemenkes read scope remains jurisdiction-limited.
3. An assigned Field Engineer uploads a valid PDF/JPEG/PNG proof and completes a checklist with PASS and FLAGGED items; each FLAGGED item requires a note.
4. Missing proof, unregistered file metadata, a file owned by another user, invalid MIME/signature and a file over 5 MiB are rejected.
5. Empty checklist, duplicate keys, unknown fields, invalid result values and missing flagged-item notes are rejected.
6. Future actual dates and dates before the previous completed cycle are rejected.
7. Successful completion changes the schedule to SELESAI, increments the equipment counter once, records the actual date, reactivates UNDER_MAINTENANCE equipment, writes one history/audit event and creates exactly one successor with the category interval.
8. Retrying the same request with the same idempotency key returns the original result; a second independent completion attempt cannot create another successor.
9. Facility Admin cannot complete an out-of-scope cycle; Dinas/Kemenkes users can read but cannot complete.
10. A caller can reuse their own previously uploaded proof after refreshing the detail page; another user's proof is not offered for selection.
11. Authorized users can download registered proof through a short-lived signed URL; an out-of-scope user cannot.
12. When offline, the page displays an offline notice and disables completion; reconnecting refreshes server state. No offline completion is queued or shown as complete.
13. If successor generation fails, the schedule, equipment counter/date/status, successor row and completion audit all roll back together.

Record the tester, synthetic role/facility, build SHA, test date and pass/fail evidence before declaring the workflow UAT-accepted.
