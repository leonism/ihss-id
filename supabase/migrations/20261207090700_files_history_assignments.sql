-- IHSS baseline 008: file metadata and equipment lifecycle history.

CREATE TABLE file_attachments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  uploaded_by UUID REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  bucket VARCHAR(100) NOT NULL,
  object_path TEXT NOT NULL,
  file_name VARCHAR(255) NOT NULL,
  mime_type VARCHAR(100) NOT NULL,
  size_bytes BIGINT NOT NULL,
  entity_type VARCHAR(50) NOT NULL,
  entity_id UUID NOT NULL,
  version INTEGER NOT NULL DEFAULT 1,
  is_current BOOLEAN NOT NULL DEFAULT true,
  checksum_sha256 VARCHAR(64),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT file_attachments_size_positive CHECK (size_bytes > 0),
  CONSTRAINT file_attachments_version_positive CHECK (version > 0),
  CONSTRAINT file_attachments_mime_allowed CHECK (mime_type IN (
    'application/pdf',
    'image/jpeg',
    'image/png',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  )),
  CONSTRAINT file_attachments_entity_type_allowed CHECK (entity_type IN (
    'EQUIPMENT', 'TICKET', 'PM', 'HANDOVER', 'DISTRIBUTION', 'TRAINING', 'UJI_FUNGSI'
  )),
  CONSTRAINT file_attachments_object_unique UNIQUE (bucket, object_path)
);

CREATE INDEX idx_file_attachments_entity ON file_attachments (entity_type, entity_id);
CREATE UNIQUE INDEX file_attachments_current_unique
  ON file_attachments (entity_type, entity_id, file_name)
  WHERE is_current;

CREATE TABLE equipment_status_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  equipment_id UUID NOT NULL REFERENCES equipment(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  changed_by UUID REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  actor_type actor_type NOT NULL DEFAULT 'USER',
  from_status equipment_status,
  to_status equipment_status NOT NULL,
  reason TEXT,
  reference_type VARCHAR(50),
  reference_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_esh_equipment_created ON equipment_status_history (equipment_id, created_at DESC);
CREATE INDEX idx_esh_reference ON equipment_status_history (reference_type, reference_id);

CREATE TABLE engineer_facility_assignments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON UPDATE CASCADE ON DELETE CASCADE,
  facility_id UUID NOT NULL REFERENCES facilities(id) ON UPDATE CASCADE ON DELETE CASCADE,
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  assigned_by UUID REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT efa_unique UNIQUE (user_id, facility_id)
);

CREATE INDEX idx_efa_user_active ON engineer_facility_assignments (user_id, is_active);
CREATE INDEX idx_efa_facility_active ON engineer_facility_assignments (facility_id, is_active);
