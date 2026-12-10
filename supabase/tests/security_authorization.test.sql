-- Security behavior tests for IHSS RLS, super-admin guard, storage, and audit.
-- Run with: supabase test db

BEGIN;
SELECT plan(39);

-- ---------------------------------------------------------------------------
-- Fixtures
-- ---------------------------------------------------------------------------
INSERT INTO regions (id, province_name, province_code, city_name, city_code)
VALUES ('a1111111-1111-1111-1111-111111111111', 'JAWA BARAT', '32', 'KAB. SEC-A', '3291')
ON CONFLICT (id) DO NOTHING;

INSERT INTO regions (id, province_name, province_code, city_name, city_code)
VALUES ('a1111111-1111-1111-1111-111111111112', 'JAWA BARAT', '32', 'KAB. SEC-B', '3292')
ON CONFLICT (id) DO NOTHING;

INSERT INTO facilities (id, facility_code, name, facility_type, region_id)
VALUES
  ('a2222222-2222-2222-2222-222222222221', 'SEC-FAC-A', 'SEC Facility A', 'PUSKESMAS', 'a1111111-1111-1111-1111-111111111111'),
  ('a2222222-2222-2222-2222-222222222222', 'SEC-FAC-B', 'SEC Facility B', 'PUSKESMAS', 'a1111111-1111-1111-1111-111111111112')
ON CONFLICT (id) DO NOTHING;

INSERT INTO equipment_categories (id, category_name)
VALUES ('a3333333-3333-3333-3333-333333333333', 'SEC Category')
ON CONFLICT (id) DO NOTHING;

-- Ensure roles exist (seeded); capture ids.
-- Users: platform admins (super-admin + normal), facility admins in A/B.
INSERT INTO users (id, auth_user_id, facility_id, role_id, username, full_name, email, is_super_admin)
VALUES
  ('a8888888-8888-8888-8888-888888888881', 'a9999999-9999-9999-9999-999999999991', NULL,
   (SELECT id FROM public.roles WHERE role_name='PLATFORM_ADMIN'), 'sec-super', 'SEC Super Admin', 'sec-super@example.test', true),
  ('a8888888-8888-8888-8888-888888888882', 'a9999999-9999-9999-9999-999999999992', NULL,
   (SELECT id FROM public.roles WHERE role_name='PLATFORM_ADMIN'), 'sec-admin', 'SEC Platform Admin', 'sec-admin@example.test', false),
  ('a8888888-8888-8888-8888-888888888883', 'a9999999-9999-9999-9999-999999999993', 'a2222222-2222-2222-2222-222222222221',
   (SELECT id FROM public.roles WHERE role_name='FACILITY_ADMIN'), 'sec-fa-a', 'SEC FA A', 'sec-fa-a@example.test', false),
  ('a8888888-8888-8888-8888-888888888884', 'a9999999-9999-9999-9999-999999999994', 'a2222222-2222-2222-2222-222222222222',
   (SELECT id FROM public.roles WHERE role_name='FACILITY_ADMIN'), 'sec-fa-b', 'SEC FA B', 'sec-fa-b@example.test', false)
ON CONFLICT (id) DO NOTHING;

INSERT INTO equipment (id, product_code, serial_number, product_name, category_id, facility_id, status)
VALUES
  ('a4444444-4444-4444-4444-444444444441', 'SEC-PC-A', 'SEC-SN-A', 'SEC Device A', 'a3333333-3333-3333-3333-333333333333', 'a2222222-2222-2222-2222-222222222221', 'ACTIVE'),
  ('a4444444-4444-4444-4444-444444444442', 'SEC-PC-B', 'SEC-SN-B', 'SEC Device B', 'a3333333-3333-3333-3333-333333333333', 'a2222222-2222-2222-2222-222222222222', 'ACTIVE')
ON CONFLICT (id) DO NOTHING;

