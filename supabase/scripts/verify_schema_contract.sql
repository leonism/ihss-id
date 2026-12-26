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

  WITH required_policies(schema_name, table_name, policy_name, command) AS (
    VALUES
      ('public', 'regions', 'regions_read', 'SELECT'),
      ('public', 'regions', 'regions_write', 'ALL'),
      ('public', 'facilities', 'facilities_read', 'SELECT'),
      ('public', 'users', 'users_read', 'SELECT'),
      ('public', 'users', 'users_update', 'UPDATE'),
      ('public', 'users', 'users_insert', 'INSERT'),
      ('public', 'equipment', 'equipment_read', 'SELECT'),
      ('public', 'equipment', 'equipment_write', 'ALL'),
      ('public', 'distributions', 'distributions_read', 'SELECT'),
      ('public', 'distributions', 'distributions_insert', 'INSERT'),
      ('public', 'distributions', 'distributions_update', 'UPDATE'),
      ('public', 'distribution_items', 'distribution_items_read', 'SELECT'),
      ('public', 'distribution_items', 'distribution_items_write', 'ALL'),
      ('public', 'fault_tickets', 'fault_tickets_read', 'SELECT'),
      ('public', 'fault_tickets', 'fault_tickets_insert', 'INSERT'),
      ('public', 'fault_tickets', 'fault_tickets_update', 'UPDATE'),
      ('public', 'maintenance_schedules', 'pm_read', 'SELECT'),
      ('public', 'file_attachments', 'file_attachments_read', 'SELECT'),
      ('public', 'file_attachments', 'file_attachments_insert', 'INSERT'),
      ('public', 'file_attachments', 'file_attachments_update', 'UPDATE'),
      ('public', 'audit_log', 'audit_log_read', 'SELECT'),
      ('public', 'equipment_status_history', 'equipment_status_history_read', 'SELECT')
  )
  SELECT array_agg(
           format('%I.%I:%I:%s', r.schema_name, r.table_name, r.policy_name, r.command)
           ORDER BY format('%I.%I:%I:%s', r.schema_name, r.table_name, r.policy_name, r.command)
         )
    INTO missing_policy
  FROM required_policies r
  WHERE NOT EXISTS (
    SELECT 1
    FROM pg_policies p
    WHERE p.schemaname = r.schema_name
      AND p.tablename = r.table_name
      AND p.policyname = r.policy_name
      AND p.cmd = r.command
      AND p.roles @> ARRAY['authenticated']::name[]
      AND CASE r.command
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
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.audit_log'::regclass
      AND conname = 'audit_log_record_required'
      AND convalidated
  ) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_AUDIT_NULL_SUBJECT_GUARD_MISSING';
  END IF;
  IF NOT COALESCE((
    SELECT is_nullable = 'YES'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'audit_log'
      AND column_name = 'record_id'
  ), false) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_AUDIT_RECORD_ID_MUST_ALLOW_CONSTRAINED_NULL';
  END IF;
  IF has_table_privilege('authenticated','public.functional_tests','INSERT')
     OR has_table_privilege('authenticated','public.functional_tests','UPDATE')
     OR has_table_privilege('authenticated','public.functional_tests','DELETE')
     OR has_table_privilege('authenticated','public.trainings','INSERT')
     OR has_table_privilege('authenticated','public.trainings','UPDATE')
     OR has_table_privilege('authenticated','public.trainings','DELETE')
     OR has_table_privilege('authenticated','public.handovers','INSERT')
     OR has_table_privilege('authenticated','public.handovers','UPDATE')
     OR has_table_privilege('authenticated','public.handovers','DELETE')
     OR has_table_privilege('authenticated','public.maintenance_schedules','INSERT')
     OR has_table_privilege('authenticated','public.maintenance_schedules','UPDATE')
     OR has_table_privilege('authenticated','public.maintenance_schedules','DELETE') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_COMMISSIONING_DIRECT_DML_GRANTED';
  END IF;
  IF has_table_privilege('authenticated','public.fault_tickets','INSERT')
     OR has_table_privilege('authenticated','public.fault_tickets','UPDATE')
     OR has_table_privilege('authenticated','public.fault_tickets','DELETE')
     OR has_table_privilege('authenticated','public.ticket_messages','INSERT')
     OR has_table_privilege('authenticated','public.ticket_messages','UPDATE')
     OR has_table_privilege('authenticated','public.ticket_messages','DELETE') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_TICKET_DIRECT_DML_GRANTED';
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

\echo 'Schema contract: preventive maintenance completion boundaries'
DO $$
DECLARE
  v_checklist_type text;
