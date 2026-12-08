# IHSS Seed Data Specification

> **Canonical source for:** seed groups, environment rules, idempotency, Auth-compatible provisioning, and seed verification.
> **Procedures:** [`MIGRATION.md`](MIGRATION.md). **Schema:** [`ERD.md`](ERD.md).

## 1. Principles

1. Reference data is real and approved; fixture data is synthetic and clearly labelled.
2. Every seed is idempotent: running it twice produces the same state and no duplicate rows.
3. A seed never invents a credential, a national dataset, or a real facility.
4. Production never receives UAT users, passwords, or fixtures.
5. Seeds never bypass lifecycle gates to create a state the application could not reach. Terminal fixture states are inserted directly only in local/UAT, and the gate tests prove the gates separately.
6. Auth identities are created through Supabase Auth, not by inserting a password hash into `users`.

## 2. Seed Groups

| Group | Files | Environments | Contents | Idempotency key |
|---|---|---|---|---|
| Reference | `001_seed_regions.sql`, `002_seed_roles.sql`, `003_seed_equipment_categories.sql` | Local, dev, UAT, production | 5 roles; 5 sample regions; 3 categories | Fixed UUIDs + `ON CONFLICT (id) DO NOTHING` |
| UAT facilities | `004_seed_facilities_uat.sql` | Local, dev, UAT only | 10 synthetic facilities across 5 regions | Fixed UUIDs + `ON CONFLICT (id) DO NOTHING` |
| UAT users | `005_seed_users_uat.sql` | Local, dev, UAT only | 9 Auth users + 9 profiles + jurisdictions + assignments | Fixed UUIDs + `ON CONFLICT (id) DO NOTHING` |
| UAT fixtures | `006_seed_fixtures_uat.sql` | Local, dev, UAT only | 20 equipment, 6 distributions, 5 tickets, 10 PM schedules | Fixed UUIDs + `ON CONFLICT (id) DO NOTHING`; PM successors keyed by `(equipment_id, counter)` |
| Local entry | `seed.sql` | Local reset only | Includes 001–006 | `supabase db reset` |

**Production reference data is not the five sample regions.** The national BPS geography snapshot is imported from an approved source (OD-03) before go-live. The five seeded regions are a development sample, not a national claim.

## 3. Environment Matrix

| Environment | 001–003 | 004–006 | Bootstrap script | National BPS import |
|---|---|---|---|---|
| Local (`supabase start`) | Yes | Yes | Optional | No |
| Development | Yes | Yes | Yes | No |
| UAT | Yes | Yes | Yes | Partial, approved test regions |
| Production | Yes | **Never** | Yes | Yes |

Guards:

- `005_seed_users_uat.sql` raises `Refusing to seed UAT identities into production` when the database name contains `prod`.
- `seed.sql` is referenced only by local reset. Shared environments apply explicit files, never `seed.sql`.
- The bootstrap script refuses a production URL unless `BOOTSTRAP_ALLOW_PRODUCTION=true` (ADR 0009).

## 4. Idempotency Rules

| Object | Rule |
|---|---|
| Regions | Fixed UUID, `ON CONFLICT (id) DO NOTHING` |
| Roles | Fixed UUID, `ON CONFLICT (id) DO NOTHING`; `role_name` unique |
| Categories | Fixed UUID, `ON CONFLICT (id) DO NOTHING`; name unique |
| Facilities | Fixed UUID, `ON CONFLICT (id) DO NOTHING`; code unique |
| Auth users | Fixed UUID, `ON CONFLICT (id) DO NOTHING` |
| Profiles | Fixed UUID, `ON CONFLICT (id) DO NOTHING`; `auth_user_id`, `username`, `email` unique |
| Jurisdictions | Unique partial indexes on province/city; `ON CONFLICT DO NOTHING` |
| Assignments | Unique `(user_id, facility_id)`; `ON CONFLICT DO NOTHING` |
| Equipment | Fixed UUID + unique serial; `ON CONFLICT (id) DO NOTHING` |
| Distributions | Fixed UUID + unique batch; `ON CONFLICT (id) DO NOTHING` |
| Tickets | Fixed UUID + unique ticket number; `ON CONFLICT (id) DO NOTHING` |
| PM schedules | Unique `(equipment_id, counter)`; `ON CONFLICT DO NOTHING` |

A seed that inserts without a conflict clause is a defect. It will fail on the second run and break `db reset` verification.

## 5. Auth-Compatible Provisioning

There are two paths and they are not interchangeable:

### 5.1 Local and UAT seeds

Local Supabase allows direct `auth.users` inserts. The UAT seed uses:

- fixed Auth UUIDs (`90000000-…`),
- `encrypted_password = extensions.crypt(password, extensions.gen_salt('bf'))`,
- `email_confirmed_at = now()`,
- `raw_app_meta_data = {"provider":"email","providers":["email"]}`,
- matching `users.auth_user_id`.

Password is `UATtest@2026`, rotated after every UAT cycle. It is a test credential, committed intentionally, and must never exist in a production project.

### 5.2 Production and shared environments

Direct `auth.users` inserts are not the supported path. Use:

1. The bootstrap script for the first super-admin (ADR 0009).
2. The Admin API (or the application's invite flow) for every other user.
3. A job or script that upserts the `users` profile from the Auth user id.

Never copy `005_seed_users_uat.sql` into a shared environment. Never commit a production password.

## 6. Verification

Static gates (available now):

| Check | Method | Expected |
|---|---|---|
| Every seed insert has conflict handling | `grep` review | 100% |
| UAT guard present | Inspect seed 005 | Raises on production |
| Fixed UUIDs unique | Script/scan | No duplicates |
| Foreign keys resolve | Ordered insert + static scan | No undefined target |
| Seed facts match docs | Count comparison | 5 regions, 5 roles, 10 facilities, 9 users, 20 equipment |

Executed gates (blocked until Docker + Supabase CLI):

```bash
supabase db reset
# Run seeds a second time.
psql "$LOCAL_DB_URL" -f supabase/seeds/001_seed_regions.sql
# ... repeat each seed
# Row counts must not change.
```

Expected counts after `db reset`:

| Table | Rows |
|---|---|
| `roles` | 5 |
| `regions` | 5 |
| `facilities` | 10 |
| `users` | 9 |
| `equipment` | 20 |
| `distributions` | 6 |
| `distribution_items` | 6 |
| `fault_tickets` | 5 |
| `maintenance_schedules` | 12 (10 base + 2 successors) |

No count is claimed as verified yet. See [`IMPLEMENTATION_READINESS.md`](IMPLEMENTATION_READINESS.md).

## 7. Adding a Seed

1. Decide the group: reference, UAT, or one-off script.
2. Use fixed UUIDs in a reserved range; never `gen_random_uuid()` for seeded rows.
3. Add an `ON CONFLICT` clause.
4. Add the environment guard if the file contains synthetic or credential data.
5. Update the expected counts in §6 and the readiness evidence.
6. Run the seed twice in the same database; the second run must be a no-op.

## 8. Known Gaps

1. The national BPS snapshot is not present (OD-03).
2. The super-admin bootstrap script is implemented (`scripts/bootstrap-super-admin.mjs`) and runs manually; it has no automated runtime proof.
3. Seeds run twice in the CI database job; counts below are authored expectations, not locally verified.
4. Production Auth invite provisioning is specified, not implemented.
5. Seed files do not include guidance documents or file objects; those are uploaded through the application.