INSERT INTO distributions (id, batch_code, resi_number, carrier, facility_id, dispatch_date, estimated_delivery_date, status, created_by)
VALUES ('ad000000-0000-0000-0000-000000000001', 'SEC-BATCH-A', 'SEC-RESI-A', 'JNE', 'a2222222-2222-2222-2222-222222222221', CURRENT_DATE - 2, CURRENT_DATE + 2, 'ON_DELIVERY', 'a8888888-8888-8888-8888-888888888881')
ON CONFLICT (id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- Super-admin guard
-- ---------------------------------------------------------------------------
RESET ROLE;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999992'; -- normal platform admin (trigger tested as DB owner)

SELECT throws_ok(
  $sql$UPDATE public.users SET is_super_admin = true WHERE id = 'a8888888-8888-8888-8888-888888888882'$sql$,
  '42501',
  'SUPER_ADMIN_REQUIRED',
  'normal platform admin cannot self-escalate to super-admin'
);

SELECT throws_ok(
  $sql$UPDATE public.users
      SET role_id = (SELECT id FROM public.roles WHERE role_name = 'PLATFORM_ADMIN')
    WHERE id = 'a8888888-8888-8888-8888-888888888883'$sql$,
  '42501',
  'SUPER_ADMIN_REQUIRED',
  'ordinary platform admin cannot assign a role to another user through direct table access'
);

SELECT throws_ok(
  $sql$UPDATE public.users
      SET role_id = (SELECT id FROM public.roles WHERE role_name = 'FACILITY_ADMIN')
    WHERE id = 'a8888888-8888-8888-8888-888888888882'$sql$,
  '42501',
  'USER_ROLE_SELF_CHANGE_FORBIDDEN',
  'ordinary platform admin cannot change their own application role'
);

SELECT throws_ok(
  $sql$INSERT INTO public.users
    (id, auth_user_id, role_id, username, full_name, email, is_super_admin)
    VALUES
    ('a8888888-8888-8888-8888-888888888885',
     'a9999999-9999-9999-9999-999999999995',
     (SELECT id FROM public.roles WHERE role_name = 'PLATFORM_ADMIN'),
     'sec-created-admin', 'SEC Created Admin', 'sec-created-admin@example.test', false)$sql$,
  '42501',
  'SUPER_ADMIN_REQUIRED',
  'ordinary platform admin cannot create a PLATFORM_ADMIN profile through direct table access'
);

SELECT throws_ok(
  $sql$INSERT INTO public.users
    (id, auth_user_id, facility_id, role_id, username, full_name, email, is_super_admin)
    VALUES
    ('a8888888-8888-8888-8888-888888888886',
     'a9999999-9999-9999-9999-999999999996',
     'a2222222-2222-2222-2222-222222222221',
     (SELECT id FROM public.roles WHERE role_name = 'FACILITY_ADMIN'),
     'sec-created-super', 'SEC Invalid Super', 'sec-created-super@example.test', true)$sql$,
  '42501',
  'SUPER_ADMIN_ROLE_REQUIRED',
  'a super-admin flag cannot be assigned to a non-PLATFORM_ADMIN profile on insert'
);

RESET ROLE;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999991'; -- super-admin (trigger tested as DB owner)

SELECT lives_ok(
  $sql$UPDATE public.users SET is_super_admin = true WHERE id = 'a8888888-8888-8888-8888-888888888882'$sql$,
  'super-admin can grant super-admin to another platform admin'
);

SELECT lives_ok(
  $sql$UPDATE public.users
      SET role_id = (SELECT id FROM public.roles WHERE role_name = 'FIELD_ENGINEER')
    WHERE id = 'a8888888-8888-8888-8888-888888888884'$sql$,
  'super-admin can change another users role'
);

SELECT lives_ok(
  $sql$UPDATE public.users SET is_active = false WHERE id = 'a8888888-8888-8888-8888-888888888882'$sql$,
  'super-admin can deactivate another super-admin when one active super-admin remains'
);

SELECT throws_ok(
  $sql$UPDATE public.users SET is_super_admin = false WHERE id = 'a8888888-8888-8888-8888-888888888881'$sql$,
  '42501',
  'SUPER_ADMIN_SELF_REVOKE_FORBIDDEN',
  'super-admin cannot revoke own super-admin flag'
);

SELECT throws_ok(
  $sql$UPDATE public.users SET is_active = false WHERE id = 'a8888888-8888-8888-8888-888888888881'$sql$,
  '42501',
  'SUPER_ADMIN_SELF_REVOKE_FORBIDDEN',
  'super-admin cannot deactivate their own account'
);

SELECT lives_ok(
  $$UPDATE public.users SET is_super_admin = false WHERE id = 'a8888888-8888-8888-8888-888888888882'$$,
  'super-admin can revoke another super-admin when another remains'
);

-- last-super-admin guard: explicitly clear the JWT subject to simulate trusted bootstrap context
SET LOCAL request.jwt.claim.sub = '';
RESET ROLE;
SELECT throws_ok(
  $sql$UPDATE public.users SET is_super_admin = false WHERE id = 'a8888888-8888-8888-8888-888888888881'$sql$,
  '42501',
  'LAST_SUPER_ADMIN_REQUIRED',
  'bootstrap context cannot demote the final remaining super-admin'
);

SELECT throws_ok(
  $sql$UPDATE public.users SET is_active = false WHERE id = 'a8888888-8888-8888-8888-888888888881'$sql$,
  '42501',
  'LAST_SUPER_ADMIN_REQUIRED',
  'trusted maintenance context cannot deactivate the final active super-admin'
);

SELECT throws_ok(
  $sql$UPDATE public.users
      SET is_super_admin = false,
          role_id = (SELECT id FROM public.roles WHERE role_name = 'FACILITY_ADMIN')
    WHERE id = 'a8888888-8888-8888-8888-888888888881'$sql$,
  '42501',
  'LAST_SUPER_ADMIN_REQUIRED',
  'trusted maintenance context cannot remove the final super-admin by changing its role'
);

-- non-super-admin cannot change protected privilege field on others.
-- Run as the database role so RLS cannot silently filter the row; retain the
-- facility-admin JWT identity so the trigger itself must reject the change.
RESET ROLE;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999993'; -- facility admin

SELECT throws_ok(
  $$UPDATE public.users SET is_super_admin = true WHERE id = 'a8888888-8888-8888-8888-888888888883'$$,
  '42501',
  NULL,
  'facility admin cannot modify super-admin privilege field'
);

RESET ROLE;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999991'; -- super-admin (DB owner context to reach the trigger)

SELECT throws_ok(
  $sql$UPDATE public.users SET is_super_admin = true WHERE id = 'a8888888-8888-8888-8888-888888888883'$sql$,
  '42501',
  'SUPER_ADMIN_ROLE_REQUIRED',
  'super-admin cannot grant super-admin to non-PLATFORM_ADMIN role'
);

-- ---------------------------------------------------------------------------
-- Cross-facility authorization (RLS)
-- ---------------------------------------------------------------------------
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999993'; -- FA A

SELECT is(
  (SELECT count(*)::int FROM public.equipment WHERE id = 'a4444444-4444-4444-4444-444444444441'),
  1,
  'facility admin A can read own-facility equipment'
);

SELECT is(
  (SELECT count(*)::int FROM public.equipment WHERE id = 'a4444444-4444-4444-4444-444444444442'),
  0,
  'facility admin A cannot read other-facility equipment'
);

UPDATE public.equipment
SET notes = 'hack'
WHERE id = 'a4444444-4444-4444-4444-444444444442';

-- RLS commonly rejects UPDATE by filtering the target row, not by raising
-- an exception. Verify the protected row was not modified from the owner role.
RESET ROLE;
SELECT is(
  (SELECT notes IS DISTINCT FROM 'hack'
   FROM public.equipment
   WHERE id = 'a4444444-4444-4444-4444-444444444442'),
  true,
  'facility admin A cannot update other-facility equipment'
);

-- The previous assertion temporarily resets to the owner role to inspect
-- the protected row. Re-enter the authenticated facility-admin context before
-- testing INSERT; otherwise the table owner bypasses RLS and masks regressions.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999993'; -- FA A

SELECT is(
  current_user::text,
  'authenticated',
  'cross-facility INSERT test executes as authenticated, not the table owner'
);

SELECT is(
  private.current_role_name(),
  'FACILITY_ADMIN',
  'cross-facility INSERT test uses the facility-admin A JWT identity'
);

DO $test$
BEGIN
  INSERT INTO public.equipment (
    id, product_code, serial_number, product_name, category_id, facility_id, status
  )
  VALUES (
    'a4444444-4444-4444-4444-444444444449',
    'X',
    'SEC-SN-X',
    'X',
    'a3333333-3333-3333-3333-333333333333',
    'a2222222-2222-2222-2222-222222222222',
    'ACTIVE'
  );

  -- Reaching this line means the unauthorized insert unexpectedly succeeded.
  PERFORM set_config('ihss_test.cross_facility_equipment_insert_denied', 'no', true);
EXCEPTION
  WHEN insufficient_privilege THEN
    -- RLS WITH CHECK violations raise SQLSTATE 42501.
    PERFORM set_config('ihss_test.cross_facility_equipment_insert_denied', 'yes', true);
END;
$test$;

RESET ROLE;
SELECT is(
  current_setting('ihss_test.cross_facility_equipment_insert_denied', true),
  'yes',
  'facility admin A cannot insert equipment into other facility'
);

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999992'; -- platform admin (non-super)

SELECT lives_ok(
  $$UPDATE public.equipment SET notes = 'admin note' WHERE id = 'a4444444-4444-4444-4444-444444444442'$$,
  'platform admin retains intended cross-facility equipment update privilege'
);

-- ---------------------------------------------------------------------------
-- Storage authorization (storage.objects RLS)
-- ---------------------------------------------------------------------------
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999993'; -- FA A

SELECT lives_ok(
  $$INSERT INTO storage.objects (bucket_id, name, owner, owner_id, metadata)
    VALUES (
      'distribution-receipts',
      'DISTRIBUTION/ad000000-0000-0000-0000-000000000001/receipt.pdf',
      auth.uid()::text,
      auth.uid()::text,
      '{"size":1024,"mimetype":"application/pdf"}'::jsonb
    )$$,
  'authorized active user can insert an owned receipt object with matching size and MIME metadata'
);

SELECT throws_ok(
  $$INSERT INTO storage.objects (bucket_id, name, owner, owner_id, metadata)
    VALUES (
      'distribution-receipts',
      'DISTRIBUTION/ad000000-0000-0000-0000-000000000001/wrong-owner.pdf',
      auth.uid()::text,
      'a9999999-9999-9999-9999-999999999994',
      '{"size":1024,"mimetype":"application/pdf"}'::jsonb
    )$$,
  '42501',
  NULL,
  'storage insert with mismatched owner_id is denied'
);

SELECT throws_ok(
  $$INSERT INTO storage.objects (bucket_id, name, owner, owner_id, metadata)
    VALUES ('distribution-receipts', 'badpath', auth.uid()::text, auth.uid()::text,
      '{"size":1024,"mimetype":"application/pdf"}'::jsonb)$$,
  '42501',
  NULL,
  'invalid object path shape is denied'
);

SELECT throws_ok(
  $$INSERT INTO storage.objects (bucket_id, name, owner, owner_id, metadata)
    VALUES ('distribution-receipts', 'TICKET/a0000000-0000-0000-0000-000000000000/receipt.pdf',
      auth.uid()::text, auth.uid()::text, '{"size":1024,"mimetype":"application/pdf"}'::jsonb)$$,
  '42501',
  NULL,
  'bucket/entity-type mismatch path is denied'
);

-- cross-facility storage read denied (object owned by different facility context)
RESET ROLE;
INSERT INTO storage.objects (bucket_id, name, owner)
VALUES ('evidence', 'TICKET/b0000000-0000-0000-0000-000000000001/other.pdf', 'a9999999-9999-9999-9999-999999999994')
ON CONFLICT (bucket_id, name) DO NOTHING;

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999993'; -- FA A

SELECT is(
  (SELECT count(*)::int FROM storage.objects WHERE bucket_id='evidence' AND name='TICKET/b0000000-0000-0000-0000-000000000001/other.pdf'),
  0,
  'facility admin A cannot read other-facility storage object'
);

-- ---------------------------------------------------------------------------
-- Attachment metadata identity protection
-- ---------------------------------------------------------------------------
RESET ROLE;
INSERT INTO public.file_attachments (id, uploaded_by, bucket, object_path, file_name, mime_type, size_bytes, entity_type, entity_id)
VALUES ('ab000000-0000-0000-0000-000000000001', 'a8888888-8888-8888-8888-888888888883', 'distribution-receipts', 'distribution/a0000000-0000-0000-0000-000000000000/receipt.pdf', 'receipt.pdf', 'application/pdf', 100, 'DISTRIBUTION', 'a0000000-0000-0000-0000-000000000000')
ON CONFLICT (id) DO NOTHING;

SELECT throws_ok(
  $$UPDATE public.file_attachments SET object_path='distribution/a0000000-0000-0000-0000-000000000000/evil.pdf' WHERE id='ab000000-0000-0000-0000-000000000001'$$,
  '42501',
  'FILE_ATTACHMENT_IDENTITY_IMMUTABLE',
  'attachment object_path cannot be retargeted'
);

SELECT throws_ok(
  $$UPDATE public.file_attachments SET bucket='evidence' WHERE id='ab000000-0000-0000-0000-000000000001'$$,
  '42501',
  'FILE_ATTACHMENT_IDENTITY_IMMUTABLE',
  'attachment bucket cannot be retargeted'
);

-- ---------------------------------------------------------------------------
-- Audit/privileged function security
-- ---------------------------------------------------------------------------
RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999993'; -- FA A

SELECT throws_ok(
  $$SELECT public.write_audit_log()$$,
  '42501',
  NULL,
  'unprivileged role cannot execute audit trigger function directly'
);

SELECT throws_ok(
  $$UPDATE public.audit_log SET request_id = gen_random_uuid() WHERE id IS NOT NULL$$,
  '42501',
  NULL,
  'authenticated user cannot mutate audit_log rows'
);

-- audit row exists for privileged admin update done earlier
RESET ROLE;
SELECT ok(
  (SELECT count(*) > 0 FROM public.audit_log WHERE table_name='equipment' AND record_id='a4444444-4444-4444-4444-444444444442'),
  'audit trigger records privileged equipment update'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='audit_log' AND column_name IN ('request_id','ip_address','user_agent')
  ),
  'audit_log has request_id/ip_address/user_agent correlation columns'
);


