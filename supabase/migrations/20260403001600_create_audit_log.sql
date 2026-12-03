-- Logical V016
CREATE TABLE audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id),
  actor_type actor_type NOT NULL DEFAULT 'USER',
  action VARCHAR(50) NOT NULL,
  table_name VARCHAR(100) NOT NULL,
  record_id UUID NOT NULL,
  before_data JSONB,
  after_data JSONB,
  ip_address INET,
  user_agent TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_audit_table_record ON audit_log(table_name, record_id, created_at);
CREATE INDEX idx_audit_created_at ON audit_log(created_at);
ALTER TABLE audit_log ENABLE ROW LEVEL SECURITY;
