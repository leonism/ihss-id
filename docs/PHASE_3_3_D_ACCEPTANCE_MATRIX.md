# Phase 3.3-D Acceptance Matrix

**Scope:** Offline signature verification, fail-closed read-only authorization, inventory integrity, and synthetic PostgreSQL 17 recovery rehearsal.

| Criterion | Implementation / evidence | Live-operation state |
|---|---|---|
| Ed25519 canonical signatures | Node built-in crypto, signed CLI and unit tests | Real trust anchor absent; MANUAL_REQUIRED |
| Trusted key fingerprint | SHA-256 SPKI fingerprint compared with external value | Owner/security out-of-band confirmation required |
| Pre-operation approval | Owner/operator, source/target/region, evidence ref, scope, expiry, recovery, privacy, rollback and retention | Real approval not supplied |
| Exact operation scope | Allowlist; read-only runner pinned to clone:read-only-verify | No elevated scope granted |
| Post-operation provenance | Signed refs, region evidence, backup digest and restore evidence; legacy compatibility fields | No real clone provenance exists |
| Backup inventory | All nine categories, v1 manifest, sizes and SHA-256 | Production inventory NOT_VERIFIED |
| File/path safety | Reject sensitive fields/paths, traversal, symlinks and unmanifested files | Synthetic tests only |
| Wrong target / PostgreSQL major | Unit and container fixture tests | Synthetic only |
| Schema / row mismatch | Schema comparison, row count and data fingerprint | Synthetic only |
| Restore failure | Corrupted archive must fail pg_restore | Synthetic only |
| Cleanup | EXIT trap inspects/removes named containers and temporary files | CI fixture gate |
| Runner authorization | Both signatures and trusted key required before psql | No real trust anchor configured |
| Existing CI | Additive job; previous App, canonical DB, legacy DB and clone jobs retained | Exact PR-head CI required |

## Recovery statuses

PASS, FAIL, MANUAL_REQUIRED, NOT_VERIFIED, NOT_APPLICABLE.

Manifest category CREATED means only that an inventory file exists and is checksummed. It is not a service recovery result.

## Not claimed

- No production backup/export.
- No real Supabase clone or hosted database connection.
- No live restore or production security remediation.
- No Auth identity, password, session or MFA recovery.
- No Storage object byte export/restore.
- No project settings, Edge Function, secret, Cloudflare or DNS recovery.
- No approved RPO/RTO, cadence, retention SLA, or real owner signing key.
- No production deployment.

Phase acceptance is limited to offline/synthetic implementation after exact-head CI passes. OD-01/OD-14 remain open; OD-15/OD-16 add owner-key and recovery-objective decisions.


## CI verification

Phase 3.3-D signed-evidence tests and the synthetic PostgreSQL 17 backup/restore rehearsal passed in post-merge main run #48215447610. This proves only the synthetic tooling. The owner trust anchor, online approval revocation/single-use registry, production backup, Auth/Storage recovery, RPO/RTO and retention decisions remain open.
