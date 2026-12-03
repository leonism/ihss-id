-- Logical V005/V006
CREATE TABLE equipment_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category_name VARCHAR(100) NOT NULL,
  description TEXT,
  maintenance_interval_days INTEGER NOT NULL DEFAULT 180,
  default_maintenance_type VARCHAR(100) NOT NULL DEFAULT 'Overhaul',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE equipment (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id UUID REFERENCES equipment_categories(id),
  facility_id UUID REFERENCES facilities(id),
  product_name VARCHAR(200) NOT NULL,
  product_code VARCHAR(100),
  serial_number VARCHAR(100) UNIQUE,
  brand VARCHAR(100),
  model VARCHAR(100),
  status equipment_status NOT NULL DEFAULT 'PENDING_DELIVERY',
  aspak_registered BOOLEAN NOT NULL DEFAULT false,
  last_maintenance_at TIMESTAMPTZ,
  maintenance_counter INTEGER NOT NULL DEFAULT 0,
  qr_code_url TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_equipment_facility_status ON equipment(facility_id, status);
CREATE INDEX idx_equipment_serial ON equipment(serial_number);
