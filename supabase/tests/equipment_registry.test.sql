BEGIN;
SELECT plan(17);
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
    id, product_code, serial_number, product_name, category_id, facility_id
  ) VALUES (
    '40000000-0000-0000-0000-000000000001',
    'MON-UAT-001',
    'SN-UAT-MON-001',
    'UAT Patient Monitor',
    '30000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001'
  )
$sql$, 'Platform Admin can create an equipment record');

SELECT is(
  (SELECT status::text FROM public.equipment WHERE id = '40000000-0000-0000-0000-000000000001'),
  'PENDING_DELIVERY',
  'new equipment always starts at PENDING_DELIVERY'
);

SELECT lives_ok($sql$
  UPDATE public.equipment
     SET notes = 'Permitted metadata update'
   WHERE id = '40000000-0000-0000-0000-000000000001'
$sql$, 'Platform Admin can update explicitly granted metadata columns');

SELECT throws_ok($sql$
  UPDATE public.equipment
     SET status = 'DELIVERED'
   WHERE id = '40000000-0000-0000-0000-000000000001'
$sql$, '42501', NULL, 'authenticated caller cannot bypass the guarded lifecycle RPC');

SELECT lives_ok($sql$
  SELECT * FROM public.transition_equipment(
    '40000000-0000-0000-0000-000000000001',
    'ON_DELIVERY',
    NULL,
    (SELECT updated_at FROM public.equipment WHERE id = '40000000-0000-0000-0000-000000000001'),
    NULL,
    NULL
  )
$sql$, 'valid lifecycle transition succeeds through the guarded RPC');

SELECT is(
  (SELECT status::text FROM public.equipment WHERE id = '40000000-0000-0000-0000-000000000001'),
  'ON_DELIVERY',
  'equipment row reflects the accepted transition'
);

SELECT is(
  (SELECT count(*)::int FROM public.equipment_status_history WHERE equipment_id = '40000000-0000-0000-0000-000000000001'),
  1,
  'one lifecycle transition creates exactly one history row'
);

SELECT is(
  (SELECT action::text FROM public.audit_log
    WHERE table_name = 'equipment'
      AND record_id = '40000000-0000-0000-0000-000000000001'
    ORDER BY created_at DESC, id DESC LIMIT 1),
  'STATUS_CHANGE',
  'equipment status update is audited exactly as a status change'
);

SELECT throws_ok($sql$
  SELECT * FROM public.transition_equipment(
    '40000000-0000-0000-0000-000000000001',
    'ACTIVE',
    NULL,
    (SELECT updated_at FROM public.equipment WHERE id = '40000000-0000-0000-0000-000000000001'),
    NULL,
    NULL
  )
$sql$, '23514', NULL, 'invalid lifecycle edge is rejected');

SELECT is(
  (SELECT status::text FROM public.equipment WHERE id = '40000000-0000-0000-0000-000000000001'),
  'ON_DELIVERY',
  'rejected transition leaves equipment status unchanged'
);

SELECT throws_ok($sql$
  SELECT * FROM public.transition_equipment(
    '40000000-0000-0000-0000-000000000001',
    'DELIVERED',
    NULL,
    (SELECT updated_at FROM public.equipment WHERE id = '40000000-0000-0000-0000-000000000001'),
    'TICKET',
    '50000000-0000-0000-0000-000000000099'
  )
$sql$, '23514', NULL, 'reference must exist and belong to the equipment');

SELECT is(
  (SELECT count(*)::int FROM public.equipment_status_history WHERE equipment_id = '40000000-0000-0000-0000-000000000001'),
  1,
  'invalid reference does not add a history row'
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';

SELECT throws_ok($sql$
  SELECT * FROM public.transition_equipment(
    '40000000-0000-0000-0000-000000000001',
    'DELIVERED',
    NULL,
    (SELECT updated_at FROM public.equipment WHERE id = '40000000-0000-0000-0000-000000000001'),
    NULL,
    NULL
  )
$sql$, '42501', NULL, 'Facility Admin cannot transition equipment');

SELECT is(
  (SELECT count(*)::int FROM public.equipment_status_history WHERE equipment_id = '40000000-0000-0000-0000-000000000001'),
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
