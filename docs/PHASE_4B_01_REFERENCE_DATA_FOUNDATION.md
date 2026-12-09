# Phase 4B-01: Reference Data Read Foundation

**Status:** Implementation slice. Repository-only changes; disposable GitHub Actions runners are the validation environment. This document does not authorize hosted Supabase or production changes.

## 1. Objective

Make the approved reference-data read surface usable by authenticated IHSS roles while retaining caller-JWT authorization and database RLS as the final visibility boundary. This slice prepares the equipment registry to consume consistent facility, region, and equipment-category references.

## 2. Scope

| Capability | Delivered behaviour |
|---|---|
| Region directory | Existing GET /api/v1/regions, strict search and pagination; no claim that the current seed is a complete BPS dataset |
| Facility directory | Existing GET /api/v1/facilities, RLS-scoped pagination and search, with a linked region summary |
| Facility detail | GET /api/v1/facilities/{id}; UUID validation; caller-JWT/RLS query; one response shape for missing and RLS-hidden rows |
| Equipment categories | Paginated GET /api/v1/equipment-categories; strict query validation; stable ordering; caller-JWT/RLS query |
| User experience | Bilingual read-only directory for regions, facilities and categories, plus facility detail view; loading, refreshing, empty, no-results, error, forbidden, offline and stale-data handling |
| Navigation | Reference-data link and route guard use the reference.read session permission; API permission and RLS remain authoritative |

## 3. Security invariants

1. requireIdentity and requirePermission(reference.read) run before every new API query.
2. Reads use createSupabaseServerClient(event), preserving the authenticated caller's JWT. No service-role client or SECURITY DEFINER read shortcut is introduced.
3. The facilities RLS policy decides which facilities are visible. A facility outside the caller's scope and a nonexistent facility both return 404 NOT_FOUND.
4. Regions and equipment categories remain readable only through the existing active-user RLS policies.
5. No new mutation, role bypass, schema grant, seed import, or privileged operation is added.

## 4. Data-source limitations

- The five region records in the repository are development/UAT samples, not the national geography dataset.
- OD-03 remains blocked until an approved BPS release, checksum, effective date, data owner and import validation report are supplied.
- No synthetic region, facility or category values are presented as official programme data.
- Facility list/detail content is constrained by the caller's permitted facility scope.

## 5. Deliberate non-goals

- Facility create/update/deactivation and category create/update.
- Region editing or BPS import.
- Equipment CRUD, status transitions, QR generation or equipment history.
- Hosted Supabase migration, schema reconciliation, Auth/Storage changes, backup/restore, Cloudflare deployment or production data changes.

These belong to later approved slices and decisions.

## 6. Acceptance

- [ ] Both new read routes require reference.read, validate input, use the caller JWT, return the canonical response envelope and hide database details.
- [ ] Facility detail cannot distinguish a missing record from a row hidden by RLS.
- [ ] Region, facility and category lists are server-paginated and stable-sorted.
- [ ] The UI preserves rows after a failed refresh and clearly labels stale data.
- [ ] Empty and no-results states are distinct; forbidden and offline recovery are clear.
- [ ] Role guard and link visibility are not treated as substitutes for API permission and RLS.
- [ ] pgTAP proves active-user reference visibility and inactive-user denial.
- [ ] All six repository CI gates pass on the exact PR head.
