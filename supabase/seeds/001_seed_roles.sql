-- Baseline roles (idempotent pattern; adjust IDs/permissions as needed)
INSERT INTO roles (role_name, display_name, permissions) VALUES
('FACILITY_ADMIN','Facility Admin','{}'::jsonb),
('FIELD_ENGINEER','Field Engineer','{}'::jsonb),
('PLATFORM_ADMIN','Platform Admin','{}'::jsonb),
('DINAS_KESEHATAN','Dinas Kesehatan','{}'::jsonb),
('KEMENKES','Kemenkes','{}'::jsonb)
ON CONFLICT (role_name) DO NOTHING;
