BEGIN;
SELECT plan(8);

SELECT ok(
  has_column_privilege('authenticated', 'public.users', 'full_name', 'UPDATE'),
  'authenticated may update own or administered full_name'
);
SELECT ok(
  has_column_privilege('authenticated', 'public.users', 'phone', 'UPDATE'),
  'authenticated may update own or administered phone'
);
SELECT ok(
  NOT has_column_privilege('authenticated', 'public.users', 'role_id', 'UPDATE'),
  'authenticated cannot directly change role_id'
);
SELECT ok(
  NOT has_column_privilege('authenticated', 'public.users', 'email', 'UPDATE'),
  'authenticated cannot directly change email'
);

-- Facility Admin profile can update only its own editable fields.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT lives_ok(
  $$ UPDATE public.users
       SET full_name = 'UAT Facility Admin 1 Updated',
           phone = '+622100000001'
     WHERE id = 'a1000000-0000-0000-0000-000000000001' $$,
  'authenticated user can update own full_name and phone'
);

-- RLS hides non-owned profiles from UPDATE even though the columns are granted.
SELECT is(
  (WITH changed AS (
    UPDATE public.users
       SET full_name = 'Unauthorized Cross Scope Update'
     WHERE id = 'a1000000-0000-0000-0000-000000000002'
     RETURNING id
  ) SELECT count(*)::int FROM changed),
  0,
  'authenticated user cannot update another user profile'
);

RESET ROLE;
SELECT is(
  (SELECT full_name FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000002'),
  'UAT Facility Admin 2',
  'other user profile remains unchanged'
);
SELECT ok(
  EXISTS (
    SELECT 1
      FROM public.audit_log
     WHERE table_name = 'users'
       AND record_id = 'a1000000-0000-0000-0000-000000000001'
       AND user_id = 'a1000000-0000-0000-0000-000000000001'
       AND action = 'UPDATE'
       AND after_data ->> 'full_name' = 'UAT Facility Admin 1 Updated'
  ),
  'profile update emits one actor-attributed database audit row'
);

SELECT * FROM finish();
ROLLBACK;
