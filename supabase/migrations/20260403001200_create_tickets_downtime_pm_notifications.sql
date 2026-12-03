-- Logical V012-V015
CREATE TABLE fault_tickets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_number VARCHAR(50) UNIQUE NOT NULL,
  equipment_id UUID NOT NULL REFERENCES equipment(id),
  facility_id UUID NOT NULL REFERENCES facilities(id),
  fault_type ticket_fault NOT NULL,
  description TEXT NOT NULL,
  admin_name VARCHAR(200),
  admin_phone VARCHAR(20),
  evidence_file_url TEXT,
  status ticket_status NOT NULL DEFAULT 'PENDING',
  follow_up_action followup_action,
  follow_up_note TEXT,
  sla_deadline TIMESTAMPTZ,
  responded_at TIMESTAMPTZ,
  resolved_at TIMESTAMPTZ,
  ba_penyelesaian_url TEXT,
  created_by UUID REFERENCES users(id),
  assigned_to UUID REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE ticket_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_id UUID NOT NULL REFERENCES fault_tickets(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id),
  message TEXT NOT NULL,
  attachment_url TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE downtime_records (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  equipment_id UUID NOT NULL REFERENCES equipment(id),
  facility_id UUID NOT NULL REFERENCES facilities(id),
  ticket_id UUID REFERENCES fault_tickets(id),
  trigger_type trigger_type NOT NULL DEFAULT 'MANUAL',
  status downtime_status NOT NULL DEFAULT 'ON_PROGRESS',
  follow_up_note TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  resolve_date TIMESTAMPTZ,
  resolved_hours NUMERIC(10,2),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE maintenance_schedules (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  equipment_id UUID NOT NULL REFERENCES equipment(id),
  facility_id UUID NOT NULL REFERENCES facilities(id),
  due_date DATE NOT NULL,
  maintenance_type VARCHAR(100) NOT NULL DEFAULT 'Overhaul',
  status pm_status NOT NULL DEFAULT 'BELUM_SELESAI',
  counter INTEGER NOT NULL DEFAULT 1,
  execution_date DATE,
  proof_doc_url TEXT,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  type notif_type NOT NULL,
  title VARCHAR(200) NOT NULL,
  body TEXT NOT NULL,
  reference_id UUID,
  reference_type VARCHAR(50),
  is_read BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
