-- Enforceable schema contract for IHSS canonical migrations.
-- Fails with ERROR on drift/missing required object.

\echo 'Schema contract: required tables'
DO $$
DECLARE
  missing text[];
  required text[] := ARRAY[
    'regions','facilities','roles','users','user_jurisdictions',
    'engineer_facility_assignments','equipment_categories','equipment',
    'distributions','distribution_items','functional_tests','trainings','handovers',
    'fault_tickets','ticket_messages','downtime_records','maintenance_schedules',
    'notifications','file_attachments','equipment_status_history','audit_log'
  ];
BEGIN
  SELECT array_agg(t ORDER BY t) INTO missing
  FROM unnest(required) t
  WHERE NOT EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema='public' AND table_type='BASE TABLE' AND table_name=t
  );
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_TABLES: %', missing;
  END IF;
  IF (SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE') <> array_length(required,1) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_TABLE_COUNT: expected %, got %', array_length(required,1),
      (SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE');
  END IF;
END $$;

\echo 'Schema contract: RLS and policies'
DO $$
DECLARE
  no_rls text[];
  no_policy text[];
  missing_policy text[];
  required_policies CONSTANT text[][] := ARRAY[
    ARRAY['public', 'regions', 'regions_read', 'SELECT']::text[],
    ARRAY['public', 'regions', 'regions_write', 'ALL']::text[],
    ARRAY['public', 'facilities', 'facilities_read', 'SELECT']::text[],
    ARRAY['public', 'users', 'users_read', 'SELECT']::text[],
    ARRAY['public', 'users', 'users_update', 'UPDATE']::text[],
    ARRAY['public', 'users', 'users_insert', 'INSERT']::text[],
    ARRAY['public', 'equipment', 'equipment_read', 'SELECT']::text[],
    ARRAY['public', 'equipment', 'equipment_write', 'ALL']::text[],
    ARRAY['public', 'distributions', 'distributions_read', 'SELECT']::text[],
    ARRAY['public', 'distributions', 'distributions_update', 'UPDATE']::text[],
    ARRAY['public', 'fault_tickets', 'fault_tickets_read', 'SELECT']::text[],
    ARRAY['public', 'fault_tickets', 'fault_tickets_insert', 'INSERT']::text[],
    ARRAY['public', 'fault_tickets', 'fault_tickets_update', 'UPDATE']::text[],
    ARRAY['public', 'file_attachments', 'file_attachments_read', 'SELECT']::text[],
    ARRAY['public', 'file_attachments', 'file_attachments_update', 'UPDATE']::text[],
    ARRAY['public', 'audit_log', 'audit_log_read', 'SELECT']::text[],
    ARRAY['public', 'equipment_status_history', 'equipment_status_history_read', 'SELECT']::text[]
  ];
BEGIN
  SELECT array_agg(c.relname ORDER BY c.relname) INTO no_rls
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public' AND c.relkind='r' AND NOT c.relrowsecurity;
  IF no_rls IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_RLS_DISABLED: %', no_rls;
  END IF;

  SELECT array_agg(c.relname ORDER BY c.relname) INTO no_policy
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public' AND c.relkind='r'
    AND NOT EXISTS (SELECT 1 FROM pg_policies p WHERE p.schemaname='public' AND p.tablename=c.relname);
  IF no_policy IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_POLICIES: %', no_policy;
  END IF;

  SELECT array_agg(
           format('%I.%I:%I:%s', r[1], r[2], r[3], r[4])
           ORDER BY format('%I.%I:%I:%s', r[1], r[2], r[3], r[4])
         )
    INTO missing_policy
  FROM unnest(required_policies) AS r
  WHERE NOT EXISTS (
    SELECT 1
    FROM pg_policies p
    WHERE p.schemaname = r[1]
      AND p.tablename = r[2]
      AND p.policyname = r[3]
      AND p.cmd = r[4]
      AND p.roles @> ARRAY['authenticated']::name[]
      AND CASE r[4]
        WHEN 'SELECT' THEN NULLIF(btrim(coalesce(p.qual, '')), '') IS NOT NULL
        WHEN 'INSERT' THEN NULLIF(btrim(coalesce(p.with_check, '')), '') IS NOT NULL
        WHEN 'UPDATE' THEN NULLIF(btrim(coalesce(p.qual, '')), '') IS NOT NULL
                         AND NULLIF(btrim(coalesce(p.with_check, '')), '') IS NOT NULL
        WHEN 'ALL' THEN NULLIF(btrim(coalesce(p.qual, '')), '') IS NOT NULL
                      AND NULLIF(btrim(coalesce(p.with_check, '')), '') IS NOT NULL
        ELSE false
      END
  );
  IF missing_policy IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_POLICY_DEFS: %', missing_policy;
  END IF;
END $$;

\echo 'Schema contract: grants'
DO $$
DECLARE
  bad text[];
BEGIN
  -- anon must have no table privileges in public
  SELECT array_agg(table_name ORDER BY table_name) INTO bad
  FROM information_schema.role_table_grants
  WHERE grantee='anon' AND table_schema='public';
  IF bad IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_ANON_TABLE_GRANTS: %', bad;
  END IF;

  -- authenticated must not have DML on append-only/system-managed tables
  IF has_table_privilege('authenticated','public.audit_log','INSERT')
     OR has_table_privilege('authenticated','public.audit_log','UPDATE')
     OR has_table_privilege('authenticated','public.audit_log','DELETE') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_AUDIT_LOG_DML_GRANTED';
  END IF;
  IF has_table_privilege('authenticated','public.equipment_status_history','INSERT')
     OR has_table_privilege('authenticated','public.equipment_status_history','UPDATE')
     OR has_table_privilege('authenticated','public.equipment_status_history','DELETE') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_STATUS_HISTORY_DML_GRANTED';
  END IF;
  IF has_table_privilege('authenticated','public.downtime_records','INSERT')
     OR has_table_privilege('authenticated','public.downtime_records','UPDATE')
     OR has_table_privilege('authenticated','public.downtime_records','DELETE') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_DOWNTIME_DML_GRANTED';
  END IF;
END $$;

\echo 'Schema contract: enums'
DO $$
DECLARE
  missing text[];
  required_enums text[] := ARRAY[
    'equipment_status','distribution_status','handover_status','facility_type',
    'ticket_status','ticket_fault','followup_action','test_result','training_status',
    'pm_status','downtime_status','trigger_type','notif_type','audit_action',
    'actor_type','jurisdiction_level'
  ];
  v text;
BEGIN
  SELECT array_agg(t ORDER BY t) INTO missing
  FROM unnest(required_enums) t
  WHERE NOT EXISTS (
    SELECT 1 FROM pg_type pt JOIN pg_namespace n ON n.oid=pt.typnamespace
    WHERE n.nspname='public' AND pt.typname=t AND pt.typtype='e'
  );
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_ENUMS: %', missing;
  END IF;

  IF (SELECT count(*) FROM pg_enum e JOIN pg_type t ON t.oid=e.enumtypid WHERE t.typname='equipment_status') <> 11 THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_ENUM_VALUES: equipment_status expected 11 values';
  END IF;
  IF (SELECT count(*) FROM pg_enum e JOIN pg_type t ON t.oid=e.enumtypid WHERE t.typname='distribution_status') <> 2 THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_ENUM_VALUES: distribution_status expected 2 values';
  END IF;
  FOREACH v IN ARRAY ARRAY['PENDING_DELIVERY','ON_DELIVERY','DELIVERED','INSTALLATION','FUNCTIONAL_TEST','TRAINING','HANDOVER','ACTIVE','UNDER_MAINTENANCE','DOWNTIME','DECOMMISSIONED'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_enum e JOIN pg_type t ON t.oid=e.enumtypid WHERE t.typname='equipment_status' AND e.enumlabel=v) THEN
      RAISE EXCEPTION 'SCHEMA_CONTRACT_ENUM_VALUES: equipment_status missing %', v;
    END IF;
  END LOOP;
  FOREACH v IN ARRAY ARRAY['ON_DELIVERY','SELESAI'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_enum e JOIN pg_type t ON t.oid=e.enumtypid WHERE t.typname='distribution_status' AND e.enumlabel=v) THEN
      RAISE EXCEPTION 'SCHEMA_CONTRACT_ENUM_VALUES: distribution_status missing %', v;
    END IF;
  END LOOP;
END $$;

\echo 'Schema contract: storage buckets'
DO $$
DECLARE
  missing text[];
  required_buckets text[] := ARRAY[
    'evidence','pm-proofs','handover-docs','qr-codes','training-docs',
    'service-reports','distribution-receipts','uji-fungsi-docs'
  ];
BEGIN
  SELECT array_agg(b ORDER BY b) INTO missing
  FROM unnest(required_buckets) b
  WHERE NOT EXISTS (SELECT 1 FROM storage.buckets sb WHERE sb.id=b);
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_BUCKETS: %', missing;
  END IF;
  IF EXISTS (SELECT 1 FROM storage.buckets WHERE id = ANY(required_buckets) AND public IS DISTINCT FROM false) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_BUCKET_PUBLIC: required buckets must be private';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='storage_read') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_STORAGE_POLICY_MISSING: storage_read';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='storage_insert') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_STORAGE_POLICY_MISSING: storage_insert';
  END IF;
END $$;

\echo 'Schema contract: required functions and security'
DO $$
DECLARE
  missing text[];
  required_functions text[] := ARRAY[
    'private.current_app_user_id',
    'private.current_role_name',
    'private.current_is_super_admin',
    'private.can_access_facility',
    'private.can_access_equipment',
    'private.can_access_attachment',
    'private.guard_super_admin_flag',
    'public.validate_equipment_transition',
    'public.write_audit_log',
    'public.storage_bucket_type_ok',
    'public.guard_file_attachment_identity'
  ];
  f text;
BEGIN
  SELECT array_agg(x ORDER BY x) INTO missing
  FROM unnest(required_functions) x
  WHERE NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname = split_part(x,'.',1) AND p.proname = split_part(x,'.',2)
  );
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_FUNCTIONS: %', missing;
  END IF;

  -- all public SECURITY DEFINER functions must pin search_path and deny anon execute
  IF EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.prosecdef
      AND (p.proconfig IS NULL OR NOT EXISTS (SELECT 1 FROM unnest(p.proconfig) cfg WHERE cfg LIKE 'search_path=%'))
  ) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_SECDEF_SEARCH_PATH';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.prosecdef AND has_function_privilege('anon', p.oid, 'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_SECDEF_ANON_EXECUTE';
  END IF;
