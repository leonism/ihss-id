BEGIN;
SELECT plan(22);

SELECT ok(
  (SELECT c.relrowsecurity
     FROM pg_catalog.pg_class c
     JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'private'
      AND c.relname = 'user_provisioning_sagas'),
  'provisioning saga storage has row-level security enabled'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'private.user_provisioning_sagas', 'SELECT'),
  'authenticated users cannot read private provisioning saga records'
);
SELECT ok(
  NOT has_table_privilege('authenticated', 'private.user_provisioning_sagas', 'INSERT'),
  'authenticated users cannot insert private provisioning saga records'
);
SELECT ok(
  NOT has_table_privilege('authenticated', 'private.user_provisioning_sagas', 'UPDATE'),
  'authenticated users cannot update private provisioning saga records'
);
SELECT ok(
  has_table_privilege('service_role', 'private.user_provisioning_sagas', 'SELECT,INSERT,UPDATE'),
  'service role can operate the private provisioning saga store'
);

SELECT ok(
  has_function_privilege('service_role', 'public.begin_user_provisioning(uuid,uuid,uuid,jsonb)', 'EXECUTE'),
  'service role can begin a provisioning saga'
);
SELECT ok(
  NOT has_function_privilege('authenticated', 'public.begin_user_provisioning(uuid,uuid,uuid,jsonb)', 'EXECUTE'),
  'authenticated clients cannot begin a provisioning saga'
);
SELECT ok(
  has_function_privilege('service_role', 'public.record_user_provisioning_auth_invite(uuid,uuid)', 'EXECUTE'),
  'service role can record Auth invitation identity'
);
SELECT ok(
  NOT has_function_privilege('authenticated', 'public.record_user_provisioning_auth_invite(uuid,uuid)', 'EXECUTE'),
  'authenticated clients cannot record Auth invitation identity'
);
SELECT ok(
  has_function_privilege('service_role', 'public.mark_user_provisioning_reconciliation(uuid,uuid,text)', 'EXECUTE'),
  'service role can quarantine uncertain provisioning outcomes'
);
SELECT ok(
  NOT has_function_privilege('authenticated', 'public.mark_user_provisioning_reconciliation(uuid,uuid,text)', 'EXECUTE'),
  'authenticated clients cannot alter provisioning reconciliation state'
);
SELECT ok(
  has_function_privilege('service_role', 'public.complete_user_provisioning(uuid,jsonb)', 'EXECUTE'),
  'service role can complete the profile and scope transaction'
);
SELECT ok(
  NOT has_function_privilege('authenticated', 'public.complete_user_provisioning(uuid,jsonb)', 'EXECUTE'),
  'authenticated clients cannot complete user provisioning'
);

SELECT ok(
  has_function_privilege('authenticated', 'public.list_user_provisioning_reconciliations()', 'EXECUTE'),
  'authenticated role can call the guarded reconciliation listing'
);
SELECT ok(
  NOT has_function_privilege('anon', 'public.list_user_provisioning_reconciliations()', 'EXECUTE'),
  'anonymous clients cannot list provisioning reconciliations'
);
SELECT ok(
  has_function_privilege('service_role', 'private.current_audit_actor_id()', 'EXECUTE'),
  'service role can use the trusted service audit actor resolver'
);
SELECT ok(
  NOT has_function_privilege('authenticated', 'private.current_audit_actor_id()', 'EXECUTE'),
  'authenticated clients cannot call the service audit actor resolver'
);


SELECT ok(
  NOT (SELECT p.prosecdef
         FROM pg_catalog.pg_proc p
        WHERE p.oid = 'public.begin_user_provisioning(uuid,uuid,uuid,jsonb)'::regprocedure),
  'begin provisioning runs as invoker with service-role checks'
);
SELECT ok(
  NOT (SELECT p.prosecdef
         FROM pg_catalog.pg_proc p
        WHERE p.oid = 'public.record_user_provisioning_auth_invite(uuid,uuid)'::regprocedure),
  'Auth invitation recording runs as invoker'
);
SELECT ok(
  NOT (SELECT p.prosecdef
         FROM pg_catalog.pg_proc p
        WHERE p.oid = 'public.mark_user_provisioning_reconciliation(uuid,uuid,text)'::regprocedure),
  'reconciliation writes run as invoker'
);
SELECT ok(
  NOT (SELECT p.prosecdef
         FROM pg_catalog.pg_proc p
        WHERE p.oid = 'public.complete_user_provisioning(uuid,jsonb)'::regprocedure),
  'profile completion runs as invoker'
);
SELECT ok(
  (SELECT p.prosecdef
     FROM pg_catalog.pg_proc p
    WHERE p.oid = 'public.list_user_provisioning_reconciliations()'::regprocedure)
  AND pg_catalog.strpos(
    pg_catalog.pg_get_functiondef(
      'public.list_user_provisioning_reconciliations()'::regprocedure
    ),
    'is_active_app_user'
  ) > 0,
  'privileged reconciliation listing is definer-guarded by active Platform Admin checks'
);

SELECT * FROM finish();
ROLLBACK;
