# Phase 3.3-D Approval and Provenance Specification

**Status:** Offline verifier implemented. No real owner trust anchor is configured and no live operation is authorized or performed.

## Purpose and boundaries

Three records are independent: pre-operation approval, a versioned backup manifest, and post-operation provenance. A green synthetic CI result is not owner approval or production recovery evidence.

This phase contains no hosted clone API, production backup export, remote database connection, restore, Auth/Storage operation, Cloudflare deployment, DNS change, or secret provisioning.

## Ed25519 signature format

- Signed bytes are UTF-8 canonical JSON with object keys sorted lexicographically and array order preserved.
- Detached signature envelope: `algorithm`, `key_fingerprint_sha256`, `signature_base64`.
- The algorithm is Ed25519. The fingerprint is SHA-256 over DER SubjectPublicKeyInfo for the public key.
- Signatures must decode to exactly 64 bytes.
- Symlinks, invalid UTF-8, unsupported key types, malformed signatures, tampering, and secret-like manifest fields or values are rejected.

The fingerprint inside a signature envelope is not a trust anchor. Operators must obtain the approved fingerprint from an independent owner/security-controlled channel and verify it against the public key supplied to the verifier.

## Pre-operation approval

Manifest type: `ihss-operation-approval/v1`.

Required fields: `approval_type`, `approval_id`, `approved_by`, `operator`, `approved_at`, `expires_at`, `source_project_ref`, `target_project_ref`, `target_region`, `region_evidence_reference`, `operation_scope`, `change_reference`, `recovery_plan_reference`, `data_protection_reference`, `rollback_authority`, and `retention_policy_reference`.

The source and target refs are distinct 20-character lowercase project refs. Timestamps must be valid UTC ISO-8601. The validity window cannot exceed 30 days. Scopes must come from this exact allowlist: `backup:export`, `clone:create`, `clone:read-only-verify`, `restore:execute`, `project:configure`, `auth:modify`, `storage:modify`, `cloudflare:deploy`. Unknown scopes, duplicates, wildcard scopes, expiry, or source/target/region/scope mismatch fail closed.

The current clone-verification runner is pinned in code to `clone:read-only-verify`. It cannot be elevated through an environment variable. A read-only verification approval cannot authorize clone creation, backup export, restore, or configuration changes.

The expected region must be independently obtained from authoritative project metadata or a separately controlled owner record. Do not copy the region from the manifest and pass it back as the expected value.

## Post-operation provenance

Manifest type: `ihss-clone-provenance/v1`.

Required fields include `source_project_ref`, `clone_project_ref`, `approved_clone_project_ref`, `owner_approval_reference`, `clone_created_at`, `region`, `region_evidence_reference`, `backup_manifest_sha256`, `backup_provenance_reference`, `restore_rehearsal_reference`, `responsible_operator`, and `result=completed`.

Legacy alias fields remain present to preserve compatibility with the Phase 3.3-C structural validator. The backup digest aliases must match. The `owner_approval_reference` must equal the `approval_id` in the verified pre-operation approval, and the verifier checks both detached signatures under the same trusted key. Structural provenance without a detached valid signature is not owner-attested evidence.

## Trusted-key status

The repository contains no owner private key and no real owner public-key trust anchor. CI uses ephemeral keys only for synthetic tests. Live operations remain MANUAL_REQUIRED / NOT_VERIFIED until the project owner/security owner independently verifies the public-key fingerprint, documents custody, rotation, compromise/revocation handling, and supplies operation-specific signed evidence.

Never commit owner private keys, real signed approvals, credentials, or trust material to Git.

## CLI examples

~~~bash
node scripts/phase-3-3-d-evidence.mjs fingerprint --public-key /secure/owner-public.pem
node scripts/phase-3-3-d-evidence.mjs sign-document --manifest /secure/approval.json --private-key /secure/owner-private.pem --output /secure/approval.sig.json
node scripts/phase-3-3-d-evidence.mjs verify-approval --manifest /secure/approval.json --signature /secure/approval.sig.json --trusted-public-key /secure/owner-public.pem --trusted-fingerprint <verified-fingerprint> --source-ref <source-ref> --target-ref <target-ref> --region <independently-verified-region> --scope clone:read-only-verify
~~~

Use `verify-provenance` for post-operation provenance. Missing trust material returns MANUAL_REQUIRED with a non-zero exit code.

## Status semantics

- PASS: the stated offline checks passed, not a production-readiness claim.
- FAIL: malformed, mismatched, expired, tampered, or corrupt evidence.
- MANUAL_REQUIRED: required owner/security/DBA decision or trust material is missing.
- NOT_VERIFIED: insufficient evidence.
- NOT_APPLICABLE: formally excluded from an approved scope.

The verifier does not provide an atomic single-use approval registry, online revocation lookup, or cross-operator lock. It cannot establish a signer's legal authority or independently discover provider region. These remain prerequisites for privileged hosted automation. A signature does not replace owner, security, privacy, DBA, maintenance-window, or rollback approval.
