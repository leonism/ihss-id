# Release Candidate Checklist

> Latest merged main baseline: commit `3170dee46a5a7cc21b48114113cb6f79fc81efa3` (PR #44) passed all six CI jobs in [run #48225653896](https://github.com/leonism/ihss-id/actions/runs/48225653896) on 2026-12-09. This validates the repository baseline in disposable CI only. Production approval gates below intentionally remain unchecked.

## Automated (CI)
- [x] typecheck pass
- [x] unit tests pass
- [x] production build pass
- [x] Supabase PG17 clean-room reset pass
- [x] db lint pass
- [x] pgTAP pass (current canonical test suite, including security authorization assertions)
- [x] seed idempotency pass
- [x] schema contract pass

## Manual config (no secrets in logs)
- [ ] Supabase project ref confirmed (`uitozuuuvypkqdnslsij`)
- [ ] env vars set per `docs/PRODUCTION_CONFIG_REFERENCE.md`
- [ ] Auth providers configured as approved
- [ ] Storage buckets/policies verified (8 canonical)

## Read-only remote verification
- [ ] migration history exported
- [ ] object inventory exported
- [ ] reconciliation manifest completed
- [ ] backup + restore rehearsal verified

## Approval gates
- [ ] Gate A migration reconciliation
- [ ] Gate B backup/recovery
- [ ] Gate C production config
- [ ] Gate D deployment

No remote deploy/migration without all gates.

## Phase 5 release-control checks (current PR)
- [ ] Exact-head CI validates the manual deployment guard and its shell-injection regression tests.
- [ ] Exact-head CI validates the runtime-readiness helper and `GET /api/ready` route.
- [ ] Staging connectivity smoke tests separately verify Supabase and rate-limiter availability; configuration readiness alone is insufficient.
- [ ] Manual production workflow dispatch-input regression test passes on the exact Phase 5 PR head.
- [ ] Deployment and backup/restore runbooks reviewed by named owners.
- [ ] Staging deployment path and protected environment approvals verified.
- [ ] Production deployment authority, backup evidence and rollback authority approved.

The current production workflow is a guarded no-op. Its confirmation inputs are not deployment authorization. Do not check the production approval gates merely because CI is green.
