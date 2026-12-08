# Release Candidate Checklist

## Automated (CI)
- [ ] typecheck pass
- [ ] unit tests pass
- [ ] production build pass
- [ ] Supabase PG17 clean-room reset pass
- [ ] db lint pass
- [ ] pgTAP pass (49 assertions)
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
