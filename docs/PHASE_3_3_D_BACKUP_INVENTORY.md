# Phase 3.3-D Backup Inventory and Evidence Manifest

**Production status: Designed only.** Versioned inventory and offline integrity tooling are implemented. No production backup/export has been created.

## Inventory categories

A PostgreSQL dump alone is not a complete Supabase project backup. Inventory these components separately.

| Category | Inventory | Exclusions and caveats |
|---|---|---|
| database | Application dump, schema/version, target, capture time, row-count and integrity evidence | Dump creation does not prove restore correctness |
| roles-grants-extensions-config | App-owned roles, grants, default ACLs, extensions/versions and safe configuration | No passwords, connection strings, or secret values |
| auth-identities | Approved identity inventory/count and supported Auth recovery evidence | No password hashes, tokens, sessions, MFA seeds, or recovery codes in reports |
| storage-metadata | Bucket definitions, object listing, path, size, MIME and source checksum | Metadata is not object bytes; paths and identifiers are sensitive |
| storage-object-bytes | Each object byte artifact, size, SHA-256 and source reference | Database dump excludes object bytes; ETag is not assumed to be SHA-256 |
| migrations-seeds | Ordered migration versions, seed revision, repository commit and checksums | Migration history does not replace schema reconciliation |
| project-settings | Non-secret region, compute/version, network, SSL, Auth, Storage and Realtime settings | Record secret names/presence only, never secret values |
| edge-functions | Function names, source revisions/checksums, runtime and binding inventory | Re-provision secrets through approved secret management |
| external-integrations | Cloudflare Workers, Durable Objects, queues, cron, routes, DNS references and vendor integrations | No tokens, private keys, or account credentials |

## Version 1 manifest

Type: `ihss-backup-manifest/v1`; `schema_version: 1`.

Top-level fields: `manifest_type`, `schema_version`, `generated_at`, `target_id`, `postgres_major`, `summary`, `coverage`, and `assets`. Each asset records a relative path, category, byte size, and SHA-256 digest.

~~~json
{
  "path": "database/application.dump",
  "category": "database",
  "size_bytes": 123456,
  "sha256": "<64-lowercase-hex-digest>"
}
~~~

Paths must be relative and inside exactly one category folder. Absolute paths, traversal, duplicates, symlinks, unknown categories, unsafe filenames, unmanifested files, and non-regular files are rejected. Manifest/signature output files are kept outside the artifact directory.

Coverage status CREATED means only that an inventory artifact exists and has been checksummed. It does not prove the service was fully exported or can be restored. Categories without evidence remain NOT_VERIFIED.

## Integrity and confidentiality

The verifier checks manifest version, target ID, PostgreSQL major, category coverage, exact file set, path safety, sizes, SHA-256, signature, and external trust fingerprint. Changed, missing, extra, unmanifested, symlinked, corrupt, or wrong-target artifacts fail closed. Missing trusted signature material results in MANUAL_REQUIRED.

The verifier does not encrypt data. A checksum does not provide confidentiality, access control, completeness, or recoverability.

Before any real export, obtain written scope/data-owner approval; minimize and classify data; use approved encryption and named recipients; store encrypted copies in separately controlled locations; verify authorized decryption; record access/transfer/restore evidence; and apply retention/deletion only under approved retention and legal-hold rules.

Do not place production dumps, Auth data, Storage bytes, real approvals, trust anchors, private keys, secrets, or PII in Git or GitHub Actions artifacts. CI uses synthetic data only.

## Recovery evidence statuses

PASS, FAIL, MANUAL_REQUIRED, NOT_VERIFIED, NOT_APPLICABLE.

Database, roles/grants, Auth identities, Storage metadata, Storage object bytes, project settings, Edge Functions, and external integrations require separate evidence. A database restore cannot be used to claim Auth or Storage recovery.
