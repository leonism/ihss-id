-- Logical V016a
CREATE TABLE engineer_facility_assignments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  facility_id UUID NOT NULL REFERENCES facilities(id),
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  assigned_by UUID REFERENCES users(id),
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, facility_id)
);
CREATE INDEX idx_efa_user_active ON engineer_facility_assignments(user_id, is_active);
CREATE INDEX idx_efa_facility_active ON engineer_facility_assignments(facility_id, is_active);
ALTER TABLE engineer_facility_assignments ENABLE ROW LEVEL SECURITY;
