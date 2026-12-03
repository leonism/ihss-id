-- Logical V007-V011
CREATE TABLE distributions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  facility_id UUID NOT NULL REFERENCES facilities(id),
  resi_number VARCHAR(100),
  dispatch_date DATE,
  estimated_delivery_date DATE,
  actual_delivery_date DATE,
  status equipment_status NOT NULL DEFAULT 'ON_DELIVERY',
  notes TEXT,
  created_by UUID REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE distribution_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  distribution_id UUID NOT NULL REFERENCES distributions(id) ON DELETE CASCADE,
  equipment_id UUID NOT NULL UNIQUE REFERENCES equipment(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE functional_tests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  equipment_id UUID NOT NULL UNIQUE REFERENCES equipment(id),
  facility_id UUID NOT NULL REFERENCES facilities(id),
  installation_date DATE,
  installation_result test_result,
  installation_doc_url TEXT,
  test_date DATE,
  test_result test_result,
  test_doc_url TEXT,
  verified_by UUID REFERENCES users(id),
  verified_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE trainings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  equipment_id UUID NOT NULL REFERENCES equipment(id),
  facility_id UUID NOT NULL REFERENCES facilities(id),
  trainer_name VARCHAR(200),
  scheduled_date DATE,
  actual_date DATE,
  status training_status NOT NULL DEFAULT 'MENUNGGU_JADWAL',
  training_doc_url TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE handovers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  equipment_id UUID NOT NULL UNIQUE REFERENCES equipment(id),
  facility_id UUID NOT NULL REFERENCES facilities(id),
  status VARCHAR(50) NOT NULL DEFAULT 'PENDING',
  sttb_url TEXT,
  basto_url TEXT,
  ba_aspak_url TEXT,
  completed_at TIMESTAMPTZ,
  completed_by UUID REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
