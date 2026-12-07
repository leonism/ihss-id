-- Seed 001: geographic reference used by UAT/dev fixtures.
-- Codes are BPS Wilayah codes for the five seeded kab/kota.
-- The full national BPS dataset is imported as reference data before go-live;
-- it is not invented here.

INSERT INTO regions (id, province_name, province_code, city_name, city_code)
VALUES
  ('10000000-0000-0000-0000-000000000001', 'JAWA BARAT', '32', 'KAB. BANDUNG', '3204'),
  ('10000000-0000-0000-0000-000000000002', 'JAWA BARAT', '32', 'KAB. BOGOR', '3201'),
  ('10000000-0000-0000-0000-000000000003', 'DKI JAKARTA', '31', 'KOTA ADM. JAKARTA PUSAT', '3171'),
  ('10000000-0000-0000-0000-000000000004', 'JAWA TENGAH', '33', 'KOTA SEMARANG', '3374'),
  ('10000000-0000-0000-0000-000000000005', 'SULAWESI SELATAN', '73', 'KOTA MAKASSAR', '7371')
ON CONFLICT (id) DO NOTHING;
