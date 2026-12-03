-- Logical V002/V003
CREATE TABLE regions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  province_name VARCHAR(100) NOT NULL,
  province_code VARCHAR(10) NOT NULL,
  city_name VARCHAR(100) NOT NULL,
  city_code VARCHAR(10),
  district_name VARCHAR(100),
  district_code VARCHAR(10),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE facilities (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  facility_code VARCHAR(50) UNIQUE NOT NULL,
  name VARCHAR(200) NOT NULL,
  facility_type facility_type NOT NULL,
  region_id UUID NOT NULL REFERENCES regions(id),
  address TEXT,
  phone VARCHAR(20),
  email VARCHAR(200),
  aspak_code VARCHAR(50),
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_facilities_region ON facilities(region_id);