END $$;

\echo 'Schema contract: triggers and constraints'
DO $$
DECLARE
  missing text[];
  required_triggers CONSTANT text[][] := ARRAY[
    ARRAY['public', 'users', 'trg_guard_super_admin_flag']::text[],
    ARRAY['public', 'users', 'trg_user_role_guard']::text[],
    ARRAY['public', 'equipment', 'trg_equipment_transition']::text[],
    ARRAY['public', 'fault_tickets', 'trg_ticket_update']::text[],
    ARRAY['public', 'audit_log', 'trg_audit_append_only']::text[],
    ARRAY['public', 'equipment_status_history', 'trg_status_history_append_only']::text[],
    ARRAY['public', 'file_attachments', 'trg_file_attachment_identity_guard']::text[],
    ARRAY['public', 'maintenance_schedules', 'trg_pm_complete']::text[]
  ];
BEGIN
  SELECT array_agg(
           format('%I.%I:%I', r[1], r[2], r[3])
           ORDER BY format('%I.%I:%I', r[1], r[2], r[3])
         ) INTO missing
  FROM unnest(required_triggers) AS r
  WHERE NOT EXISTS (
    SELECT 1
    FROM pg_trigger tg
    JOIN pg_class c ON c.oid = tg.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = r[1]
      AND c.relname = r[2]
      AND tg.tgname = r[3]
      AND NOT tg.tgisinternal
  );
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_TRIGGERS: %', missing;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='equipment_status_history_equipment_id_fkey') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_FK: equipment_status_history_equipment_id_fkey';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='file_attachments_object_unique') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_CONSTRAINT: file_attachments_object_unique';
  END IF;
END $$;

\echo 'Schema contract: PASS'
