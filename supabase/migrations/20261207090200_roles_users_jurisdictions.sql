-- IHSS baseline 003: roles, user profiles, and Dinas jurisdiction assignments.
-- Identity/password is Supabase Auth only (ADR 0004). This schema stores no password.

CREATE TABLE roles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  role_name VARCHAR(50) NOT NULL UNIQUE,
  display_name VARCHAR(100) NOT NULL,
  -- Informational mirror of the fixed permission matrix. Authorization is
  -- enforced by RLS + app middleware, never by trusting this JSON alone.
  permissions JSONB NOT NULL DEFAULT '{}'::jsonb,
  is_system BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT roles_name_known CHECK (role_name IN (
    'FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES'
  ))
);

CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  auth_user_id UUID NOT NULL UNIQUE,
  facility_id UUID REFERENCES facilities(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  region_id UUID REFERENCES regions(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  role_id UUID NOT NULL REFERENCES roles(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  username VARCHAR(100) NOT NULL UNIQUE,
  full_name VARCHAR(200) NOT NULL,
  email VARCHAR(200) NOT NULL UNIQUE,
  phone VARCHAR(20),
  is_first_login BOOLEAN NOT NULL DEFAULT true,
  is_active BOOLEAN NOT NULL DEFAULT true,
  last_login_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT users_email_format CHECK (position('@' IN email) > 1)
);

CREATE INDEX idx_users_auth_user_id ON users (auth_user_id);
CREATE INDEX idx_users_facility_id ON users (facility_id);
CREATE INDEX idx_users_region_id ON users (region_id);
CREATE INDEX idx_users_role_id ON users (role_id);

-- Explicit Dinas Kesehatan jurisdiction. A PROVINCE row covers every kab/kota
-- in that province; a CITY row covers exactly one regions row.
CREATE TABLE user_jurisdictions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON UPDATE CASCADE ON DELETE CASCADE,
  level jurisdiction_level NOT NULL,
  province_code VARCHAR(10) NOT NULL,
  region_id UUID REFERENCES regions(id) ON UPDATE CASCADE ON DELETE CASCADE,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT user_jurisdictions_shape CHECK (
    (level = 'PROVINCE' AND region_id IS NULL)
    OR (level = 'CITY' AND region_id IS NOT NULL)
  )
);

CREATE UNIQUE INDEX user_jurisdictions_province_uidx
  ON user_jurisdictions (user_id, province_code)
  WHERE level = 'PROVINCE';
CREATE UNIQUE INDEX user_jurisdictions_city_uidx
  ON user_jurisdictions (user_id, region_id)
  WHERE level = 'CITY';
CREATE INDEX user_jurisdictions_active_idx ON user_jurisdictions (user_id, is_active);
