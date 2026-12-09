# Phase 4C-01: Distribution and Delivery Receipt

**Status:** Implementation prepared on \`codex/phase-4c-01-distribution-receipt\`; acceptance requires all six CI gates to pass on the exact PR head and merge verification on \`main\`.

## Scope delivered

The first 4C slice makes dispatch and facility receipt an executable workflow rather than relying on the pre-existing distribution schema alone.

- Platform Admin can create a shipment batch containing 1–100 eligible equipment items, destination facility, resi number, carrier, dispatch date and optional ETA.
- Platform Admin can search/paginate distribution batches, inspect batch details and equipment, and update shipment metadata while the batch is \`ON_DELIVERY\`.
- Destination Facility Admin can upload the signed delivery receipt and confirm the actual receipt date and receiver details. Platform Admin is also permitted to perform the confirmation through the same guarded operation.
- Authorized users can retrieve a short-lived, private signed download URL for the registered receipt.
- UI and APIs use the existing identity, permission, CSRF, caller-JWT/RLS and idempotency foundations.

## State transitions and integrity

| Trigger | Distribution state | Equipment state | Atomic effects |
|---|---|---|---|
| Batch creation | \`ON_DELIVERY\` | \`PENDING_DELIVERY → ON_DELIVERY\` | Inserts batch/items; sets \`reference_type = DISTRIBUTION\`; status history and audit triggers write in the same transaction |
| Receipt confirmation | \`ON_DELIVERY → SELESAI\` | \`ON_DELIVERY → DELIVERED\` | Stores receiver details and registered receipt path; assigns destination \`facility_id\`; writes history and audit rows |

Only the listed operations can mutate distributions. Authenticated direct DML on \`distributions\` and \`distribution_items\` is revoked. A batch cannot be marked complete without receiver details and a registered receipt attachment whose bucket, path, entity, uploader, MIME, size and Storage object ownership agree. Partial equipment transitions fail the receipt transaction.

## Files and privacy

Receipt uploads are server-mediated. The API accepts one PDF, JPEG or PNG file up to 5 MiB, validates filename, declared MIME, extension, file signature and SHA-256, generates a path under \`DISTRIBUTION/{distribution_id}/\`, and uploads through a caller-scoped Supabase Storage client. The object and metadata remain private. Signed upload capability material is not returned to the browser or stored in idempotency state. Download URL lifetime is five minutes.

The Storage bucket's 10 MiB maximum is a hard ceiling; the application enforces the lower 5 MiB receipt limit. No bucket is public. Orphan cleanup and automatic deletion are not claimed; retention/legal hold remains OD-08.

## Repository changes

- Database migration: \`supabase/migrations/20261210010000_phase4c_distribution_receipts.sql\`.
- pgTAP: \`supabase/tests/distribution_receipt.test.sql\`.
- API utilities and routes under \`server/utils/distributions.ts\` and \`server/api/v1/distributions/\`.
- Bilingual pages: \`/distributions\`, \`/distributions/new\` and \`/distributions/{id}\`.
- Permission-aware navigation and global page guard.
- Unit coverage: \`tests/distributions-utils.test.ts\` and \`tests/distributions-page.test.ts\`.
- API, ERD, RLS and Phase 4 implementation plan documentation updated to describe the executable boundary.

## Explicitly outside this slice

- Add/remove shipment items after batch creation (API contract E5/E6 remains proposed).
- Notifications or email on dispatch and receipt; those fan-out workflows remain in Phase 4E / OD-09.
- Functional-test installation evidence, verification, training outcomes and formal handover documents; those belong to Phase 4C-02.
- Hosted Supabase migration execution, Auth/Storage mutation, Cloudflare deployment, DNS or secret changes.

## Acceptance evidence

The pgTAP test exercises direct-write denial, RPC authorization, eligible stock dispatch, lifecycle reference history, audit rows, destination-scope receipt access, rejection of unregistered fake file metadata, a simulated private Storage object, successful receipt registration, and atomic \`DELIVERED\`/facility assignment. Unit tests cover strict validation, unknown-field rejection, duplicate equipment IDs, dates, ETags, error mapping and pagination. The six CI workflow jobs remain the final acceptance gate.
