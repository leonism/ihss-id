-- IHSS baseline 005: distribution batches and their equipment items.

CREATE TABLE distributions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_code VARCHAR(50) NOT NULL UNIQUE,
  resi_number VARCHAR(100) NOT NULL,
  carrier VARCHAR(100),
  facility_id UUID NOT NULL REFERENCES facilities(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  dispatch_date DATE NOT NULL,
  estimated_delivery_date DATE,
  actual_delivery_date DATE,
  status distribution_status NOT NULL DEFAULT 'ON_DELIVERY',
  receiver_name VARCHAR(200),
  receiver_jabatan VARCHAR(100),
  receiver_phone VARCHAR(20),
  receiver_email VARCHAR(200),
  receiver_notes TEXT,
  receipt_object_path TEXT,
  created_by UUID NOT NULL REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT distributions_receipt_dates CHECK (
    actual_delivery_date IS NULL OR actual_delivery_date >= dispatch_date
  )
);

CREATE INDEX idx_dist_facility_status ON distributions (facility_id, status);
CREATE INDEX idx_dist_status_dispatch ON distributions (status, dispatch_date);

CREATE TABLE distribution_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  distribution_id UUID NOT NULL REFERENCES distributions(id) ON UPDATE CASCADE ON DELETE CASCADE,
  equipment_id UUID NOT NULL UNIQUE REFERENCES equipment(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_dist_items_distribution ON distribution_items (distribution_id);
