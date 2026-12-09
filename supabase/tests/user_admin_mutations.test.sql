BEGIN;
SELECT plan(29);

-- Privilege and function-ownership contract.
SELECT ok(
  (SELECT p.prosecdef FROM pg_catalog.pg_proc p
    WHERE p.oid = 'public.assign_user_role(uuid,text,text,timestamptz)'::regprocedure),
  'role assignment RPC is SECURITY DEFINER'
);
SELECT ok(
  (SELECT p.prosecdef FROM pg_catalog.pg_proc p
    WHERE p.oid = 'public.update_user_scope(uuid,text,uuid,uuid,jsonb,jsonb,text,timestamptz)'::regprocedure),
  'scope mutation RPC is SECURITY DEFINER'
);
SELECT ok(
  (SELECT p.prosecdef FROM pg_catalog.pg_proc p
    WHERE p.oid = 'public.set_user_active_state(uuid,boolean,text,timestamptz)'::regprocedure),
  'account lifecycle RPC is SECURITY DEFINER'
);
SELECT ok(
  coalesce((
    SELECT 'search_path=""' = ANY(p.proconfig)
      FROM pg_catalog.pg_proc p
     WHERE p.oid = 'public.write_audit_log()'::regprocedure
  ), false),
  'audit trigger SECURITY DEFINER function pins an empty search_path'
);
SELECT ok(
  has_function_privilege('authenticated', 'public.assign_user_role(uuid,text,text,timestamptz)', 'EXECUTE'),
  'authenticated can invoke the guarded role assignment RPC'
);
SELECT ok(
  has_function_privilege('authenticated', 'public.update_user_scope(uuid,text,uuid,uuid,jsonb,jsonb,text,timestamptz)', 'EXECUTE'),
  'authenticated can invoke the guarded scope mutation RPC'
);
SELECT ok(
  has_function_privilege('authenticated', 'public.set_user_active_state(uuid,boolean,text,timestamptz)', 'EXECUTE'),
  'authenticated can invoke the guarded lifecycle RPC'
);
SELECT ok(
  NOT has_function_privilege('anon', 'public.assign_user_role(uuid,text,text,timestamptz)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.update_user_scope(uuid,text,uuid,uuid,jsonb,jsonb,text,timestamptz)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.set_user_active_state(uuid,boolean,text,timestamptz)', 'EXECUTE'),
  'anonymous callers cannot execute privileged user mutation RPCs'
);
SELECT ok(
  NOT has_function_privilege('authenticated', 'private.user_scope_matches_role(uuid,text)', 'EXECUTE'),
  'internal scope validator is not directly callable by authenticated users'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = 'audit_log' AND column_name = 'reason'
  ),
  'audit log stores administrative reason'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_catalog.pg_constraint c
    WHERE c.conrelid = 'public.audit_log'::regclass
      AND c.conname = 'audit_log_reason_length'
  ),
  'audit reason is length-constrained at the database boundary'
);

-- Build a synthetic super-admin actor. The UAT seed intentionally has normal
-- Platform Admin users only; this fixture does not rely on an assumed password.
RESET ROLE;
SET LOCAL request.jwt.claim.sub = '';
INSERT INTO public.users (
  id, auth_user_id, role_id, username, full_name, email, is_active, is_super_admin, is_first_login
) VALUES (
  'a7777777-7777-4777-8777-777777777701',
  '97777777-7777-4777-8777-777777777701',
  (SELECT id FROM public.roles WHERE role_name = 'PLATFORM_ADMIN'),
  'P4A5-SUPER', 'Phase 4A5 Super Admin', 'p4a5-super@example.test',
  true, true, false
);

