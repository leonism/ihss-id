# Remediation Register

| ID | Sev | Finding | Evidence | Fix | Status |
|---|---|---|---|---|---|
| RR-001 | P1 | No runtime env validation; missing prod vars would fail late | `.env.example`, no server validation | Added `server/utils/runtime-env.ts`, `server/plugins/env-check.ts`, tests | Fixed/tested |
| RR-002 | P1 | `.env.example` included `SUPABASE_JWT_SECRET` (confusing vs ADR 0005) and missing OD-13 bucket vars | `.env.example` | Removed JWT secret; added distribution/uji-fungsi bucket vars; clarified server-only | Fixed |
| RR-003 | P2 | No baseline security headers | `nuxt.config.ts` | Added nosniff/frame/referrer/permissions headers | Fixed |
| RR-004 | P2 | No explicit public runtime config shape for Supabase | `nuxt.config.ts` | Added public runtimeConfig keys (empty defaults) | Fixed |
| RR-005 | P1 | No deploy safeguard workflow | `.github/workflows/` | Added manual guarded `production-deploy.yml` (no-op, no remote Supabase commands) | Fixed in PR #45; exact-head and post-merge CI passed |
| RR-006 | P0 | Remote migration history divergence unresolved | Phase 3.3-B read-only inventory: 52 remote vs 24 current canonical | Object matrix + migration manifest written; execution blocked pending backup rehearsal and approval (OD-14) | Designed/blocked |
| RR-007 | P0 | App auth/RBAC/storage integration not implemented | codebase shell only | Not implemented (out of safe scope) | Blocked |
| RR-008 | P1 | Audit request_id/IP/UA not populated by DB trigger | `write_audit_log()` | Documented; needs app/DB design decision | Documented |
| RR-009 | P1 | Backup/restore not verified | no backup taken | Backup set + restore rehearsal procedure written; execution requires authorization | Designed/blocked |

| RR-007 | P1 | Last active super-admin could be deactivated/demoted through role/status changes; direct role assignment lacked database-level super-admin enforcement | Phase 3.3-E migration and 39-assertion security authorization suite | Enforce lifecycle and role changes in database triggers; preserve no-self-change and last-active-admin invariants | Implemented in branch; exact-head CI pending |

| RR-010 | P1 | Manual production workflow interpolated dispatch inputs directly into shell commands | `.github/workflows/production-deploy.yml` | Pass dispatch values through step environment variables; quote comparisons; restrict token permissions; bound job time; add Vitest regression coverage | Fixed in PR #45; exact-head and post-merge CI passed |