BEGIN
  SELECT data_type INTO v_checklist_type
  FROM information_schema.columns
  WHERE table_schema='public' AND table_name='maintenance_schedules' AND column_name='checklist';
  IF v_checklist_type IS DISTINCT FROM 'jsonb' THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_PM_CHECKLIST_COLUMN';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.maintenance_schedules'::regclass
      AND conname='pm_checklist_is_array' AND convalidated
  ) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_PM_CHECKLIST_CONSTRAINT';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname='public' AND tablename='maintenance_schedules'
      AND indexname='idx_pm_one_open_schedule_per_equipment'
  ) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_PM_OPEN_CYCLE_INDEX';
  END IF;
  IF has_table_privilege('authenticated','public.maintenance_schedules','INSERT')
     OR has_table_privilege('authenticated','public.maintenance_schedules','UPDATE')
     OR has_table_privilege('authenticated','public.maintenance_schedules','DELETE')
     OR NOT has_table_privilege('authenticated','public.maintenance_schedules','SELECT') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_PM_DIRECT_DML_GRANTS';
  END IF;
  IF NOT has_function_privilege(
       'authenticated',
       'public.complete_maintenance_schedule(uuid,date,uuid,jsonb,text)',
       'EXECUTE'
     )
     OR has_function_privilege(
       'anon',
       'public.complete_maintenance_schedule(uuid,date,uuid,jsonb,text)',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_PM_COMPLETION_RPC_PRIVILEGES';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='maintenance_schedules'
      AND policyname IN ('pm_insert','pm_update','pm_delete')
  ) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_PM_DIRECT_WRITE_POLICIES';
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
    'public.transition_equipment',
    'public.write_audit_log',
    'public.storage_bucket_type_ok',
    'public.guard_file_attachment_identity',
    'public.guard_distribution_receipt',
    'public.apply_distribution_receipt',
    'public.create_distribution',
    'public.update_distribution_metadata',
    'public.confirm_distribution_receipt',
    'public.record_functional_test',
    'public.verify_functional_test',
    'public.attach_functional_test_evidence',
    'public.create_training',
    'public.record_training',
    'public.verify_training',
    'public.create_handover',
    'public.complete_handover',
    'public.create_fault_ticket',
    'public.attach_ticket_evidence',
    'public.post_ticket_message',
    'public.progress_fault_ticket',
    'public.resolve_fault_ticket',
    'public.complete_pm_cycle',
    'public.complete_maintenance_schedule'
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
BEGIN
  WITH required_triggers(schema_name, table_name, trigger_name) AS (
    VALUES
      ('public', 'users', 'trg_guard_super_admin_flag'),
      ('public', 'users', 'trg_user_role_guard'),
      ('public', 'equipment', 'trg_equipment_transition'),
      ('public', 'fault_tickets', 'trg_ticket_update'),
      ('public', 'audit_log', 'trg_audit_append_only'),
      ('public', 'equipment_status_history', 'trg_status_history_append_only'),
      ('public', 'file_attachments', 'trg_file_attachment_identity_guard'),
      ('public', 'distributions', 'trg_distribution_receipt_guard'),
      ('public', 'distributions', 'trg_distribution_receipt_apply'),
      ('public', 'maintenance_schedules', 'trg_pm_complete')
  )
  SELECT array_agg(
           format('%I.%I:%I', r.schema_name, r.table_name, r.trigger_name)
           ORDER BY format('%I.%I:%I', r.schema_name, r.table_name, r.trigger_name)
         )
    INTO missing
  FROM required_triggers r
  WHERE NOT EXISTS (
    SELECT 1
    FROM pg_trigger tg
    JOIN pg_class c ON c.oid = tg.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = r.schema_name
      AND c.relname = r.table_name
      AND tg.tgname = r.trigger_name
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

\echo 'Schema contract: equipment write-column boundaries'
DO $$
DECLARE
  transition_oid oid;
BEGIN
  IF has_column_privilege('authenticated', 'public.equipment', 'status', 'INSERT')
     OR has_column_privilege('authenticated', 'public.equipment', 'status', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.equipment', 'status_reason', 'INSERT')
     OR has_column_privilege('authenticated', 'public.equipment', 'status_reason', 'UPDATE') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_EQUIPMENT_LIFECYCLE_COLUMN_GRANT';
  END IF;

  IF has_column_privilege('authenticated', 'public.equipment', 'facility_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.equipment', 'product_code', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.equipment', 'serial_number', 'UPDATE') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_EQUIPMENT_IMMUTABLE_COLUMN_GRANT';
  END IF;

  IF NOT has_column_privilege('authenticated', 'public.equipment', 'product_code', 'INSERT')
     OR NOT has_column_privilege('authenticated', 'public.equipment', 'category_id', 'INSERT')
     OR NOT has_column_privilege('authenticated', 'public.equipment', 'notes', 'UPDATE') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_EQUIPMENT_ALLOWED_COLUMN_GRANT_MISSING';
  END IF;

  SELECT p.oid INTO transition_oid
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'transition_equipment'
    AND p.pronargs = 6;

  IF transition_oid IS NULL
     OR NOT has_function_privilege('authenticated', transition_oid, 'EXECUTE')
     OR has_function_privilege('anon', transition_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_EQUIPMENT_TRANSITION_RPC_PRIVILEGE';
  END IF;
END $$;


\echo 'Schema contract: distribution and delivery receipt boundaries'
DO $$
DECLARE
  storage_insert_check text;
  attachment_insert_check text;
  v_bucket_public boolean;
  v_bucket_size bigint;
  v_bucket_mimes text[];
BEGIN
  IF has_table_privilege('authenticated', 'public.distributions', 'INSERT')
     OR has_table_privilege('authenticated', 'public.distributions', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.distributions', 'DELETE')
     OR has_table_privilege('authenticated', 'public.distribution_items', 'INSERT')
     OR has_table_privilege('authenticated', 'public.distribution_items', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.distribution_items', 'DELETE') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_DISTRIBUTION_DIRECT_DML_GRANTED';
  END IF;

  IF NOT has_table_privilege('authenticated', 'public.distributions', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.distribution_items', 'SELECT') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_DISTRIBUTION_READ_GRANT_MISSING';
  END IF;

  IF NOT has_function_privilege(
       'authenticated',
       'public.create_distribution(text,text,text,uuid,date,date,uuid[])',
       'EXECUTE'
     )
     OR has_function_privilege(
       'anon',
       'public.create_distribution(text,text,text,uuid,date,date,uuid[])',
       'EXECUTE'
     )
     OR NOT has_function_privilege(
       'authenticated',
       'public.update_distribution_metadata(uuid,timestamptz,text,text,date)',
       'EXECUTE'
     )
     OR has_function_privilege(
       'anon',
       'public.update_distribution_metadata(uuid,timestamptz,text,text,date)',
       'EXECUTE'
     )
     OR NOT has_function_privilege(
       'authenticated',
       'public.confirm_distribution_receipt(uuid,date,text,text,text,text,text,uuid,timestamptz)',
       'EXECUTE'
     )
     OR has_function_privilege(
       'anon',
       'public.confirm_distribution_receipt(uuid,date,text,text,text,text,text,uuid,timestamptz)',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_DISTRIBUTION_RPC_PRIVILEGES';
  END IF;

  SELECT b.public, b.file_size_limit, b.allowed_mime_types
    INTO v_bucket_public, v_bucket_size, v_bucket_mimes
    FROM storage.buckets b
   WHERE b.id = 'distribution-receipts';
  IF NOT FOUND OR v_bucket_public IS DISTINCT FROM false
     OR v_bucket_size <> 10485760
     OR NOT (v_bucket_mimes @> ARRAY['application/pdf','image/jpeg','image/png']::text[]) THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_DISTRIBUTION_RECEIPT_BUCKET';
  END IF;

  SELECT with_check INTO storage_insert_check
    FROM pg_policies
   WHERE schemaname = 'storage' AND tablename = 'objects' AND policyname = 'storage_insert';
  IF storage_insert_check IS NULL
     OR storage_insert_check NOT ILIKE '%owner_id%'
     OR storage_insert_check NOT ILIKE '%can_access_attachment%'
     OR storage_insert_check NOT ILIKE '%storage_bucket_type_ok%'
     OR storage_insert_check NOT ILIKE '%5242880%' THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_STORAGE_INSERT_OWNER_SCOPE';
  END IF;

  SELECT with_check INTO attachment_insert_check
    FROM pg_policies
   WHERE schemaname = 'public' AND tablename = 'file_attachments' AND policyname = 'file_attachments_insert';
  IF attachment_insert_check IS NULL
     OR attachment_insert_check NOT ILIKE '%storage.objects%'
     OR attachment_insert_check NOT ILIKE '%owner_id%'
     OR attachment_insert_check NOT ILIKE '%storage_entity_type%'
     OR attachment_insert_check NOT ILIKE '%storage_entity_id%'
     OR attachment_insert_check NOT ILIKE '%jsonb_build_object%'
     OR attachment_insert_check NOT ILIKE '%5242880%' THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_FILE_ATTACHMENT_OBJECT_VERIFICATION';
  END IF;
END $$;

\echo 'Schema contract: PASS'
