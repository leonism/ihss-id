# Release Candidate Checklist

> Latest merged main baseline: commit `c42232efa5a561a09ce5602be6789cd8c8c4eca8` (Phase 5 PR #46) passed all six CI jobs on `main` in [run #48228134061](https://github.com/leonism/ihss-id/actions/runs/48228134061) on 2026-12-09. This validates the repository baseline in disposable CI only. It does not verify or authorize changes to the hosted Supabase project or production Cloudflare resources. Production approval gates remain unchecked.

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

## Phase 5 repository verification (merged)

- [x] Manual deployment guard shell-injection regression tests passed in PR #45.
- [x] Runtime-readiness helper and `GET /api/ready` tests passed in PR #45.
- [x] Structured-log allowlist and sensitive-value redaction tests passed in PR #46.
- [x] Incident, security, performance/resilience and UAT/pilot assurance plans merged in PR #46.
- [x] Post-merge `main` CI passed all six jobs on commit `c42232efa5a561a09ce5602be6789cd8c8c4eca8` in [run #48228134061](https://github.com/leonism/ihss-id/actions/runs/48228134061).

## Phase 5 production approval gates (still open)

- [ ] Phase 4A-03–4F accepted or explicitly deferred in writing by the product owner.
- [ ] Hosted Supabase migration reconciliation and exact change set approved under OD-01/OD-14.
- [ ] Owner signing-key trust anchor and custody process verified under OD-15.
- [ ] Production backup set, isolated restore, RPO/RTO and recovery authority approved under OD-16.
- [ ] Retention/legal-hold and deletion rules approved under OD-08.
- [ ] Background job owner/runtime and email capacity/provider approved under OD-06/OD-09.
- [ ] Protected staging/production environments, deploy identity and rollback authority verified.
- [ ] UAT participants, dates, environment and sign-off authority approved under OD-10.
- [ ] Pilot scope, performance targets and security acceptance approved by named owners.

Track owner decisions and evidence in [Issue #47](https://github.com/leonism/ihss-id/issues/47).

The current production workflow is a guarded no-op. Its confirmation inputs are not deployment authorization. Production remains **NO-GO** until every applicable gate is evidenced and approved.
