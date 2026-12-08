BEGIN;
SELECT plan(6);

-- Facility Admin (uat-fa-001, 900..001) can read own facility but not other facility.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok(
  EXISTS (SELECT 1 FROM public.facilities WHERE id = 'a2222222-2222-2222-2222-222222222221'),
  'facility admin can read own facility'
);
SELECT is(
  (SELECT count(*)::int FROM public.facilities WHERE id <> 'a2222222-2222-2222-2222-222222222221'),
  0,
  'facility admin cannot read other facility'
);

-- Inactive user has no role-derived access.
RESET ROLE;
UPDATE public.users SET is_active = false WHERE auth_user_id = '90000000-0000-0000-0000-000000000002';
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000002';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT is((SELECT count(*)::int FROM public.equipment), 0, 'inactive user cannot read equipment');

-- Field engineer assignment scope (self-contained).
RESET ROLE;
INSERT INTO public.engineer_facility_assignments (user_id, facility_id, is_active)
SELECT u.id, 'a2222222-2222-2222-2222-222222222221', true
FROM public.users u WHERE u.auth_user_id = '90000000-0000-0000-0000-000000000003'
ON CONFLICT DO NOTHING;

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok(
  (SELECT private.can_access_facility('a2222222-2222-2222-2222-222222222221')),
  'field engineer can access assigned facility'
);
SELECT ok(
  NOT (SELECT private.can_access_facility('a2222222-2222-2222-2222-222222222299')),
  'field engineer cannot access unassigned facility'
);

-- Deactivate assignment removes access.
RESET ROLE;
UPDATE public.engineer_facility_assignments
SET is_active = false
WHERE user_id = (SELECT id FROM public.users WHERE auth_user_id = '90000000-0000-0000-0000-000000000003')
  AND facility_id = 'a2222222-2222-2222-2222-222222222221';
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000003';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT ok(
  NOT (SELECT private.can_access_facility('a2222222-2222-2222-2222-222222222221')),
  'deactivated engineer assignment removes access'
);

SELECT * FROM finish();
ROLLBACK;
