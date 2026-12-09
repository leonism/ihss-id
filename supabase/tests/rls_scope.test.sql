BEGIN;
SELECT plan(10);

-- Facility Admin (uat-fa-001, auth 900..001, profile a100..001, facility 200..001) scope.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok(
  EXISTS (SELECT 1 FROM public.facilities WHERE id = '20000000-0000-0000-0000-000000000001'),
  'facility admin can read own facility'
);
SELECT is(
  (SELECT count(*)::int FROM public.facilities WHERE id = '20000000-0000-0000-0000-000000000009'),
  0,
  'facility admin cannot read other facility'
);
SELECT ok((SELECT count(*)::int FROM public.regions) > 0, 'active facility admin can read reference regions');
SELECT ok((SELECT count(*)::int FROM public.equipment_categories) > 0, 'active facility admin can read equipment categories');

-- Inactive user has no role-derived access.
RESET ROLE;
UPDATE public.users SET is_active = false WHERE auth_user_id = '90000000-0000-0000-0000-000000000002';
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.equipment), 0, 'inactive user cannot read equipment');
SELECT is((SELECT count(*)::int FROM public.regions), 0, 'inactive user cannot read regions');
SELECT is((SELECT count(*)::int FROM public.equipment_categories), 0, 'inactive user cannot read equipment categories');

-- Field engineer assignment scope (uses seeded assignment 0003 -> facility 0001).
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok(
  (SELECT private.can_access_facility('20000000-0000-0000-0000-000000000001')),
  'field engineer can access assigned facility'
);
SELECT ok(
  NOT (SELECT private.can_access_facility('20000000-0000-0000-0000-000000000009')),
  'field engineer cannot access unassigned facility'
);

-- Deactivate assignment removes access.
RESET ROLE;
UPDATE public.engineer_facility_assignments
SET is_active = false
WHERE user_id = 'a1000000-0000-0000-0000-000000000003'
  AND facility_id = '20000000-0000-0000-0000-000000000001';
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok(
  NOT (SELECT private.can_access_facility('20000000-0000-0000-0000-000000000001')),
  'deactivated engineer assignment removes access'
);

SELECT * FROM finish();
ROLLBACK;
