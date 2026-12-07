-- IHSS baseline 002: geographic reference and facilities.

CREATE TABLE regions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  province_name VARCHAR(100) NOT NULL,
  province_code VARCHAR(10) NOT NULL,
  city_name VARCHAR(100) NOT NULL,
  city_code VARCHAR(10),
  district_name VARCHAR(100),
  district_code VARCHAR(10),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT regions_province_code_format CHECK (province_code ~ '^[0-9]{2}$'),
  CONSTRAINT regions_city_code_format CHECK (city_code IS NULL OR city_code ~ '^[0-9]{4}$'),
  CONSTRAINT regions_district_code_format CHECK (district_code IS NULL OR district_code ~ '^[0-9]{6}$')
);

-- `regions` holds one row per BPS kab/kota. Province scope is derived from
-- province_code; district columns are optional detail for the same row.
CREATE UNIQUE INDEX regions_city_code_uidx
  ON regions (city_code)
  WHERE city_code IS NOT NULL;
CREATE INDEX regions_province_code_idx ON regions (province_code);
CREATE INDEX regions_name_idx ON regions (province_name, city_name);

CREATE TABLE facilities (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  facility_code VARCHAR(50) NOT NULL UNIQUE,
  name VARCHAR(200) NOT NULL,
  facility_type facility_type NOT NULL,
  region_id UUID NOT NULL REFERENCES regions(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  address TEXT,
  phone VARCHAR(20),
  email VARCHAR(200),
  aspak_code VARCHAR(50),
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_facilities_region ON facilities (region_id);
CREATE UNIQUE INDEX facilities_aspak_code_uidx
  ON facilities (aspak_code)
  WHERE aspak_code IS NOT NULL;
CREATE INDEX idx_facilities_active_region ON facilities (is_active, region_id);
