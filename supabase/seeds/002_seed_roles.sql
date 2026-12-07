-- Seed 002: the five system roles.
-- permissions is an informational mirror of the fixed matrix in PRD H / ADR 0002.
-- Authorization is enforced by RLS and application middleware, not by this JSON.

INSERT INTO roles (role_name, display_name, permissions, is_system)
VALUES
  ('FACILITY_ADMIN', 'Facility Admin', '{"distribusi":["read","confirm_receipt"],"uji_fungsi":["read"],"pelatihan":["read"],"serah_terima":["read"],"laporan_kendala":["create","read","message"],"downtime":["read"],"preventive_maintenance":["read","complete"]}'::jsonb, true),
  ('FIELD_ENGINEER', 'Field Engineer', '{"distribusi":["read"],"uji_fungsi":["read","write"],"pelatihan":["read","write"],"serah_terima":["read"],"preventive_maintenance":["read","complete"]}'::jsonb, true),
  ('PLATFORM_ADMIN', 'Platform Admin', '{"distribusi":["read","write"],"uji_fungsi":["read","write","verify"],"pelatihan":["read","write","verify"],"serah_terima":["read","write"],"laporan_kendala":["read","write","close"],"downtime":["read"],"preventive_maintenance":["read","write"],"users":["read","write"],"audit":["read"]}'::jsonb, true),
  ('DINAS_KESEHATAN', 'Dinas Kesehatan', '{"distribusi":["read"],"uji_fungsi":["read"],"pelatihan":["read"],"serah_terima":["read"],"downtime":["read"],"preventive_maintenance":["read"],"dashboard":["read"]}'::jsonb, true),
  ('KEMENKES', 'Kemenkes', '{"dashboard":["read"],"distribusi":["read"],"uji_fungsi":["read"],"pelatihan":["read"],"serah_terima":["read"],"laporan_kendala":["read"],"downtime":["read"],"preventive_maintenance":["read"],"audit":["read"]}'::jsonb, true)
ON CONFLICT (role_name) DO NOTHING;
