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
  IF NOT EXISTS (SELECT 1 FROM pg_enum e JOIN pg_type t ON t.oid=e.enumtypid WHERE t.typname='distribution_status' AND e.enumlabel='SELESAI') THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_ENUM_VALUES: distribution_status missing SELESAI';
  END IF;
  IF (SELECT count(*) FROM pg_enum e JOIN pg_type t ON t.oid=e.enumtypid WHERE t.typname='distribution_status') <> 2 THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_ENUM_VALUES: distribution_status expected 2 values';
  END IF;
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
END $$;

\echo 'Schema contract: required functions'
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
    'public.guard_super_admin_flag',
    'public.validate_equipment_transition',
    'public.write_audit_log',
    'public.storage_bucket_type_ok'
  ];
BEGIN
  SELECT array_agg(f ORDER BY f) INTO missing
  FROM unnest(required_functions) f
  WHERE NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname = split_part(f,'.',1)
      AND p.proname = split_part(f,'.',2)
  );
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_FUNCTIONS: %', missing;
  END IF;
END $$;

\echo 'Schema contract: critical triggers'
DO $$
DECLARE
  missing text[];
  required_triggers text[] := ARRAY[
    'public.users:trg_guard_super_admin',
    'public.users:trg_user_role_guard',
    'public.equipment:trg_equipment_lifecycle',
    'public.fault_tickets:trg_ticket_update_guard',
    'public.audit_log:trg_audit_append_only',
    'public.equipment_status_history:trg_status_history_append_only',
    'public.file_attachments:trg_file_attachment_identity_guard'
  ];
BEGIN
  SELECT array_agg(t ORDER BY t) INTO missing
  FROM unnest(required_triggers) t
  WHERE NOT EXISTS (
    SELECT 1 FROM pg_trigger tg
    JOIN pg_class c ON c.oid=tg.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname = split_part(t,':',1)
      AND c.relname = split_part(t,':',2)
      AND tg.tgname = split_part(t,':',3)
      AND NOT tg.tgisinternal
  );
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'SCHEMA_CONTRACT_MISSING_TRIGGERS: %', missing;
  END IF;
END $$;

\echo 'Schema contract: PASS'
