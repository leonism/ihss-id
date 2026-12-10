BEGIN;
SELECT plan(19);
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';

SELECT throws_ok($sql$
  INSERT INTO public.equipment (
    product_code, serial_number, product_name, category_id, facility_id, status
  ) VALUES (
    'MON-UAT-999', 'SN-UAT-MON-999', 'Attempted Active Monitor',
    '30000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    'ACTIVE'
  )
$sql$, '42501', NULL, 'authenticated caller cannot choose lifecycle status on insert');

SELECT lives_ok($sql$
  INSERT INTO public.equipment (
    product_code, serial_number, product_name, category_id, facility_id
  ) VALUES (
    'MON-UAT-001',
    'SN-UAT-MON-001',
    'UAT Patient Monitor',
    '30000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001'
  )
$sql$, 'Platform Admin can create an equipment record');

SELECT is(
  (SELECT status::text FROM public.equipment WHERE id = (
    SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'
  )),
  'PENDING_DELIVERY',
  'new equipment always starts at PENDING_DELIVERY'
);

SELECT lives_ok($sql$
  UPDATE public.equipment
     SET notes = 'Permitted metadata update'
   WHERE serial_number = 'SN-UAT-MON-001'
$sql$, 'Platform Admin can update explicitly granted metadata columns');

SELECT throws_ok($sql$
  UPDATE public.equipment
     SET status = 'DELIVERED'
   WHERE serial_number = 'SN-UAT-MON-001'
$sql$, '42501', NULL, 'authenticated caller cannot bypass the guarded lifecycle RPC');

RESET ROLE;
SELECT lives_ok($sql$
  DO $fixture$
  BEGIN
    INSERT INTO public.distributions (
      batch_code, resi_number, facility_id, dispatch_date, created_by
    ) VALUES (
      'BATCH-P4B02-REGISTRY-TEST-500001',
      'RESI-P4B02-REGISTRY-TEST-500001',
      '20000000-0000-0000-0000-000000000001',
      CURRENT_DATE,
      'a1000000-0000-0000-0000-000000000005'
    );
    INSERT INTO public.distribution_items (distribution_id, equipment_id)
    VALUES (
      (SELECT id FROM public.distributions WHERE batch_code = 'BATCH-P4B02-REGISTRY-TEST-500001'),
      (SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001')
    );
  END
  $fixture$;
$sql$, 'distribution reference fixture is linked to the equipment');
SET LOCAL ROLE authenticated;

SELECT lives_ok($sql$
  SELECT * FROM public.transition_equipment(
    (SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'),
    'ON_DELIVERY',
    NULL,
    (SELECT updated_at FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'),
    'DISTRIBUTION',
    (SELECT id FROM public.distributions WHERE batch_code = 'BATCH-P4B02-REGISTRY-TEST-500001')
  )
$sql$, 'valid lifecycle transition succeeds through the guarded RPC');

SELECT is(
  (SELECT status::text FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'),
  'ON_DELIVERY',
  'equipment row reflects the accepted transition'
);

SELECT is(
  (SELECT count(*)::int FROM public.equipment_status_history
    WHERE equipment_id = (SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001')),
  1,
  'one lifecycle transition creates exactly one history row'
);

SELECT is(
  (SELECT COALESCE(reference_type, '') || ':' || COALESCE(reference_id::text, '')
     FROM public.equipment_status_history
    WHERE equipment_id = (SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001')
    ORDER BY created_at DESC, id DESC
    LIMIT 1),
  'DISTRIBUTION:' || (
    SELECT id::text FROM public.distributions
    WHERE batch_code = 'BATCH-P4B02-REGISTRY-TEST-500001'
  ),
  'status history persists the validated source reference'
);

-- Operational audit rows are hidden from non-super-admin application roles.
-- Inspect the persisted trigger result as the migration owner, not by weakening RLS.
RESET ROLE;
SELECT is(
  (SELECT count(*)::int FROM public.audit_log
    WHERE table_name = 'equipment'
      AND record_id = (SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001')
      AND action = 'STATUS_CHANGE'),
  1,
  'equipment status update is audited exactly once as a status change'
);
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';

SELECT throws_ok($sql$
  SELECT * FROM public.transition_equipment(
    (SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'),
    'ACTIVE',
    NULL,
    (SELECT updated_at FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'),
    NULL,
    NULL
  )
$sql$, '23514', NULL, 'invalid lifecycle edge is rejected');

SELECT is(
  (SELECT status::text FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'),
  'ON_DELIVERY',
  'rejected transition leaves equipment status unchanged'
);

SELECT throws_ok($sql$
  SELECT * FROM public.transition_equipment(
    (SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'),
    'DELIVERED',
    NULL,
    (SELECT updated_at FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'),
    'TICKET',
    '50000000-0000-0000-0000-000000000099'
  )
$sql$, '23514', NULL, 'reference must exist and belong to the equipment');

SELECT is(
  (SELECT count(*)::int FROM public.equipment_status_history
    WHERE equipment_id = (SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001')),
  1,
  'invalid reference does not add a history row'
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';

SELECT throws_ok($sql$
  SELECT * FROM public.transition_equipment(
    (SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'),
    'DELIVERED',
    NULL,
    (SELECT updated_at FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001'),
    NULL,
    NULL
  )
$sql$, '42501', NULL, 'Facility Admin cannot transition equipment');

SELECT is(
  (SELECT count(*)::int FROM public.equipment_status_history
    WHERE equipment_id = (SELECT id FROM public.equipment WHERE serial_number = 'SN-UAT-MON-001')),
  1,
  'Facility Admin can read status history only within its facility scope'
);

RESET ROLE;
UPDATE public.users SET is_active = false
 WHERE auth_user_id = '90000000-0000-0000-0000-000000000006';
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000006';
SET LOCAL request.jwt.claim.role = 'authenticated';

SELECT is((SELECT count(*)::int FROM public.equipment), 0,
  'inactive Platform Admin cannot read equipment with a surviving JWT');

SELECT throws_ok($sql$
  INSERT INTO public.equipment (
    product_code, serial_number, product_name, category_id, facility_id
  ) VALUES (
    'MON-UAT-002', 'SN-UAT-MON-002', 'Inactive Admin Monitor',
    '30000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001'
  )
$sql$, '42501', NULL, 'inactive Platform Admin cannot create equipment with a surviving JWT');

SELECT * FROM finish();
ROLLBACK;