-- ---------------------------------------------------------------------------
-- Inactive application identity must not retain role-derived privileges
-- ---------------------------------------------------------------------------
RESET ROLE;
UPDATE public.users
SET is_active = false
WHERE id = 'a8888888-8888-8888-8888-888888888882'; -- sec-admin

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = 'a9999999-9999-9999-9999-999999999992'; -- disabled platform admin

SELECT ok(
  NOT private.is_active_app_user(),
  'inactive profile is not an active application user'
);

SELECT ok(
  private.current_app_user_id() IS NULL
  AND private.current_role_name() IS NULL
  AND private.current_facility_id() IS NULL
  AND private.current_region_id() IS NULL,
  'inactive profile resolves no application identity or scope'
);

SELECT ok(
  NOT private.is_platform_admin()
  AND NOT private.is_national_scope(),
  'inactive platform admin has no platform-level privileges'
);

SELECT is(
  (SELECT count(*)::int FROM public.equipment),
  0,
  'inactive platform admin cannot read equipment'
);

DO $inactive$
BEGIN
  INSERT INTO public.equipment (
    id, product_code, serial_number, product_name, category_id, facility_id, status
  )
  VALUES (
    'a4444444-4444-4444-4444-444444444450',
    'SEC-INACTIVE',
    'SEC-INACTIVE-SN',
    'Inactive Admin Insert Attempt',
    'a3333333-3333-3333-3333-333333333333',
    'a2222222-2222-2222-2222-222222222221',
    'ACTIVE'
  );

  PERFORM set_config('ihss_test.inactive_platform_admin_insert_denied', 'no', true);
EXCEPTION
  WHEN insufficient_privilege THEN
    PERFORM set_config('ihss_test.inactive_platform_admin_insert_denied', 'yes', true);
END;
$inactive$;

RESET ROLE;
SELECT is(
  current_setting('ihss_test.inactive_platform_admin_insert_denied', true),
  'yes',
  'inactive platform admin cannot insert equipment'
);

SELECT * FROM finish();
ROLLBACK;
