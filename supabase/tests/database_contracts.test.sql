-- IHSS database contract tests.
-- Run with: supabase test db
-- pgTAP is provided by the Supabase CLI local stack.

BEGIN;
SELECT plan(27);

-- ---------------------------------------------------------------------------
-- Schema contract
-- ---------------------------------------------------------------------------
SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_type t JOIN pg_enum e ON e.enumtypid = t.oid
    WHERE t.typname = 'distribution_status' AND e.enumlabel = 'SELESAI'
  ),
  'distribution_status has SELESAI'
);

SELECT is(
  (SELECT a.atttypid::regtype::text
   FROM pg_attribute a
   JOIN pg_class c ON c.oid = a.attrelid
   WHERE c.relname = 'distributions' AND a.attname = 'status'),
  'distribution_status',
  'distributions.status uses distribution_status, not equipment_status'
);

SELECT is(
  (SELECT count(*)::int FROM pg_enum e JOIN pg_type t ON t.oid = e.enumtypid
   WHERE t.typname = 'equipment_status'),
  11,
  'equipment_status has 11 lifecycle values'
);

-- ---------------------------------------------------------------------------
-- RLS coverage
-- ---------------------------------------------------------------------------
SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relkind = 'r'
      AND NOT c.relrowsecurity
  ),
  'every public table has row level security enabled'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relkind = 'r'
      AND NOT EXISTS (SELECT 1 FROM pg_policies p WHERE p.schemaname = 'public' AND p.tablename = c.relname)
  ),
  'every public table has at least one policy'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND (coalesce(qual, '') || coalesce(with_check, '')) ~ 'current_setting\(''app\.'
  ),
  'no policy trusts client-set app.* session variables'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND (coalesce(qual, '') || coalesce(with_check, '')) LIKE '%auth.uid()%'
      AND tablename IN ('audit_log', 'equipment_status_history')
  ),
  'audit and history policies do not depend on caller identity fields'
);

-- ---------------------------------------------------------------------------
-- SECURITY DEFINER hygiene
-- ---------------------------------------------------------------------------
SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.prosecdef
      AND (p.proconfig IS NULL OR NOT EXISTS (
        SELECT 1 FROM unnest(p.proconfig) cfg WHERE cfg LIKE 'search_path=%'
      ))
  ),
  'every SECURITY DEFINER function pins search_path'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.prosecdef
      AND has_function_privilege('anon', p.oid, 'EXECUTE')
  ),
  'anonymous role cannot execute SECURITY DEFINER helpers'
);

-- ---------------------------------------------------------------------------
-- Fixtures (RLS bypassed as migration owner)
-- ---------------------------------------------------------------------------
INSERT INTO regions (id, province_name, province_code, city_name, city_code)
VALUES ('11111111-1111-1111-1111-111111111111', 'JAWA BARAT', '32', 'KAB. TEST', '3299');

INSERT INTO facilities (id, facility_code, name, facility_type, region_id)
VALUES ('22222222-2222-2222-2222-222222222222', 'TEST-FAC', 'Test Facility', 'PUSKESMAS',
        '11111111-1111-1111-1111-111111111111');

INSERT INTO equipment_categories (id, category_name)
VALUES ('33333333-3333-3333-3333-333333333333', 'Test Diagnostik');

-- Reuse seeded FACILITY_ADMIN role (seeded by 002_seed_roles.sql).

INSERT INTO users (id, auth_user_id, facility_id, role_id, username, full_name, email)
VALUES ('88888888-8888-8888-8888-888888888888',
        '99999999-9999-9999-9999-999999999999',
        '22222222-2222-2222-2222-222222222222',
        (SELECT id FROM public.roles WHERE role_name = 'FACILITY_ADMIN' LIMIT 1),
        'test-admin', 'Test Admin', 'test-admin@example.test');

INSERT INTO facilities (id, facility_code, name, facility_type, region_id)
VALUES ('22222222-2222-2222-2222-222222222223', 'TEST-FAC-2', 'Other Facility', 'PUSKESMAS',
        '11111111-1111-1111-1111-111111111111');

INSERT INTO users (id, auth_user_id, facility_id, role_id, username, full_name, email)
VALUES ('88888888-8888-8888-8888-888888888889',
        'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
        '22222222-2222-2222-2222-222222222223',
        (SELECT id FROM public.roles WHERE role_name = 'FACILITY_ADMIN' LIMIT 1),
        'other-admin', 'Other Admin', 'other-admin@example.test');

INSERT INTO equipment (id, product_code, serial_number, product_name, category_id, facility_id, status)
VALUES ('44444444-4444-4444-4444-444444444444', 'PC-1', 'SN-1', 'Test Device',
        '33333333-3333-3333-3333-333333333333',
        '22222222-2222-2222-2222-222222222222', 'ACTIVE');

-- ---------------------------------------------------------------------------
-- Lifecycle enforcement
-- ---------------------------------------------------------------------------
SELECT throws_ok(
  $$ UPDATE equipment SET status = 'INSTALLATION'
     WHERE id = '44444444-4444-4444-4444-444444444444' $$,
  '23514',
  'INVALID_EQUIPMENT_TRANSITION: ACTIVE -> INSTALLATION',
  'invalid lifecycle transition is rejected'
);

SELECT throws_ok(
  $$ UPDATE equipment SET status = 'UNDER_MAINTENANCE'
     WHERE id = '44444444-4444-4444-4444-444444444444' $$,
  '23514',
  'TRANSITION_REASON_REQUIRED: UNDER_MAINTENANCE requires a reason',
  'maintenance transition requires a reason'
);

SELECT lives_ok(
  $$ UPDATE equipment
     SET status = 'UNDER_MAINTENANCE', status_reason = 'Scheduled overhaul'
     WHERE id = '44444444-4444-4444-4444-444444444444' $$,
  'valid transition with reason succeeds'
);