-- Normal Platform Admin is not permitted to assign roles.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT throws_ok(
  $$SELECT public.assign_user_role(
    'a1000000-0000-0000-0000-000000000009',
    'PLATFORM_ADMIN',
    'Approved responsibility change',
    (SELECT updated_at FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000009')
  )$$,
  '42501',
  'USER_ROLE_ASSIGN_FORBIDDEN',
  'ordinary Platform Admin cannot assign user roles'
);

-- Super-admin cannot change their own role.
SET LOCAL request.jwt.claim.sub = '97777777-7777-4777-8777-777777777701';
SELECT throws_ok(
  $$SELECT public.assign_user_role(
    'a7777777-7777-4777-8777-777777777701',
    'KEMENKES',
    'Approved responsibility change',
    (SELECT updated_at FROM public.users WHERE id = 'a7777777-7777-4777-8777-777777777701')
  )$$,
  '42501',
  'USER_ROLE_SELF_CHANGE_FORBIDDEN',
  'super-admin cannot assign a different role to their own account'
);

-- Role assignment cannot leave a facility-scoped user with a national role.
SELECT throws_ok(
  $$SELECT public.assign_user_role(
    'a1000000-0000-0000-0000-000000000001',
    'KEMENKES',
    'Approved responsibility change',
    (SELECT updated_at FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000001')
  )$$,
  '23514',
  'USER_ROLE_SCOPE_INCOMPATIBLE',
  'role assignment rejects a role incompatible with the existing scope'
);

-- Scope update may atomically change the role and replace the corresponding
-- scope, allowing a valid role transition without an intermediate privilege gap.
SELECT lives_ok(
  $$SELECT public.update_user_scope(
    'a1000000-0000-0000-0000-000000000009',
    'PLATFORM_ADMIN',
    NULL,
    NULL,
    '[]'::jsonb,
    '[]'::jsonb,
    'Approved national access transition',
    (SELECT updated_at FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000009')
  )$$,
  'super-admin can atomically assign a national role with a valid national scope'
);

RESET ROLE;
SELECT is(
  (SELECT r.role_name FROM public.users u JOIN public.roles r ON r.id = u.role_id WHERE u.id = 'a1000000-0000-0000-0000-000000000009'),
  'PLATFORM_ADMIN',
  'role mutation persists the requested role'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM public.audit_log
     WHERE table_name = 'users'
       AND record_id = 'a1000000-0000-0000-0000-000000000009'
       AND user_id = 'a7777777-7777-4777-8777-777777777701'
       AND action = 'UPDATE'
       AND reason = 'Approved national access transition'
  ),
  'role and scope changes are attributed and retain the supplied audit reason'
);

-- A stale If-Match timestamp must not overwrite a newer profile version.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '97777777-7777-4777-8777-777777777701';
SELECT throws_ok(
  $$SELECT public.assign_user_role(
    'a1000000-0000-0000-0000-000000000009',
    'KEMENKES',
    'Approved responsibility change',
    '2020-01-01T00:00:00Z'::timestamptz
  )$$,
  '40001',
  'USER_VERSION_CONFLICT',
  'stale role assignment precondition returns a conflict'
);

-- Reconcile a Field Engineer's assignment set in one transaction.
SELECT lives_ok(
  $$SELECT public.update_user_scope(
    'a1000000-0000-0000-0000-000000000003',
    NULL,
    NULL,
    NULL,
    '[]'::jsonb,
    '["20000000-0000-0000-0000-000000000001"]'::jsonb,
    'Consolidated engineer facility assignment',
    (SELECT updated_at FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000003')
  )$$,
  'scope RPC replaces engineer assignments atomically'
);
RESET ROLE;
SELECT is(
  (SELECT count(*)::int FROM public.engineer_facility_assignments
    WHERE user_id = 'a1000000-0000-0000-0000-000000000003' AND is_active),
  1,
  'only the requested engineer facility assignment remains active'
);
SELECT is(
  (SELECT count(*)::int FROM public.engineer_facility_assignments
    WHERE user_id = 'a1000000-0000-0000-0000-000000000003' AND NOT is_active),
  2,
  'removed engineer assignments are retained as inactive history'
);

-- Repeating the same complete scope is stable: active assignment rows are not
-- toggled off/on, their assigned_at value is not refreshed, and no assignment
-- audit events are emitted for an unchanged membership.
CREATE TEMP TABLE expected_engineer_assignment_audit AS
SELECT count(*)::int AS event_count
  FROM public.audit_log
 WHERE table_name = 'engineer_facility_assignments'
   AND COALESCE(after_data ->> 'user_id', before_data ->> 'user_id') =
       'a1000000-0000-0000-0000-000000000003';

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '97777777-7777-4777-8777-777777777701';
SELECT lives_ok(
  $scope$SELECT public.update_user_scope(
    'a1000000-0000-0000-0000-000000000003',
    NULL,
    NULL,
    NULL,
    '[]'::jsonb,
    '["20000000-0000-0000-0000-000000000001"]'::jsonb,
    'Consolidated engineer facility assignment',
    (SELECT updated_at FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000003')
  )$scope$,
  'reapplying the same engineer scope succeeds'
);
RESET ROLE;
SELECT is(
  (SELECT count(*)::int
     FROM public.audit_log
    WHERE table_name = 'engineer_facility_assignments'
      AND COALESCE(after_data ->> 'user_id', before_data ->> 'user_id') =
          'a1000000-0000-0000-0000-000000000003'),
  (SELECT event_count FROM expected_engineer_assignment_audit),
  'reapplying an unchanged engineer scope does not create assignment audit churn'
);

-- Ordinary Platform Admin can deactivate/reactivate an ordinary account, but
-- cannot deactivate themself. Auth JWT revocation is not claimed here; the
-- database active-profile gate rejects subsequent application requests.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SELECT lives_ok(
  $$SELECT public.set_user_active_state(
    'a1000000-0000-0000-0000-000000000002',
    false,
    'Access removed by approved account review',
    (SELECT updated_at FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000002')
  )$$,
  'Platform Admin can deactivate a different account with a documented reason'
);
SELECT throws_ok(
  $$SELECT public.set_user_active_state(
    'a1000000-0000-0000-0000-000000000005',
    false,
    'Self deactivation test reason',
    (SELECT updated_at FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000005')
  )$$,
  '42501',
  'USER_SELF_DEACTIVATE_FORBIDDEN',
  'Platform Admin cannot deactivate their own account'
);
RESET ROLE;
SELECT ok(
  NOT (SELECT is_active FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000002'),
  'deactivation marks the application profile inactive'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM public.audit_log
     WHERE table_name = 'users'
       AND record_id = 'a1000000-0000-0000-0000-000000000002'
       AND user_id = 'a1000000-0000-0000-0000-000000000005'
       AND reason = 'Access removed by approved account review'
       AND after_data ->> 'is_active' = 'false'
  ),
  'deactivation audit identifies the actor, reason and new status'
);

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SELECT lives_ok(
  $$SELECT public.set_user_active_state(
    'a1000000-0000-0000-0000-000000000002',
    true,
    'Access restored after approved review',
    (SELECT updated_at FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000002')
  )$$,
  'Platform Admin can reactivate an account with a documented reason'
);
RESET ROLE;
SELECT ok(
  (SELECT is_active FROM public.users WHERE id = 'a1000000-0000-0000-0000-000000000002'),
  'reactivation restores the application profile active state'
);

SELECT * FROM finish();
ROLLBACK;
