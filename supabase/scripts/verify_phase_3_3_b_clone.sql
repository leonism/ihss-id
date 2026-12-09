\set ON_ERROR_STOP on
\pset tuples_only on
\pset format unaligned
\pset pager off

BEGIN READ ONLY;

-- Statement/lock timeouts (safe defaults for inventory reads)
SET LOCAL statement_timeout = '30s';
SET LOCAL lock_timeout = '5s';
SET LOCAL idle_in_transaction_session_timeout = '30s';
SET LOCAL client_min_messages = warning;

-- Enforce identity inside this exact read-only probe connection.
SELECT (
  current_database() = :'verified_db'
  AND current_user = :'verified_user'
  AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999
) AS identity_matches
\gset
\if :identity_matches
\else
  \echo 'Clone verification target identity mismatch; stopping before probes.'
  SELECT current_database() AS actual_database,
         current_user AS actual_user,
         current_setting('server_version') AS actual_server_version;
  \quit 1
\endif

-- Build structured report as one JSON object.
WITH
params AS (
  SELECT
    :'mode'::text AS mode,
    :'expected_ref'::text AS expected_ref,
    :'provenance_sha256'::text AS provenance_sha256,
    :'verified_host'::text AS verified_host,
    :'verified_db'::text AS verified_db,
    :'verified_port'::text AS verified_port
),
identity AS (
  SELECT jsonb_build_object(
    'database', current_database(),
    'server_version', current_setting('server_version'),
    'server_version_num', current_setting('server_version_num')::int,
    'current_user', current_user,
    'verified_at_utc', now()::timestamptz
  ) AS j
),
inventory AS (
  SELECT jsonb_build_object(
    'migrations', (SELECT CASE WHEN to_regclass('supabase_migrations.schema_migrations') IS NULL THEN -1 ELSE (SELECT count(*) FROM supabase_migrations.schema_migrations) END),
    'public_tables', (SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),
    'public_views', (SELECT count(*) FROM information_schema.views WHERE table_schema='public'),
    'public_enums', (SELECT count(*) FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE n.nspname='public' AND t.typtype='e'),
    'functions_public_audit', (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname in ('public','audit') AND p.prokind='f'),
    'triggers_public_non_internal', (SELECT count(*) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE not t.tgisinternal AND n.nspname='public'),
    'triggers_audit_non_internal', (SELECT count(*) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE not t.tgisinternal AND n.nspname='audit'),
    'fks_public_audit', (SELECT count(*) FROM pg_constraint WHERE contype='f' AND connamespace in (SELECT oid FROM pg_namespace WHERE nspname in ('public','audit')))
  ) AS j
),
-- F-01/F-02/F-04 effective table ACL and RLS metadata.
table_security AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', n.nspname,
    'table', c.relname,
    'rls_enabled', c.relrowsecurity,
    'force_rls', c.relforcerowsecurity,
    'anon_select', has_table_privilege('anon', c.oid, 'SELECT'),
    'authenticated_select', has_table_privilege('authenticated', c.oid, 'SELECT'),
    'authenticated_insert', has_table_privilege('authenticated', c.oid, 'INSERT'),
    'authenticated_update', has_table_privilege('authenticated', c.oid, 'UPDATE'),
    'authenticated_delete', has_table_privilege('authenticated', c.oid, 'DELETE')
  ) ORDER BY n.nspname,c.relname), '[]'::jsonb) AS j
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE (n.nspname='public' AND c.relname IN ('system_settings','products','audit_logs'))
     OR (n.nspname='audit' AND c.relname='logs')
),
-- F-06 partition inventory
partitions AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'child', c.relname,
    'rls_enabled', c.relrowsecurity,
    'force_rls', c.relforcerowsecurity,
    'bound', pg_get_expr(c.relpartbound, c.oid),
    'owner', pg_get_userbyid(c.relowner),
    'anon_select', has_table_privilege('anon', c.oid, 'SELECT'),
    'authenticated_select', has_table_privilege('authenticated', c.oid, 'SELECT')
  ) ORDER BY c.relname), '[]'::jsonb) AS j,
  count(*) AS n
  FROM pg_inherits i
  JOIN pg_class p ON p.oid=i.inhparent
  JOIN pg_class c ON c.oid=i.inhrelid
  JOIN pg_namespace n ON n.oid=p.relnamespace
  WHERE n.nspname='audit' AND p.relname='logs'
),
-- F-08 functions
f08 AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', n.nspname,
    'name', p.proname,
    'args', pg_get_function_identity_arguments(p.oid),
    'arg_types', oidvectortypes(p.proargtypes),
    'security_definer', p.prosecdef,
    'owner', pg_get_userbyid(p.proowner),
    'proconfig', p.proconfig,
    'def_md5', md5(pg_get_functiondef(p.oid)),
    'anon_execute', has_function_privilege('anon', p.oid, 'EXECUTE'),
    'authenticated_execute', has_function_privilege('authenticated', p.oid, 'EXECUTE'),
    'service_role_execute', has_function_privilege('service_role', p.oid, 'EXECUTE')
  ) ORDER BY n.nspname,p.proname,pg_get_function_identity_arguments(p.oid)), '[]'::jsonb) AS j
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE (n.nspname='public' AND p.proname IN ('get_auth_role','get_auth_vendor_id','get_user_facility_id','set_audit_context','generate_facility_code','set_updated_at','update_products_updated_at','update_updated_at_column'))
     OR (n.nspname='audit' AND p.proname='create_monthly_partition')
),
-- policies
pols AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', schemaname,'table', tablename,'policy', policyname,'permissive', permissive,
    'roles', roles,'cmd', cmd,'qual', qual,'with_check', with_check
  ) ORDER BY schemaname,tablename,policyname), '[]'::jsonb) AS j
  FROM pg_policies WHERE schemaname in ('public','audit')
),
-- grants snapshot
grants AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', table_schema,'table', table_name,'privilege', privilege_type,'grantee', grantee
  ) ORDER BY table_schema,table_name,grantee,privilege_type), '[]'::jsonb) AS j
  FROM information_schema.role_table_grants
  WHERE table_schema in ('public','audit') AND grantee in ('anon','authenticated','service_role','PUBLIC')
),
-- Explicit ACL inventory for relations, sequences, schemas, routines and defaults.
object_privileges AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', o.schema_name,
    'object_type', o.object_type,
    'object_name', o.object_name,
    'grantee', coalesce(gr.rolname,'PUBLIC'),
    'privilege', acl.privilege_type,
    'is_grantable', acl.is_grantable,
    'security_definer', o.security_definer
  ) ORDER BY o.schema_name,o.object_type,o.object_name,coalesce(gr.rolname,'PUBLIC'),acl.privilege_type), '[]'::jsonb) AS j
  FROM (
    SELECT n.nspname AS schema_name, c.relname AS object_name,
      CASE c.relkind WHEN 'S' THEN 'sequence' WHEN 'v' THEN 'view'
        WHEN 'm' THEN 'materialized view' WHEN 'p' THEN 'partitioned table'
        WHEN 'r' THEN 'table' ELSE 'relation' END AS object_type,
      c.relowner AS owner_oid, c.relacl AS acl,
      CASE WHEN c.relkind='S' THEN 'S'::"char" ELSE 'r'::"char" END AS acl_type,
      false AS security_definer
    FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname IN ('public','audit')
    UNION ALL
    SELECT n.nspname, '<schema>', 'schema', n.nspowner, n.nspacl, 'n'::"char", false
    FROM pg_namespace n WHERE n.nspname IN ('public','audit')
    UNION ALL
    SELECT n.nspname, p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')',
      'function', p.proowner, p.proacl, 'f'::"char", p.prosecdef
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname IN ('public','audit')
  ) o
  CROSS JOIN LATERAL aclexplode(coalesce(o.acl, acldefault(o.acl_type, o.owner_oid))) acl
  LEFT JOIN pg_roles gr ON gr.oid=acl.grantee
  WHERE acl.grantee=0 OR gr.rolname IN ('anon','authenticated','service_role')
),
default_privileges AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', coalesce(n.nspname,'<all schemas>'),
    'object_type', d.defaclobjtype,
    'grantee', coalesce(gr.rolname,'PUBLIC'),
    'privilege', acl.privilege_type,
    'is_grantable', acl.is_grantable
  ) ORDER BY coalesce(n.nspname,'<all schemas>'),d.defaclobjtype,coalesce(gr.rolname,'PUBLIC'),acl.privilege_type), '[]'::jsonb) AS j
  FROM pg_default_acl d
  LEFT JOIN pg_namespace n ON n.oid=d.defaclnamespace
  CROSS JOIN LATERAL aclexplode(d.defaclacl) acl
  LEFT JOIN pg_roles gr ON gr.oid=acl.grantee
  WHERE (n.nspname IN ('public','audit') OR d.defaclnamespace=0)
    AND (acl.grantee=0 OR gr.rolname IN ('anon','authenticated','service_role'))
),
-- Database-level CONNECT/CREATE/TEMPORARY ACL evidence for F-05.
database_privileges AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'database', d.datname,
    'grantee', coalesce(r.rolname,'PUBLIC'),
    'privilege', a.privilege_type,
    'is_grantable', a.is_grantable
  ) ORDER BY coalesce(r.rolname,'PUBLIC'),a.privilege_type), '[]'::jsonb) AS j
  FROM pg_database d
  CROSS JOIN LATERAL aclexplode(coalesce(d.datacl, acldefault('d'::"char", d.datdba))) a
  LEFT JOIN pg_roles r ON r.oid=a.grantee
  WHERE d.datname=current_database()
    AND (a.grantee=0 OR r.rolname IN ('anon','authenticated','service_role'))
),
role_memberships AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'member', m.rolname,
    'granted_role', g.rolname,
    'inherit_option', am.inherit_option,
    'set_option', am.set_option,
    'admin_option', am.admin_option,
    'granted_role_superuser', g.rolsuper,
    'granted_role_bypassrls', g.rolbypassrls,
    'granted_role_createrole', g.rolcreaterole,
    'granted_role_createdb', g.rolcreatedb,
    'granted_role_replication', g.rolreplication
  ) ORDER BY m.rolname,g.rolname), '[]'::jsonb) AS j
  FROM pg_auth_members am
  JOIN pg_roles m ON m.oid=am.member
  JOIN pg_roles g ON g.oid=am.roleid
  WHERE m.rolname IN ('anon','authenticated','service_role')
),
-- triggers
trigs AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'relation_schema', rn.nspname,
    'relation', c.relname,
    'trigger', t.tgname,
    'enabled', t.tgenabled,
    'function_schema', fn.nspname,
    'function_name', p.proname,
    'function_args', pg_get_function_identity_arguments(p.oid),
    'definition', pg_get_triggerdef(t.oid, true)
  ) ORDER BY rn.nspname,c.relname,t.tgname), '[]'::jsonb) AS j
  FROM pg_trigger t
  JOIN pg_class c ON c.oid=t.tgrelid
  JOIN pg_namespace rn ON rn.oid=c.relnamespace
  JOIN pg_proc p ON p.oid=t.tgfoid
  JOIN pg_namespace fn ON fn.oid=p.pronamespace
  WHERE not t.tgisinternal AND rn.nspname in ('public','audit')
),
-- view options
views AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', n.nspname,'view', c.relname,'reloptions', c.reloptions
  ) ORDER BY n.nspname,c.relname), '[]'::jsonb) AS j
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public' AND c.relname in ('v_audit_logs','v_dashboard_stats')
),
schema_privs AS (
  SELECT jsonb_build_object(
    'audit', jsonb_build_object(
      'schema_exists', EXISTS (SELECT 1 FROM pg_namespace WHERE nspname='audit'),
      'anon_usage', has_schema_privilege('anon','audit','USAGE'),
      'authenticated_usage', has_schema_privilege('authenticated','audit','USAGE'),
      'service_role_usage', has_schema_privilege('service_role','audit','USAGE')
    )
  ) AS j
),
fk_index_evidence AS (
  SELECT jsonb_build_object(
    'fk_count', (
      SELECT count(*) FROM pg_constraint
      WHERE contype='f' AND connamespace IN (SELECT oid FROM pg_namespace WHERE nspname IN ('public','audit'))
    ),
    'foreign_keys', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'schema', ns.nspname,
        'table', tbl.relname,
        'constraint', con.conname,
        'definition', pg_get_constraintdef(con.oid, true),
        'has_valid_leading_index', EXISTS (
          SELECT 1
          FROM pg_index ix
          WHERE ix.indrelid=con.conrelid
            AND ix.indisvalid AND ix.indisready
            AND ix.indpred IS NULL AND ix.indexprs IS NULL
            AND ix.indnkeyatts >= cardinality(con.conkey)
            AND (
              SELECT array_agg(part.attnum ORDER BY part.ordinality)
              FROM unnest(ix.indkey::smallint[]) WITH ORDINALITY AS part(attnum, ordinality)
              WHERE part.ordinality <= cardinality(con.conkey)
            ) = con.conkey
        )
      ) ORDER BY ns.nspname,tbl.relname,con.conname)
      FROM pg_constraint con
      JOIN pg_class tbl ON tbl.oid=con.conrelid
      JOIN pg_namespace ns ON ns.oid=tbl.relnamespace
      WHERE con.contype='f' AND ns.nspname IN ('public','audit')
    ), '[]'::jsonb),
    'indexes', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'schema', ns.nspname,
        'table', tbl.relname,
        'index', idx.relname,
        'valid', ix.indisvalid,
        'ready', ix.indisready,
        'unique', ix.indisunique,
        'primary', ix.indisprimary,
        'definition', pg_get_indexdef(ix.indexrelid),
        'scan_count', stats.idx_scan,
        'tuples_read', stats.idx_tup_read,
        'tuples_fetched', stats.idx_tup_fetch
      ) ORDER BY ns.nspname,tbl.relname,idx.relname)
      FROM pg_index ix
      JOIN pg_class idx ON idx.oid=ix.indexrelid
      JOIN pg_class tbl ON tbl.oid=ix.indrelid
      JOIN pg_namespace ns ON ns.oid=tbl.relnamespace
      LEFT JOIN pg_stat_user_indexes stats ON stats.indexrelid=ix.indexrelid
      WHERE ns.nspname IN ('public','audit')
    ), '[]'::jsonb),
    'partition_keys', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'schema', ns.nspname,
        'table', tbl.relname,
        'partition_key', pg_get_partkeydef(tbl.oid)
      ) ORDER BY ns.nspname,tbl.relname)
      FROM pg_partitioned_table pt
      JOIN pg_class tbl ON tbl.oid=pt.partrelid
      JOIN pg_namespace ns ON ns.oid=tbl.relnamespace
      WHERE ns.nspname IN ('public','audit')
    ), '[]'::jsonb)
  ) AS j
)
SELECT jsonb_build_object(
  'schema_version', '3.3-c.v1',
  'mode', (SELECT mode FROM params),
  'expected_clone_ref', (SELECT expected_ref FROM params),
  'provenance_sha256', (SELECT provenance_sha256 FROM params),
  'verified_host', (SELECT verified_host FROM params),
  'verified_db', (SELECT verified_db FROM params),
  'verified_port', (SELECT verified_port FROM params),
  'identity', (SELECT j FROM identity),
  'inventory', (SELECT j FROM inventory),
  'table_security', (SELECT j FROM table_security),
  'partitions', (SELECT j FROM partitions),
  'partitions_count', (SELECT n FROM partitions),
  'functions_f08', (SELECT j FROM f08),
  'policies', (SELECT j FROM pols),
  'grants', (SELECT j FROM grants),
  'object_privileges', (SELECT j FROM object_privileges),
  'default_privileges', (SELECT j FROM default_privileges),
  'database_privileges', (SELECT j FROM database_privileges),
  'role_memberships', (SELECT j FROM role_memberships),
  'triggers', (SELECT j FROM trigs),
  'views', (SELECT j FROM views),
  'schema_privs', (SELECT j FROM schema_privs),
  'fk_index_evidence', (SELECT j FROM fk_index_evidence),
  -- finding statuses are evaluated client-side from this evidence for transparency
  'findings', jsonb_build_array(
    jsonb_build_object('id','F-01','title','Anonymous access to public.system_settings','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-02','title','Anonymous access to public.products','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-03','title','Authenticated catalog write access','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-04','title','public.audit_logs access','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-05','title','Excessive privileges/defaults','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-06','title','audit.logs partition RLS/grants','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-07','title','set_audit_context trust boundary','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-08','title','Mutable search_path functions (9)','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-09','title','audit schema access','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-10','title','Auth leaked-password protection','status','MANUAL_REQUIRED','manual',true),
    jsonb_build_object('id','F-11','title','Index/partition hygiene','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-12','title','Duplicate audit trigger families','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-13','title','Security-invoker views','status','EVIDENCE_COLLECTED','manual',false),
    jsonb_build_object('id','F-14','title','Permissive audit.logs parent policy','status','EVIDENCE_COLLECTED','manual',false)
  )
);

COMMIT;
