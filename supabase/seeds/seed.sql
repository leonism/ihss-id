-- Local seed entry point used by `supabase db reset`.
-- UAT fixtures are local-only. Production reference data is applied separately.

\ir 001_seed_regions.sql
\ir 002_seed_roles.sql
\ir 003_seed_equipment_categories.sql
\ir 004_seed_facilities_uat.sql
\ir 005_seed_users_uat.sql
\ir 006_seed_fixtures_uat.sql
