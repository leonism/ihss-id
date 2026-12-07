-- IHSS baseline 007: fault tickets, thread messages, downtime, PM, notifications.

CREATE SEQUENCE fault_ticket_number_seq;
CREATE SEQUENCE downtime_record_code_seq;

CREATE TABLE fault_tickets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_number VARCHAR(20) NOT NULL UNIQUE
    DEFAULT ('#' || to_char(now(), 'YYYYMMDD') || lpad(nextval('fault_ticket_number_seq')::text, 3, '0')),
  equipment_id UUID NOT NULL REFERENCES equipment(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  facility_id UUID NOT NULL REFERENCES facilities(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  reported_by UUID NOT NULL REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  fault_type ticket_fault NOT NULL,
  description TEXT NOT NULL,
  admin_name VARCHAR(200) NOT NULL,
  admin_phone VARCHAR(20) NOT NULL,
  evidence_object_path TEXT,
  status ticket_status NOT NULL DEFAULT 'PENDING',
  follow_up_action followup_action,
  follow_up_note TEXT,
  ba_penyelesaian_object_path TEXT,
  assigned_to UUID REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  sla_deadline TIMESTAMPTZ NOT NULL DEFAULT (now() + INTERVAL '24 hours'),
  responded_at TIMESTAMPTZ,
  resolved_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT fault_tickets_resolution_order CHECK (
    resolved_at IS NULL OR resolved_at >= created_at
  )
);

CREATE INDEX idx_ticket_facility_status ON fault_tickets (facility_id, status);
CREATE INDEX idx_ticket_sla ON fault_tickets (sla_deadline, status) WHERE status = 'PENDING';
CREATE INDEX idx_ticket_assigned ON fault_tickets (assigned_to, status);
CREATE INDEX idx_ticket_equipment_status ON fault_tickets (equipment_id, status);

CREATE TABLE ticket_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_id UUID NOT NULL REFERENCES fault_tickets(id) ON UPDATE CASCADE ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  message TEXT NOT NULL,
  -- Stable Storage object path; never a signed URL.
  attachment_object_path TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_messages_ticket ON ticket_messages (ticket_id, created_at);

CREATE TABLE downtime_records (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  record_code VARCHAR(20) NOT NULL UNIQUE
    DEFAULT (to_char(now(), 'YYYYMM') || lpad(nextval('downtime_record_code_seq')::text, 4, '0')),
  equipment_id UUID NOT NULL REFERENCES equipment(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  facility_id UUID NOT NULL REFERENCES facilities(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  ticket_id UUID NOT NULL REFERENCES fault_tickets(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  status downtime_status NOT NULL DEFAULT 'ON_PROGRESS',
  problem_type TEXT NOT NULL,
  follow_up_action TEXT,
  follow_up_note TEXT,
  trigger_type trigger_type NOT NULL DEFAULT 'MANUAL',
  resolve_date DATE,
  resolved_hours NUMERIC(10,2),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT downtime_resolution_fields CHECK (
    (status = 'ON_PROGRESS' AND resolve_date IS NULL AND resolved_hours IS NULL)
    OR (status = 'RESOLVED' AND resolve_date IS NOT NULL AND resolved_hours IS NOT NULL)
  )
);

-- At most one unresolved downtime per equipment. This is the database-level
-- duplicate guard, independent of job retries.
CREATE UNIQUE INDEX downtime_one_active_per_equipment
  ON downtime_records (equipment_id)
  WHERE status = 'ON_PROGRESS';
CREATE INDEX idx_downtime_equipment ON downtime_records (equipment_id, status);
CREATE INDEX idx_downtime_facility ON downtime_records (facility_id, status);
CREATE INDEX idx_downtime_ticket ON downtime_records (ticket_id);

CREATE TABLE maintenance_schedules (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  equipment_id UUID NOT NULL REFERENCES equipment(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  facility_id UUID NOT NULL REFERENCES facilities(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  maintenance_type VARCHAR(100) NOT NULL DEFAULT 'Overhaul',
  counter INTEGER NOT NULL DEFAULT 1,
  due_date DATE NOT NULL,
  status pm_status NOT NULL DEFAULT 'BELUM_SELESAI',
  actual_date DATE,
  proof_doc_object_path TEXT,
  completed_by UUID REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT pm_counter_positive CHECK (counter > 0),
  CONSTRAINT pm_completion_fields CHECK (
    (status = 'BELUM_SELESAI' AND actual_date IS NULL)
    OR (status = 'SELESAI' AND actual_date IS NOT NULL AND proof_doc_object_path IS NOT NULL)
  ),
  CONSTRAINT pm_cycle_unique UNIQUE (equipment_id, counter)
);

CREATE INDEX idx_pm_due_date ON maintenance_schedules (due_date, status) WHERE status = 'BELUM_SELESAI';
CREATE INDEX idx_pm_equipment_counter ON maintenance_schedules (equipment_id, counter DESC);
CREATE INDEX idx_pm_facility ON maintenance_schedules (facility_id, status, due_date);

CREATE TABLE notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON UPDATE CASCADE ON DELETE CASCADE,
  type notif_type NOT NULL,
  title VARCHAR(200) NOT NULL,
  body TEXT NOT NULL,
  reference_id UUID,
  reference_type VARCHAR(50),
  -- Idempotency for job- and event-driven fan-out.
  dedupe_key VARCHAR(200) UNIQUE,
  is_read BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_notifications_user ON notifications (user_id, is_read, created_at DESC);
