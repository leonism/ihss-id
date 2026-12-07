-- Seed 003: equipment categories and their maintenance cadence.

INSERT INTO equipment_categories (id, category_name, description, maintenance_interval_days, default_maintenance_type)
VALUES
  ('30000000-0000-0000-0000-000000000001', 'Diagnostik', 'Diagnostic monitoring devices', 180, 'Overhaul'),
  ('30000000-0000-0000-0000-000000000002', 'Life Support', 'Life-support and infusion devices', 90, 'Kalibrasi'),
  ('30000000-0000-0000-0000-000000000003', 'Ibu & Anak', 'Maternal and neonatal devices', 180, 'Overhaul')
ON CONFLICT (id) DO NOTHING;
