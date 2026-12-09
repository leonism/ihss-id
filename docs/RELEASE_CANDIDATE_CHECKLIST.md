# Release Candidate Checklist

> Latest merged main baseline: GitHub Actions [run #48215447610](https://github.com/leonism/ihss-id/actions/runs/48215447610) passed all six jobs on 2026-12-09. Phase 3.3-E adds a new migration and pgTAP assertions; use its exact-head CI result before merge. Production approval gates below intentionally remain unchecked.

## Automated (CI)
- [ ] typecheck pass
- [ ] unit tests pass
- [ ] production build pass
- [ ] Supabase PG17 clean-room reset pass
- [ ] db lint pass
- [ ] pgTAP pass (39 assertions in security_authorization.test.sql, plus the other canonical test files)
- [ ] seed idempotency pass
- [ ] schema contract pass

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