SELECT is(
  (SELECT count(*)::int FROM equipment_status_history
   WHERE equipment_id = '44444444-4444-4444-4444-444444444444'
     AND to_status = 'UNDER_MAINTENANCE'),
  1,
  'status history row is written by the transition trigger'
);

-- ---------------------------------------------------------------------------
-- Downtime duplicate guard
-- ---------------------------------------------------------------------------
SET LOCAL request.jwt.claim.sub = '99999999-9999-9999-9999-999999999999';
SET LOCAL request.jwt.claim.role = 'authenticated';
SET LOCAL ROLE authenticated;
SELECT lives_ok($sql$
  SELECT * FROM public.create_fault_ticket(
    '44444444-4444-4444-4444-444444444444',
    '22222222-2222-2222-2222-222222222222',
    'HARDWARE','Test fault','Admin','081234567890'
  )
$sql$, 'ticket fixture is created through the guarded RPC');
RESET ROLE;

SELECT throws_ok(
  $$ INSERT INTO fault_tickets (
       equipment_id, facility_id, reported_by, fault_type, description,
       admin_name, admin_phone, status
     ) VALUES (
       '44444444-4444-4444-4444-444444444444',
       '22222222-2222-2222-2222-222222222222',
       '88888888-8888-8888-8888-888888888888', 'HARDWARE', 'Bad start', 'Admin', '0812',
       'ON_PROGRESS'
     ) $$,
  '23514',
  NULL,
  'ticket must be created in PENDING state'
);

INSERT INTO downtime_records (
  equipment_id, facility_id, ticket_id, problem_type
) VALUES (
  '44444444-4444-4444-4444-444444444444',
  '22222222-2222-2222-2222-222222222222',
  (SELECT id FROM fault_tickets WHERE description='Test fault'),
  'HARDWARE'
);

SELECT throws_ok(
  $$ INSERT INTO downtime_records (
       equipment_id, facility_id, ticket_id, problem_type
     ) VALUES (
       '44444444-4444-4444-4444-444444444444',
       '22222222-2222-2222-2222-222222222222',
       (SELECT id FROM fault_tickets WHERE description='Test fault'),
       'HARDWARE'
     ) $$,
  '23505',
  NULL,
  'second open downtime row for the same equipment is rejected'
);

-- ---------------------------------------------------------------------------
-- Preventive maintenance idempotency
-- ---------------------------------------------------------------------------
INSERT INTO maintenance_schedules (
  id, equipment_id, facility_id, due_date, status
) VALUES (
  '66666666-6666-6666-6666-666666666666',
  '44444444-4444-4444-4444-444444444444',
  '22222222-2222-2222-2222-222222222222',
  CURRENT_DATE, 'BELUM_SELESAI'
);

UPDATE maintenance_schedules
SET status = 'SELESAI', actual_date = CURRENT_DATE, proof_doc_object_path = 'pm/proof.pdf'
WHERE id = '66666666-6666-6666-6666-666666666666';

UPDATE maintenance_schedules
SET notes = 'replayed event'
WHERE id = '66666666-6666-6666-6666-666666666666';

SELECT is(
  (SELECT count(*)::int FROM maintenance_schedules
   WHERE equipment_id = '44444444-4444-4444-4444-444444444444'),
  2,
  'completing PM once generates exactly one successor cycle'
);

-- ---------------------------------------------------------------------------
-- Append-only audit
-- ---------------------------------------------------------------------------
INSERT INTO audit_log (action, table_name, record_id)
VALUES ('UPDATE', 'equipment', '44444444-4444-4444-4444-444444444444');

SELECT throws_ok(
  $$ UPDATE audit_log SET table_name = 'tampered' $$,
  '42501',
  NULL,
  'audit_log rows cannot be updated'
);

SELECT throws_ok(
  $$ DELETE FROM audit_log $$,
  '42501',
  NULL,
  'audit_log rows cannot be deleted'
);

-- ---------------------------------------------------------------------------
-- Cross-facility RLS isolation (negative authorization)
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '99999999-9999-9999-9999-999999999999';

SELECT is(
  (SELECT count(*)::int FROM equipment),
  1,
  'facility admin reads equipment in the own facility'
);

SET LOCAL request.jwt.claim.sub = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

SELECT is(
  (SELECT count(*)::int FROM equipment),
  0,
  'a different facility admin reads no equipment from another facility'
);

SELECT is(
  (SELECT count(*)::int FROM users),
  1,
  'a facility admin reads only their own profile across facilities'
);

RESET ROLE;

SELECT ok(
  NOT has_table_privilege('anon', 'public.audit_log', 'SELECT'),
  'anon holds no audit_log read grant'
);

-- ---------------------------------------------------------------------------
-- OD-13 storage bucket mapping
-- ---------------------------------------------------------------------------
SELECT ok(
  public.storage_bucket_type_ok('distribution-receipts', 'DISTRIBUTION'),
  'distribution-receipts bucket maps to DISTRIBUTION'
);

SELECT ok(
  public.storage_bucket_type_ok('uji-fungsi-docs', 'UJI_FUNGSI'),
  'uji-fungsi-docs bucket maps to UJI_FUNGSI'
);

SELECT ok(
  NOT public.storage_bucket_type_ok('distribution-receipts', 'TICKET'),
  'distribution-receipts rejects wrong entity type'
);

-- ---------------------------------------------------------------------------
-- ADR 0009 super-admin flag guard
-- ---------------------------------------------------------------------------
SELECT ok(
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' and table_name='users' and column_name='is_super_admin'
  ),
  'users.is_super_admin column exists'
);

SELECT * FROM finish();
ROLLBACK;
