-- IHSS baseline 006: functional-test attempts (history kept, one row per attempt).
-- A failed test is a fact, not an overwritten field. The accepted/current state
-- is the latest verified LULUS attempt; lifecycle gates read that.

CREATE TABLE functional_tests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_code VARCHAR(50) NOT NULL UNIQUE,
  equipment_id UUID NOT NULL REFERENCES equipment(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  facility_id UUID NOT NULL REFERENCES facilities(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  technician_id UUID REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  target_installation_date DATE,
  target_test_date DATE,
  actual_installation_date DATE,
  installation_result test_result,
  installation_doc_object_path TEXT,
  actual_test_date DATE,
  test_result test_result,
  test_doc_object_path TEXT,
  notes TEXT,
  verified_by UUID REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  verified_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT functional_tests_verified_pair CHECK (
    (verified_by IS NULL AND verified_at IS NULL)
    OR (verified_by IS NOT NULL AND verified_at IS NOT NULL)
  )
);

CREATE INDEX idx_ft_equipment_created ON functional_tests (equipment_id, created_at DESC);
CREATE INDEX idx_ft_facility_status ON functional_tests (facility_id, test_result);
CREATE INDEX idx_ft_equipment_accepted ON functional_tests (equipment_id, verified_at DESC)
  WHERE test_result = 'LULUS' AND verified_at IS NOT NULL;

CREATE TABLE trainings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_code VARCHAR(50) NOT NULL UNIQUE,
  equipment_id UUID NOT NULL REFERENCES equipment(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  facility_id UUID NOT NULL REFERENCES facilities(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  trainer_name VARCHAR(200),
  scheduled_date DATE,
  actual_date DATE,
  status training_status NOT NULL DEFAULT 'MENUNGGU_JADWAL',
  training_doc_object_path TEXT,
  notes TEXT,
  verified_by UUID REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  verified_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT trainings_verified_pair CHECK (
    (verified_by IS NULL AND verified_at IS NULL)
    OR (verified_by IS NOT NULL AND verified_at IS NOT NULL)
  ),
  CONSTRAINT trainings_completion_required CHECK (
    status NOT IN ('LULUS', 'GAGAL') OR actual_date IS NOT NULL
  )
);

CREATE INDEX idx_trainings_equipment_created ON trainings (equipment_id, created_at DESC);
CREATE INDEX idx_trainings_facility_status ON trainings (facility_id, status);

CREATE TABLE handovers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_code VARCHAR(50) NOT NULL UNIQUE,
  equipment_id UUID NOT NULL UNIQUE REFERENCES equipment(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  facility_id UUID NOT NULL REFERENCES facilities(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  status handover_status NOT NULL DEFAULT 'PENDING',
  -- Stable Storage object paths (bucket-relative). Signed URLs are generated
  -- at read time and never stored.
  sttb_object_path TEXT,
  basto_object_path TEXT,
  ba_aspak_object_path TEXT,
  completed_at TIMESTAMPTZ,
  verified_by UUID REFERENCES users(id) ON UPDATE CASCADE ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_handovers_facility_status ON handovers (facility_id, status);
