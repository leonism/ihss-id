-- Logical V022
CREATE TABLE equipment_status_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  equipment_id UUID NOT NULL REFERENCES equipment(id),
  changed_by UUID REFERENCES users(id),
  actor_type actor_type NOT NULL DEFAULT 'USER',
  from_status VARCHAR(50),
  to_status VARCHAR(50) NOT NULL,
  reason TEXT,
  reference_type VARCHAR(50),
  reference_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_esh_equipment_created ON equipment_status_history(equipment_id, created_at);
ALTER TABLE equipment_status_history ENABLE ROW LEVEL SECURITY;
