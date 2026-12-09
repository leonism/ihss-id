\set ON_ERROR_STOP on
\echo '# Phase 3.3-C Clone Verification'
\echo ''
\echo '- mode:' :mode
\echo '- expected_clone_ref (caller-supplied):' :expected_ref
\echo '- rollback_probes:' :rollback_probes
\echo ''

-- Identity (no secrets)
select '## Connection identity' as section;
select current_database() as database, current_setting('server_version') as server_version, now()::timestamptz as verified_at;

select '## Inventory' as section;
select 'migrations' as item, count(*)::text as value from supabase_migrations.schema_migrations;
select 'public_tables' as item, count(*)::text as value from information_schema.tables where table_schema='public' and table_type='BASE TABLE';
select 'public_views' as item, count(*)::text as value from information_schema.views where table_schema='public';
select 'public_enums' as item, count(*)::text as value from pg_type t join pg_namespace n on n.oid=t.typnamespace where n.nspname='public' and t.typtype='e';
select 'functions_public_audit' as item, count(*)::text as value from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in ('public','audit') and p.prokind='f';
select 'triggers_public' as item, count(*)::text as value from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where not t.tgisinternal and n.nspname='public';
select 'triggers_audit' as item, count(*)::text as value from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where not t.tgisinternal and n.nspname='audit';
select 'fks_public_audit' as item, count(*)::text as value from pg_constraint where contype='f' and connamespace in (select oid from pg_namespace where nspname in ('public','audit'));
select 'auth_users' as item, count(*)::text as value from auth.users;
select 'storage_bucket_ihss' as item, coalesce((select count(*)::text from storage.buckets where id='ihss'),'0') as value;
select 'storage_objects_ihss' as item, coalesce((select count(*)::text from storage.objects where bucket_id='ihss'),'0') as value;

select '## F-06/F-11/F-12 partition and trigger inventory' as section;
select c.relname as child, c.relrowsecurity as rls_enabled,
  pg_get_expr(c.relpartbound, c.oid) as bound
from pg_inherits i
join pg_class p on p.oid=i.inhparent
join pg_class c on c.oid=i.inhrelid
join pg_namespace n on n.oid=p.relnamespace
where n.nspname='audit' and p.relname='logs'
order by c.relname;

select n.nspname as schema, c.relname as table_name, t.tgname, pg_get_functiondef(t.tgfoid) is not null as fn_def_present
from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace
where not t.tgisinternal and n.nspname in ('public','audit')
order by 1,2,3;

select '## F-08 mutable search_path functions' as section;
select n.nspname as schema, p.proname, pg_get_function_identity_arguments(p.oid) as args,
  p.prosecdef as security_definer,
  pg_get_userbyid(p.proowner) as owner,
  p.proconfig as config,
  md5(pg_get_functiondef(p.oid)) as def_md5
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where (n.nspname='public' and p.proname in ('get_auth_role','get_auth_vendor_id','get_user_facility_id','set_audit_context','generate_facility_code','set_updated_at','update_products_updated_at','update_updated_at_column'))
   or (n.nspname='audit' and p.proname='create_monthly_partition')
order by 1,2,3;

select '## F-01/F-02/F-03/F-04/F-05/F-14 ACL & policy snapshot' as section;
select table_schema, table_name, privilege_type, grantee
from information_schema.role_table_grants
where table_schema in ('public','audit')
  and grantee in ('anon','authenticated','service_role')
order by 1,2,4,3;

select schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
from pg_policies
where schemaname in ('public','audit')
order by 1,2,3;

select '## F-13 views' as section;
select n.nspname, c.relname, c.reloptions
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in ('v_audit_logs','v_dashboard_stats');

select '## Manual required' as section;
select 'F-10' as finding, 'MANUAL_REQUIRED' as status, 'Verify leaked-password protection in Supabase Auth dashboard/Management API' as note;

select '## Rollback probes' as section;
select CASE WHEN :'rollback_probes' = '1' THEN 'requested_but_not_auto_executed' ELSE 'disabled' END as probe_status,
  'Use approved manual SQL probes in a BEGIN...ROLLBACK session on the verified disposable clone only' as note;
