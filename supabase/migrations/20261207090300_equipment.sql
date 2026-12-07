-- IHSS baseline 004: equipment categories and the equipment core registry.

CREATE TABLE equipment_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category_name VARCHAR(100) NOT NULL UNIQUE,
  description TEXT,
  maintenance_interval_days INTEGER NOT NULL DEFAULT 180,
  default_maintenance_type VARCHAR(100) NOT NULL DEFAULT 'Overhaul',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT equipment_categories_interval_positive CHECK (maintenance_interval_days > 0)
);

CREATE TABLE equipment (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_code VARCHAR(50) NOT NULL,
  serial_number VARCHAR(100) NOT NULL UNIQUE,
  product_name VARCHAR(200) NOT NULL,
  category_id UUID NOT NULL REFERENCES equipment_categories(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  facility_id UUID REFERENCES facilities(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  status equipment_status NOT NULL DEFAULT 'PENDING_DELIVERY',
  manufacturer VARCHAR(100),
  manufacture_date DATE,
  warranty_expiry DATE,
  aspak_registered BOOLEAN NOT NULL DEFAULT false,
  qr_code_object_path TEXT,
  last_maintenance_at TIMESTAMPTZ,
  maintenance_counter INTEGER NOT NULL DEFAULT 0,
  notes TEXT,
  -- Write-only input for the transition trigger; cleared by that trigger.
  status_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT equipment_maintenance_counter_non_negative CHECK (maintenance_counter >= 0),
  CONSTRAINT equipment_warranty_after_manufacture CHECK (
    warranty_expiry IS NULL OR manufacture_date IS NULL OR warranty_expiry >= manufacture_date
  )
);

CREATE INDEX idx_equipment_serial ON equipment (serial_number);
CREATE INDEX idx_equipment_facility_status ON equipment (facility_id, status);
CREATE INDEX idx_equipment_status ON equipment (status);
CREATE INDEX idx_equipment_category ON equipment (category_id);
CREATE INDEX idx_equipment_product_code ON equipment (product_code);
CREATE INDEX idx_fts_equipment ON equipment
  USING GIN (to_tsvector('simple', product_name || ' ' || serial_number || ' ' || product_code));
