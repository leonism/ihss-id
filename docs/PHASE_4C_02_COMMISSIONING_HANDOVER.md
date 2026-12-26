# Phase 4C-02: Commissioning, Training and Handover

**Status:** Implemented on `codex/phase-4c-02-commissioning-handover`; acceptance is pending exact-head CI, code review and merge.

## Objective

Complete the operational path after confirmed delivery. This slice turns the existing baseline tables into guarded API and UI workflows and ensures that equipment cannot become ACTIVE before commissioning and handover evidence is complete.

## Functional testing

- Each attempt is a new immutable historical row.
- A bounded checklist records keyed results (`PASS`, `FAIL`, `NA`).
- PDF/JPEG/PNG evidence is uploaded to the private `uji-fungsi-docs` bucket, registered against the exact attempt, and available through a five-minute signed URL.
- Platform Admin verification is separate from recording and requires a LULUS result, evidence, and the latest attempt.
- A later failed or pending attempt invalidates an older pass for lifecycle gates.

## Training

- Training sessions are scheduled per equipment and retain a participant roster.
- Each participant is represented by a name and optional role. Attendance must contain exactly one outcome per participant.
- Outcomes remain separate historical sessions; retraining never overwrites an earlier session.
- A LULUS session requires actual date, complete attendance, registered private evidence, and separate Platform Admin verification.
- The latest verified LULUS session is required before handover.

## Handover and activation

- A handover can be opened only after the latest functional test and training records are verified LULUS.
- The equipment advances from TRAINING to HANDOVER with a validated HANDOVER history reference.
- Completion requires three separately registered private files: STTB, BASTO and BA ASPAK.
- The database validates evidence identity, entity, bucket and path, then marks the handover SELESAI and equipment ACTIVE in the same transaction. Any failure rolls the transaction back.
- Equipment activation sets `aspak_registered=true` only as part of this guarded completion.

## Security

- Authenticated direct DML on `functional_tests`, `trainings` and `handovers` is revoked. SELECT remains under existing RLS.
- Mutations use SECURITY DEFINER RPCs with pinned empty search paths, explicit active-user and role checks, and actor identity derived from the database session.
- Field Engineers can record tests and training only within facility scope. Platform Admin controls verification and handover.
- File upload is caller-scoped, restricted to PDF/JPEG/PNG, signature-checked and capped at 5 MiB. Object paths are server-generated. No bucket is public.
- Upload and mutation APIs require CSRF and durable idempotency keys. Unknown external outcomes are retained for reconciliation rather than blindly retried.
- Signed URLs are generated on demand and expire after five minutes.

## API and UI

See [API.md](API.md) for the endpoint contract and [UXDS.md](UXDS.md) for page behavior. Workspaces are `/functional-tests`, `/trainings` and `/handovers`. Navigation and route guards are not authorization boundaries; API permissions and database RLS/RPC checks remain authoritative.

## Database objects

Forward migration: `supabase/migrations/20261211010000_phase4c_commissioning_handover.sql`.

Guarded RPCs:
- `record_functional_test`
- `attach_functional_test_evidence`
- `verify_functional_test`
- `create_training`
- `record_training`
- `verify_training`
- `create_handover`
- `complete_handover`

Regression tests: `supabase/tests/commissioning_handover.test.sql`. The schema contract asserts required RPCs and denies direct authenticated DML on the three commissioning tables.

## Acceptance checklist

- [ ] Clean-room Supabase migration reset succeeds.
- [ ] All pgTAP tests pass.
- [ ] Schema contract passes.
- [ ] Application lint, typecheck, Vitest, production build and worker validation pass.
- [ ] All six repository CI gates pass on the exact PR head.
- [ ] Manual UAT covers a failed attempt followed by a successful retest, attendance and retraining, document access boundaries, premature handover rejection, and atomic activation rollback.
- [ ] Business owner signs off on actual STTB, BASTO and BA ASPAK document acceptance requirements.

## Boundaries and unresolved acceptance

No hosted Supabase migration, production data mutation, Auth invitation, production Storage change, Cloudflare deployment, DNS change or secret modification is included. Document semantics and sign-off remain subject to the business owner's approved forms and UAT; implementation does not invent legal or ASPAK acceptance requirements.
