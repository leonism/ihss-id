-- IHSS baseline 001: enum types.
-- One enum per concern; do not reuse an enum because two concepts share a label.

CREATE TYPE equipment_status AS ENUM (
  'PENDING_DELIVERY',
  'ON_DELIVERY',
  'DELIVERED',
  'INSTALLATION',
  'FUNCTIONAL_TEST',
  'TRAINING',
  'HANDOVER',
  'ACTIVE',
  'UNDER_MAINTENANCE',
  'DOWNTIME',
  'DECOMMISSIONED'
);

-- Shipment lifecycle is not the equipment lifecycle.
CREATE TYPE distribution_status AS ENUM ('ON_DELIVERY', 'SELESAI');

CREATE TYPE handover_status AS ENUM ('PENDING', 'SELESAI');

CREATE TYPE facility_type AS ENUM ('PUSKESMAS', 'RSUD', 'RSIA', 'RS_RUJUKAN', 'KLINIK');

CREATE TYPE ticket_status AS ENUM ('PENDING', 'ON_PROGRESS', 'SELESAI');

CREATE TYPE ticket_fault AS ENUM ('HARDWARE', 'SOFTWARE', 'POWER_BATTERY', 'OTHER');

CREATE TYPE followup_action AS ENUM ('SERVICE', 'RETURN', 'DISKUSI');

CREATE TYPE test_result AS ENUM ('LULUS', 'GAGAL', 'PENDING');

CREATE TYPE training_status AS ENUM (
  'MENUNGGU_JADWAL',
  'TERJADWAL',
  'LULUS',
  'GAGAL',
  'BELUM_DILAKSANAKAN'
);

CREATE TYPE pm_status AS ENUM ('BELUM_SELESAI', 'SELESAI');

CREATE TYPE downtime_status AS ENUM ('ON_PROGRESS', 'RESOLVED');

CREATE TYPE trigger_type AS ENUM ('MANUAL', 'AUTO_SLA');

CREATE TYPE notif_type AS ENUM (
  'PM_DUE',
  'TICKET_CREATED',
  'TICKET_RESPONDED',
  'TICKET_RESOLVED',
  'SLA_BREACH',
  'DELIVERY_ARRIVED',
  'HANDOVER_COMPLETE'
);

CREATE TYPE audit_action AS ENUM (
  'CREATE',
  'UPDATE',
  'DELETE',
  'STATUS_CHANGE',
  'LOGIN',
  'FILE_UPLOAD'
);

CREATE TYPE actor_type AS ENUM ('USER', 'SYSTEM');

-- Dinas Kesehatan may be assigned a whole province or one kab/kota.
CREATE TYPE jurisdiction_level AS ENUM ('PROVINCE', 'CITY');
