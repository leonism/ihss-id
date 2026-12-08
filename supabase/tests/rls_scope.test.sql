BEGIN;
SELECT plan(6);

-- Facility Admin (UAT profile a100...001) can read own facility only.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok(
  EXISTS (SELECT 1 FROM public.facilities WHERE id = '20000000-0000-0000-0000-000000000001'),
  'facility admin can read own facility'
);
SELECT is(
  (SELECT count(*)::int FROM public.facilities WHERE id <> '20000000-0000-0000-0000-000000000001'),
  0,
  'facility admin cannot read other facilities'
);

-- Inactive profile must lose role-derived equipment access.
RESET ROLE;
UPDATE public.users SET is_active = false
WHERE auth_user_id = '90000000-0000-0000-0000-000000000002';
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.equipment), 0, 'inactive user cannot read equipment');

-- Field Engineer 1 has seeded access to facility 1, but not facility 3.
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok(
  (SELECT private.can_access_facility('20000000-0000-0000-0000-000000000001')),
  'field engineer can access an assigned facility'
);
SELECT ok(
  NOT (SELECT private.can_access_facility('20000000-0000-0000-0000-000000000003')),
  'field engineer cannot access an unassigned facility'
);

-- Deactivate one of the engineer's real seeded assignments and assert access is removed.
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
