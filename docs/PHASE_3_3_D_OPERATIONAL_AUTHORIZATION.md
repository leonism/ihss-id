# Phase 3.3-D Operational Authorization Gate

**Status:** Verifier and control design implemented. This document authorizes no live project operation.

## Operation scopes

Each scope requires separate explicit owner approval. Permissions are not inherited and cannot be wildcarded.

| Scope | Operation |
|---|---|
| backup:export | Export specifically approved backup artifacts |
| clone:create | Create a disposable clone |
| clone:read-only-verify | Run read-only catalog evidence on a known clone |
| restore:execute | Restore to an approved isolated target |
| project:configure | Modify project configuration |
| auth:modify | Modify Auth identities/providers/settings |
| storage:modify | Modify buckets, object metadata/bytes, or Storage policies |
| cloudflare:deploy | Deploy or change Workers, bindings, queues, routes, or DNS-related configuration |

The existing clone verifier is pinned to clone:read-only-verify. It cannot be elevated through an environment variable. Creating a clone, exporting a backup, or executing a restore each requires separate implementation and exact signed scope.

## Required pre-operation evidence

The signed approval must include a unique approval ID and approving owner; named operator and change reference; UTC issue/expiry timestamps (validity capped at 30 days); exact source/target refs; target region and independently verified evidence reference; exact operation scope(s); recovery plan; data-protection and minimization reference; encrypted destination; rollback authority and criteria; and retention/deletion/legal-hold policy reference.

The detached Ed25519 signature must verify against the out-of-band owner-approved public-key fingerprint. If any required field, signature, key, fingerprint, expiry, scope, source, target, or region is missing/mismatched, stop before any hosted call or DB connection.

## Preflight checklist

1. Confirm the exact operation is inside the signed scope.
2. Independently verify source and target identities from provider metadata.
3. Independently inspect target region and retain its evidence reference.
4. Confirm owner, operator, change record, maintenance window, and expiry.
5. Confirm encryption, recipients, PII scope, data destination, retention, and legal hold.
6. Confirm recovery plan, backup integrity, restore rehearsal, rollback criteria, authority, and communications.
7. Confirm owner public key/fingerprint through a separate controlled channel.
8. Resolve applicable MANUAL_REQUIRED and NOT_VERIFIED blockers.
9. Keep credentials in approved secret manager/file mechanisms, never argv, Git, or logs.
10. Store sanitized preflight evidence in a restricted location.

A green CI result is not approval. Synthetic PostgreSQL is not a production backup. A signature does not replace privacy, DBA, security, or rollback acceptance.

## Post-operation evidence

After a separately approved operation, create and sign `ihss-clone-provenance/v1` with source/target/region, region-evidence reference, completion timestamp, backup-manifest digest, restore-rehearsal reference, responsible operator, and actual result. Incomplete components remain FAIL, MANUAL_REQUIRED, or NOT_VERIFIED.

## Current blockers and limitations

- No real owner public key/fingerprint is configured. Real operations remain MANUAL_REQUIRED.
- The CLI cannot establish legal signer authority or independently discover provider region; it relies on separate evidence.
- There is no atomic single-use approval registry, online revocation lookup, or cross-operator lock. The CLI is an evidence verifier, not a centralized transaction coordinator.
- Key custody, rotation, compromise response, revocation, approval-use tracking, and approval retention must be approved before privileged hosted automation.
- Auth identities, Storage object bytes, project settings, Edge Functions/secrets, Cloudflare, and DNS need distinct recovery procedures.
- RPO, RTO, backup cadence, and retention periods remain owner decisions.

## Prohibitions

This phase does not authorize or execute production backup/export, clone creation, hosted DB connection, remote DDL/DML, migration, restore, Auth/Storage mutation, project configuration change, Cloudflare deployment, DNS/secrets change, or production deployment. Separate explicit authorization remains mandatory.
