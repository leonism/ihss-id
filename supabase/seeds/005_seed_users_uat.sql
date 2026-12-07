-- Seed 005: nine UAT identities.
-- UAT ONLY. Never run against staging-after-UAT or production.
-- Passwords are handled by Supabase Auth; no local password hash is stored.

DO $$
BEGIN
  IF current_database() ILIKE '%prod%' THEN
    RAISE EXCEPTION 'Refusing to seed UAT identities into production';
  END IF;
END
$$;

-- Supabase Auth identities. Password: UATtest@2026 (rotate after each UAT cycle).
INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  ('00000000-0000-0000-0000-000000000000', '90000000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'uat-fa-001@ihss.test', extensions.crypt('UATtest@2026', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{"full_name":"UAT Facility Admin 1"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '90000000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'uat-fa-002@ihss.test', extensions.crypt('UATtest@2026', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{"full_name":"UAT Facility Admin 2"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '90000000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'uat-eng-001@ihss.test', extensions.crypt('UATtest@2026', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{"full_name":"UAT Field Engineer 1"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '90000000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'uat-eng-002@ihss.test', extensions.crypt('UATtest@2026', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{"full_name":"UAT Field Engineer 2"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '90000000-0000-0000-0000-000000000005', 'authenticated', 'authenticated', 'uat-admin-001@ihss.test', extensions.crypt('UATtest@2026', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{"full_name":"UAT Platform Admin 1"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '90000000-0000-0000-0000-000000000006', 'authenticated', 'authenticated', 'uat-admin-002@ihss.test', extensions.crypt('UATtest@2026', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{"full_name":"UAT Platform Admin 2"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '90000000-0000-0000-0000-000000000007', 'authenticated', 'authenticated', 'uat-dk-001@ihss.test', extensions.crypt('UATtest@2026', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{"full_name":"UAT Dinas Kesehatan 1"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '90000000-0000-0000-0000-000000000008', 'authenticated', 'authenticated', 'uat-dk-002@ihss.test', extensions.crypt('UATtest@2026', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{"full_name":"UAT Dinas Kesehatan 2"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '90000000-0000-0000-0000-000000000009', 'authenticated', 'authenticated', 'uat-kmk-001@ihss.test', extensions.crypt('UATtest@2026', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{"full_name":"UAT Kemenkes 1"}', now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO users (id, auth_user_id, facility_id, region_id, role_id, username, full_name, email, is_first_login)
VALUES
  ('a1000000-0000-0000-0000-000000000001', '90000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', NULL, (SELECT id FROM roles WHERE role_name = 'FACILITY_ADMIN'), 'UAT-FA-001', 'UAT Facility Admin 1', 'uat-fa-001@ihss.test', false),
  ('a1000000-0000-0000-0000-000000000002', '90000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000009', NULL, (SELECT id FROM roles WHERE role_name = 'FACILITY_ADMIN'), 'UAT-FA-002', 'UAT Facility Admin 2', 'uat-fa-002@ihss.test', false),
  ('a1000000-0000-0000-0000-000000000003', '90000000-0000-0000-0000-000000000003', NULL, '10000000-0000-0000-0000-000000000001', (SELECT id FROM roles WHERE role_name = 'FIELD_ENGINEER'), 'UAT-ENG-001', 'UAT Field Engineer 1', 'uat-eng-001@ihss.test', false),
  ('a1000000-0000-0000-0000-000000000004', '90000000-0000-0000-0000-000000000004', NULL, '10000000-0000-0000-0000-000000000005', (SELECT id FROM roles WHERE role_name = 'FIELD_ENGINEER'), 'UAT-ENG-002', 'UAT Field Engineer 2', 'uat-eng-002@ihss.test', false),
  ('a1000000-0000-0000-0000-000000000005', '90000000-0000-0000-0000-000000000005', NULL, NULL, (SELECT id FROM roles WHERE role_name = 'PLATFORM_ADMIN'), 'UAT-ADMIN-001', 'UAT Platform Admin 1', 'uat-admin-001@ihss.test', false),
  ('a1000000-0000-0000-0000-000000000006', '90000000-0000-0000-0000-000000000006', NULL, NULL, (SELECT id FROM roles WHERE role_name = 'PLATFORM_ADMIN'), 'UAT-ADMIN-002', 'UAT Platform Admin 2', 'uat-admin-002@ihss.test', false),
  ('a1000000-0000-0000-0000-000000000007', '90000000-0000-0000-0000-000000000007', NULL, '10000000-0000-0000-0000-000000000001', (SELECT id FROM roles WHERE role_name = 'DINAS_KESEHATAN'), 'UAT-DK-001', 'UAT Dinas Kesehatan 1', 'uat-dk-001@ihss.test', false),
  ('a1000000-0000-0000-0000-000000000008', '90000000-0000-0000-0000-000000000008', NULL, '10000000-0000-0000-0000-000000000005', (SELECT id FROM roles WHERE role_name = 'DINAS_KESEHATAN'), 'UAT-DK-002', 'UAT Dinas Kesehatan 2', 'uat-dk-002@ihss.test', false),
  ('a1000000-0000-0000-0000-000000000009', '90000000-0000-0000-0000-000000000009', NULL, NULL, (SELECT id FROM roles WHERE role_name = 'KEMENKES'), 'UAT-KMK-001', 'UAT Kemenkes 1', 'uat-kmk-001@ihss.test', false)
ON CONFLICT (id) DO NOTHING;

INSERT INTO user_jurisdictions (user_id, level, province_code, region_id)
VALUES
  ('a1000000-0000-0000-0000-000000000007', 'PROVINCE', '32', NULL),
  ('a1000000-0000-0000-0000-000000000008', 'PROVINCE', '73', NULL)
ON CONFLICT DO NOTHING;

INSERT INTO engineer_facility_assignments (user_id, facility_id)
VALUES
  ('a1000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000001'),
  ('a1000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000002'),
  ('a1000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000007'),
  ('a1000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000009'),
  ('a1000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000010'),
  ('a1000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000008')
ON CONFLICT DO NOTHING;
