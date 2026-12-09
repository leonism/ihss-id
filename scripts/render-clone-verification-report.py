#!/usr/bin/env python3
import argparse, json, hashlib, datetime as _dt

def load_json(path):
    raw = open(path, 'r', encoding='utf-8').read().strip()
    # psql may emit multiple lines; take last non-empty JSON object/array
    for line in reversed(raw.splitlines()):
        line=line.strip()
        if line.startswith('{') and line.endswith('}'):
            return json.loads(line)
    return json.loads(raw)

def has_grant(grants, schema, table, grantee, priv):
    return any(g['schema']==schema and g['table']==table and g['grantee']==grantee and g['privilege']==priv for g in grants)

def has_policy(policies, schema, table, name=None, cmd=None, permissive=None):
    for p in policies:
        if p['schema']==schema and p['table']==table:
            if name and p['policy']!=name: continue
            if cmd and p['cmd']!=cmd: continue
            if permissive and p['permissive']!=permissive: continue
            return p
    return None

def pols_for(policies, schema, table):
    return [p for p in policies if p['schema']==schema and p['table']==table]

def policy_applies(policy, role):
    roles = {str(r).strip('{}"').lower() for r in (policy.get('roles') or [])}
    return role.lower() in roles or 'public' in roles

def table_security_for(items, schema, table):
    for item in items:
        if item.get('schema') == schema and item.get('table') == table:
            return item
    return None

def effective_read_exposure(data, schema, table, role):
    security = table_security_for(data.get('table_security', []), schema, table)
    if security is None:
        return None
    if not security.get(f'{role}_select', False):
        return False
    if not security.get('rls_enabled', False):
        return True
    applicable = [
        p for p in pols_for(data.get('policies', []), schema, table)
        if p.get('cmd') in ('SELECT', 'ALL') and policy_applies(p, role)
    ]
    if any(str(p.get('permissive', '')).upper() == 'RESTRICTIVE' for p in applicable):
        return None
    return any(str(p.get('permissive', '')).upper() == 'PERMISSIVE' for p in applicable)

def view_opt(views, schema, name, key):
    for v in views:
        if v['schema']==schema and v['view']==name:
            opts = v.get('reloptions') or []
            for o in opts:
                if o == key or o.startswith(key+'='):
                    return o
    return None

def status_for(mode, baseline_exposed, remediated_ok, manual=False, not_verified=False, not_applicable=False):
    if not_applicable: return 'NOT_APPLICABLE'
    if manual: return 'MANUAL_REQUIRED'
    if not_verified: return 'NOT_VERIFIED'
    if mode == 'baseline':
        return 'BASELINE_EXPOSURE' if baseline_exposed else 'PASS'
    # remediated
    return 'PASS' if remediated_ok else 'FAIL'

def eval_findings(data, mode):
    grants = data.get('grants',[])
    policies = data.get('policies',[])
    parts = data.get('partitions',[])
    f08 = data.get('functions_f08',[])
    trigs = data.get('triggers',[])
    views = data.get('views',[])
    out = []

    # F-01/F-02: effective anonymous read estimate combines the SQL ACL,
    # PUBLIC inheritance, RLS state, and role-applicable permissive policies.
    for finding_id, table, title in (
        ('F-01','system_settings','Anonymous access to public.system_settings'),
        ('F-02','products','Anonymous access to public.products'),
    ):
        exposed = effective_read_exposure(data, 'public', table, 'anon')
        security = table_security_for(data.get('table_security', []), 'public', table)
        out.append({
            'id':finding_id,'title':title,
            'expected_baseline':'historical anonymous effective read exposure may be present',
            'expected_remediated':'no effective anonymous read access',
            'observed':{
                'table_security':security,
                'anon_select_explicit_grant':has_grant(grants,'public',table,'anon','SELECT'),
                'public_select_grant':has_grant(grants,'public',table,'PUBLIC','SELECT') or has_grant(grants,'public',table,'public','SELECT'),
                'policies':pols_for(policies,'public',table)
            },
            'status':status_for(mode, baseline_exposed=exposed is True, remediated_ok=exposed is False, not_verified=exposed is None),
            'limitations':'Catalog-only effective-read estimate. Restrictive policy expressions are not evaluated against row data. No settings or product rows are returned.',
            'manual_required':exposed is None
        })

    # F-03: this collector only inventories the products table. It does not
    # prove the complete catalog set or administrator CRUD path. Never mark
    # the remediated state as a full pass on this evidence alone.
    products_security = table_security_for(data.get('table_security', []), 'public', 'products')
    auth_write_acl = bool(products_security) and any(
        products_security.get(f'authenticated_{priv.lower()}', False)
        for priv in ('INSERT','UPDATE','DELETE')
    )
    products_write_policies = [
        p for p in pols_for(policies,'public','products')
        if p.get('cmd') in ('INSERT','UPDATE','DELETE','ALL')
        and str(p.get('permissive','')).upper() == 'PERMISSIVE'
        and policy_applies(p,'authenticated')
    ]
    def grants_all_authenticated_rows(expression):
        normalized = str(expression or '').strip().lower().replace(' ', '')
        return normalized in ('true','(true)') or (
            'auth.role()' in normalized and "'authenticated'" in normalized
        )
    broad_write_policy = any(
        grants_all_authenticated_rows(p.get('qual'))
        and grants_all_authenticated_rows(p.get('with_check'))
        for p in products_write_policies
        if p.get('cmd') in ('INSERT','UPDATE','ALL')
    ) or any(
        grants_all_authenticated_rows(p.get('qual'))
        for p in products_write_policies
        if p.get('cmd') in ('DELETE','ALL')
    )
    rls_disabled_for_products = bool(products_security and not products_security.get('rls_enabled', False))
    known_write_exposure = auth_write_acl and (rls_disabled_for_products or broad_write_policy)
    f03_insufficient = products_security is None or (
        auth_write_acl and products_security.get('rls_enabled', False) and not broad_write_policy
    )
    out.append({
        'id':'F-03','title':'Authenticated catalog write access',
        'expected_baseline':'authenticated may have broad catalog write grants and all-authenticated write policies',
        'expected_remediated':'all catalog writes are gated to approved administrators',
        'observed':{
            'table_security':products_security,
            'authenticated_effective_write_acl':auth_write_acl,
            'authenticated_insert_direct_grant':has_grant(grants,'public','products','authenticated','INSERT'),
            'authenticated_update_direct_grant':has_grant(grants,'public','products','authenticated','UPDATE'),
            'authenticated_delete_direct_grant':has_grant(grants,'public','products','authenticated','DELETE'),
            'broad_write_policy_detected':broad_write_policy,
            'write_policies':products_write_policies,
            'policies':pols_for(policies,'public','products')
        },
        'status':status_for(mode, baseline_exposed=known_write_exposure, remediated_ok=False, not_verified=(f03_insufficient or mode=='remediated')),
        'limitations':'Only products is currently included in the synthetic catalogue. Predicate-shape inspection cannot prove all catalog tables or administrator CRUD behavior; other policy shapes remain unverified.',
        'manual_required':True
    })

    # F-04
    audit_policies = pols_for(policies,'public','audit_logs')
    audit_table_security = table_security_for(data.get('table_security', []), 'public', 'audit_logs')
    auth_read_audit = bool(audit_table_security and audit_table_security.get('authenticated_select', False))
    audit_rls_disabled = bool(audit_table_security and not audit_table_security.get('rls_enabled', False))
    broad = any(
        p.get('cmd') in ('SELECT','ALL')
        and str(p.get('permissive','')).upper() == 'PERMISSIVE'
        and ('authenticated' in (p.get('roles') or []) or 'public' in (p.get('roles') or []))
        and str(p.get('qual') or '').strip().lower() in ('true','(true)')
        for p in audit_policies
    )
    scoped_admin = any(
        p.get('cmd') in ('SELECT','ALL')
        and str(p.get('permissive','')).upper() == 'PERMISSIVE'
        and 'authenticated' in (p.get('roles') or [])
        and str(p.get('qual') or '').strip().lower() not in ('','true','(true)')
        and 'get_auth_role' in str(p.get('qual') or '').lower()
        for p in audit_policies
    )
    out.append({
        'id':'F-04','title':'public.audit_logs access boundary',
        'expected_baseline':'broad authenticated read may exist',
        'expected_remediated':'authenticated SELECT remains gated by a scoped administrator policy',
        'observed':{'table_security':audit_table_security,'authenticated_effective_select':auth_read_audit,'rls_disabled':audit_rls_disabled,'broad_permissive_read':broad,'scoped_admin_policy_detected':scoped_admin,'policies':audit_policies},
        'status':status_for(mode, baseline_exposed=(auth_read_audit and (audit_rls_disabled or broad)), remediated_ok=False, not_verified=(audit_table_security is None or mode=='remediated')),
        'limitations':'A scoped administrator policy shape is inventoried, but JWT claim evaluation and administrator positive/negative reads are not behaviorally exercised; remediated state therefore remains unverified.',
        'manual_required':True
    })

    # F-05: require relation/sequence/schema/function and default ACL snapshots.
    object_privileges = data.get('object_privileges')
    default_privileges = data.get('default_privileges')
    database_privileges = data.get('database_privileges')
    role_memberships = data.get('role_memberships')
    dangerous = []
    risk_privileges = {'INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER','CREATE','EXECUTE'}
    if isinstance(object_privileges, list):
        for item in object_privileges:
            grantee = str(item.get('grantee','')).lower()
            privilege = str(item.get('privilege','')).upper()
            obj_type = str(item.get('object_type','')).lower()
            untrusted = grantee in ('anon','authenticated','public')
            risky = (
                (obj_type in ('table','partitioned table','view','materialized view','sequence','relation') and privilege in risk_privileges - {'CREATE'})
                or (obj_type == 'schema' and privilege == 'CREATE')
                or (obj_type == 'function' and privilege == 'EXECUTE' and bool(item.get('security_definer')) and untrusted)
            )
            if untrusted and risky:
                dangerous.append(item)
    if isinstance(default_privileges, list):
        for item in default_privileges:
            if str(item.get('grantee','')).lower() in ('anon','authenticated','public') and str(item.get('privilege','')).upper() in risk_privileges:
                dangerous.append(item)
    complete = (
        isinstance(object_privileges, list)
        and isinstance(default_privileges, list)
        and isinstance(database_privileges, list)
        and isinstance(role_memberships, list)
    )
    privileged_memberships = [
        membership for membership in (role_memberships or [])
        if str(membership.get('member','')).lower() in ('anon','authenticated')
        and any(bool(membership.get(flag)) for flag in (
            'granted_role_superuser',
            'granted_role_bypassrls',
            'granted_role_createrole',
            'granted_role_createdb',
            'granted_role_replication'
        ))
    ]
    # The repository has no owner-approved effective-grant matrix yet.
    approved_acl_matrix = bool(data.get('approved_acl_matrix', False))
    out.append({
        'id':'F-05','title':'Excessive grants and privileges',
        'expected_baseline':'excessive grants to anon/authenticated/PUBLIC may exist across object types',
        'expected_remediated':'no unnecessary write, schema CREATE, or untrusted SECURITY DEFINER EXECUTE grants',
        'observed':{
            'object_privilege_count':len(object_privileges or []),
            'default_privilege_count':len(default_privileges or []),
            'database_privileges':database_privileges or [],
            'role_memberships':role_memberships or [],
            'privileged_untrusted_memberships':privileged_memberships,
            'approved_acl_matrix':approved_acl_matrix,
            'dangerous_grant_count':len(dangerous),
            'dangerous_grants_sample':dangerous[:40]
        },
        'status':status_for(
            mode,
            baseline_exposed=len(dangerous)>0 or len(privileged_memberships)>0,
            remediated_ok=complete and approved_acl_matrix and len(dangerous)==0 and len(privileged_memberships)==0,
            not_verified=(
                not complete
                or (mode == 'remediated' and not approved_acl_matrix)
                or (mode == 'baseline' and not approved_acl_matrix and not dangerous and not privileged_memberships)
            )
        ),
        'limitations':'Explicit relation, sequence, schema, routine, database and default-privilege ACLs are inventoried. An owner-approved effective-grant matrix is not present, and transitive role inheritance/behavioral authorization are not certified.',
        'manual_required':(not complete or not approved_acl_matrix)
    })

    # F-06: assess the parent and all dynamically discovered children.
    parent_security = table_security_for(data.get('table_security', []), 'audit', 'logs')
    parent_missing = parent_security is None
    parent_bad = (
        parent_missing
        or not parent_security.get('rls_enabled', False)
        or parent_security.get('anon_select', False)
        or parent_security.get('authenticated_select', False)
    )
    parts_bad = [p for p in parts if (not p.get('rls_enabled')) or p.get('anon_select') or p.get('authenticated_select')]
    no_parts = len(parts) == 0
    insufficient = parent_missing or no_parts
    baseline_exposed = (not parent_missing and parent_bad) or len(parts_bad) > 0
    remediated_ok = (not insufficient and not parent_bad and len(parts_bad) == 0)
    out.append({
        'id':'F-06','title':'audit.logs parent and partition RLS/grants',
        'expected_baseline':'parent/children may lack RLS/default-deny hardening',
        'expected_remediated':'parent and every discovered child have RLS enabled and no unintended anon/authenticated effective SELECT',
        'observed':{
            'parent':parent_security,
            'partition_count':len(parts),
            'noncompliant_count':len(parts_bad),
            'noncompliant_sample':[p['child'] for p in parts_bad[:25]]
        },
        'status':status_for(mode, baseline_exposed=baseline_exposed, remediated_ok=remediated_ok, not_verified=insufficient),
        'limitations':'Parent and child metadata are inspected dynamically. No rows or child contents are read. Effective privilege checks include inherited/PUBLIC ACLs.',
        'manual_required':insufficient
    })

    # F-07
    f = next((
        fn for fn in f08
        if fn.get('schema') == 'public'
        and fn.get('name') == 'set_audit_context'
        and ''.join(str(fn.get('arg_types','')).split()) == 'text,text'
    ), None)
    exposed = bool(f and f.get('security_definer') and (f.get('anon_execute') or f.get('authenticated_execute')))
    rem_ok = bool(f and f.get('security_definer') and (not f.get('anon_execute')) and (not f.get('authenticated_execute')) and f.get('service_role_execute'))
    out.append({
        'id':'F-07','title':'set_audit_context trust boundary',
        'expected_baseline':'function may be executable by untrusted roles',
        'expected_remediated':'anon/authenticated cannot execute; service_role can execute; definer/search_path reviewed',
        'observed':{'function':f},
        'status':status_for(mode, baseline_exposed=exposed, remediated_ok=False, not_verified=(mode=='remediated' or f is None or not f.get('security_definer'))),
        'limitations':'Catalog inspection only. Metadata spoofing resistance, actor attribution, and trigger-path integrity require separate behavioral evidence.',
        'manual_required':True
    })

    # F-08
    expected = {
        ('public','get_auth_role',''),
        ('public','get_auth_vendor_id',''),
        ('public','get_user_facility_id',''),
        ('public','set_audit_context','text, text'),
        ('public','generate_facility_code',''),
        ('public','set_updated_at',''),
        ('public','update_products_updated_at',''),
        ('public','update_updated_at_column',''),
        ('audit','create_monthly_partition','date'),
    }
    seen = set()
    bad=[]
    for fn in f08:
        key=(fn['schema'],fn['name'],fn.get('arg_types',fn.get('args','')))
        seen.add(key)
        cfg = fn.get('proconfig') or []
        configured = [str(x).split('=',1)[1].strip().replace(' ', '') for x in cfg if isinstance(x,str) and x.startswith('search_path=')]
        safe_sp = len(configured) == 1 and configured[0] == 'pg_catalog'
        if not safe_sp:
            bad.append({'function':key,'reason':'search_path_not_restricted_to_pg_catalog','configured':configured})
    missing = [list(x) for x in sorted(expected - seen)]
    rem_ok = (len(missing)==0 and len(bad)==0)
    baseline_exposed = len(bad)>0 or len(missing)>0
    out.append({
        'id':'F-08','title':'Mutable search_path functions (9)',
        'expected_baseline':'one or more target functions missing pinned search_path',
        'expected_remediated':'all 9 present with pinned search_path and reviewed definitions',
        'observed':{'missing':missing,'mutable_or_missing':bad,'functions':f08},
        'status':status_for(mode, baseline_exposed=baseline_exposed, remediated_ok=False, not_verified=(mode=='remediated' or len(missing)>0)),
        'limitations':'Pinned search_path metadata is inventoried. Function-body schema qualification, trusted schema ownership, and dependency impact still require manual review. Missing expected function identities are NOT_VERIFIED.',
        'manual_required':True
    })

    # F-09
    sp = (data.get('schema_privs') or {}).get('audit') or {}
    anon_u = sp.get('anon_usage')
    auth_u = sp.get('authenticated_usage')
    svc_u = sp.get('service_role_usage')
    audit_schema_exists = sp.get('schema_exists')
    if anon_u is None or auth_u is None or audit_schema_exists is not True:
        out.append({
            'id':'F-09','title':'audit schema access',
            'expected_baseline':'anon/authenticated may have audit schema USAGE',
            'expected_remediated':'only approved roles retain audit USAGE',
            'observed':{'schema_privs':sp},
            'status':'NOT_VERIFIED',
            'limitations':'Schema privilege evidence missing.',
            'manual_required':False
        })
    else:
        exposed = bool(anon_u or auth_u)
        rem_ok = (anon_u is False and auth_u is False)
        out.append({
            'id':'F-09','title':'audit schema access',
            'expected_baseline':'anon/authenticated may have audit schema USAGE',
            'expected_remediated':'only approved roles retain audit USAGE; service_role only if approved',
            'observed':{'anon_usage':anon_u,'authenticated_usage':auth_u,'service_role_usage':svc_u},
            'status':status_for(mode, baseline_exposed=exposed, remediated_ok=rem_ok, not_verified=(audit_schema_exists is not True)),
            'limitations':'USAGE inspected. Broader schema ACL/default-privilege review may still be needed.',
            'manual_required':False
        })

    # F-10
    out.append({
        'id':'F-10','title':'Supabase Auth leaked-password protection',
        'expected_baseline':'unknown/manual',
        'expected_remediated':'enabled and verified with UX/compat evidence',
        'observed':{'source':'none (hosted Auth config not SQL-readable)'},
        'status':'MANUAL_REQUIRED',
        'limitations':'No SQL probe possible.',
        'manual_required':True
    })

    # F-11
    fk = data.get('fk_index_evidence') or {}
    out.append({
        'id':'F-11','title':'Index and partition hygiene',
        'expected_baseline':'known FK/index/partition hygiene risks may exist',
        'expected_remediated':'risks reviewed; no unsafe auto changes',
        'observed':{'fk_index_evidence':fk,'note':'inventory-only; no EXPLAIN ANALYZE/index creation/drop performed'},
        'status':'NOT_VERIFIED',
        'limitations':'Requires DBA/perf review and safe plan evidence. No index/partition changes made.',
        'manual_required':True
    })

    # F-12
    capture_triggers = [
        t for t in trigs
        if t.get('function_schema') == 'audit' and t.get('function_name') == 'capture_change'
    ]
    public_triggers = [
        t for t in trigs
        if t.get('function_schema') == 'public' and t.get('function_name') == 'handle_audit_log'
    ]
    capture_tables = sorted({f"{t.get('relation_schema')}.{t.get('relation')}" for t in capture_triggers})
    public_tables = sorted({f"{t.get('relation_schema')}.{t.get('relation')}" for t in public_triggers})
    out.append({
        'id':'F-12','title':'Duplicate audit trigger families',
        'expected_baseline':'both historical trigger families and source-table attachment sets inventoried',
        'expected_remediated':'both families retained pending approved row-level correlation and reconciliation',
        'observed':{
            'capture_change_trigger_count':len(capture_triggers),
            'handle_audit_log_trigger_count':len(public_triggers),
            'capture_change_source_tables':capture_tables,
            'handle_audit_log_source_tables':public_tables,
            'same_source_table_set':bool(capture_tables) and capture_tables == public_tables
        },
        'status':'NOT_VERIFIED',
        'limitations':'Catalog inventory only. Trigger presence and matching source-table sets do not prove event-level equivalence, ordering, completeness, or data parity.',
        'manual_required':True
    })

    # F-13
    v_a = view_opt(views,'public','v_audit_logs','security_invoker=true') or view_opt(views,'public','v_audit_logs','security_invoker=on')
    v_d = view_opt(views,'public','v_dashboard_stats','security_invoker=true') or view_opt(views,'public','v_dashboard_stats','security_invoker=on')
    exists_a = any(v['schema']=='public' and v['view']=='v_audit_logs' for v in views)
    exists_d = any(v['schema']=='public' and v['view']=='v_dashboard_stats' for v in views)
    both = bool(v_a and v_d)
    if not (exists_a and exists_d):
        status='NOT_VERIFIED'
    else:
        status=status_for(mode, baseline_exposed=not both, remediated_ok=False, not_verified=(mode=='remediated'))
    out.append({
        'id':'F-13','title':'Security-invoker views',
        'expected_baseline':'views may lack security_invoker',
        'expected_remediated':'both views have security_invoker enabled',
        'observed':{'v_audit_logs_security_invoker':v_a,'v_dashboard_stats_security_invoker':v_d,'views':views},
        'status': status,
        'limitations':'reloptions inspected; dependency privileges and effective underlying grants/RLS are not fully evaluated. Missing views => NOT_VERIFIED.',
        'manual_required':True
    })

    # F-14
    parent = pols_for(policies,'audit','logs')
    audit_parent_exists = table_security_for(data.get('table_security', []), 'audit', 'logs') is not None
    broad = [
        p for p in parent
        if p.get('cmd') in ('SELECT','ALL')
        and str(p.get('permissive','')).upper() == 'PERMISSIVE'
        and str(p.get('qual') or '').strip().lower() in ('true','(true)')
    ]
    scoped_select = [
        p for p in parent
        if p.get('cmd') in ('SELECT','ALL')
        and str(p.get('qual') or '').strip().lower() not in ('','true','(true)')
    ]
    known_exposure = len(broad) > 0
    sufficient_policy_evidence = len(parent) > 0
    out.append({
        'id':'F-14','title':'Permissive audit.logs parent policy',
        'expected_baseline':'broad permissive parent SELECT policy may exist',
        'expected_remediated':'no broad permissive true policy; at least one scoped SELECT policy remains',
        'observed':{
            'parent_exists':audit_parent_exists,
            'parent_policies':parent,
            'broad_true_policies':broad,
            'scoped_select_policies':scoped_select
        },
        'status':status_for(
            mode,
            baseline_exposed=known_exposure,
            remediated_ok=(not known_exposure and len(scoped_select)>0),
            not_verified=(not audit_parent_exists or not sufficient_policy_evidence)
        ),
        'limitations':'Policy commands, permissive/restrictive semantics, role scope, USING and WITH CHECK are inventoried. Row-level authorization is not executed.',
        'manual_required':False
    })

    return out

def summarize(findings):
    counts = {}
    for f in findings:
        counts[f['status']] = counts.get(f['status'],0)+1
    unresolved = [f['id'] for f in findings if f['status'] in ('FAIL','MANUAL_REQUIRED','NOT_VERIFIED')]
    overall = 'NOT_SECURE_OR_INCOMPLETE' if unresolved else ('BASELINE_CAPTURED' if any(f['status']=='BASELINE_EXPOSURE' for f in findings) else 'PASS')
    return {'counts':counts,'unresolved_findings':unresolved,'overall':overall}

def validate_report(report):
    expected_ids = [f'F-{number:02d}' for number in range(1, 15)]
    valid_statuses = {'PASS','FAIL','BASELINE_EXPOSURE','MANUAL_REQUIRED','NOT_APPLICABLE','NOT_VERIFIED'}
    required_top = (
        'schema_version','harness_version','commit_sha','timestamp_utc','mode',
        'execution_mode','project_ref','verified_host','verified_db',
        'postgresql_server_version_num','provenance_sha256','findings','summary','overall'
    )
    if any(key not in report for key in required_top):
        raise ValueError('report is missing a required top-level field')
    if report.get('mode') not in ('baseline','remediated'):
        raise ValueError('invalid verification mode')
    if report.get('execution_mode') != 'read_only':
        raise ValueError('unexpected execution mode')
    if int(report.get('postgresql_server_version_num', 0)) // 10000 != 17:
        raise ValueError('report must record PostgreSQL major version 17')
    import re
    if not re.fullmatch(r'[a-z0-9]{20}', str(report.get('project_ref',''))):
        raise ValueError('invalid project reference in report')
    if report.get('verified_host') != f"db.{report['project_ref']}.supabase.co":
        raise ValueError('report host/reference identity mismatch')
    if not (re.fullmatch(r'[0-9a-f]{64}', str(report.get('provenance_sha256',''))) or
            (report.get('commit_sha') == 'local-synthetic' and report.get('provenance_sha256') == 'synthetic')):
        raise ValueError('invalid provenance reference hash')
    findings = report.get('findings')
    if not isinstance(findings, list) or len(findings) != 14:
        raise ValueError('report must contain exactly 14 finding objects')
    ids = [finding.get('id') for finding in findings]
    if ids != expected_ids or len(set(ids)) != len(ids):
        raise ValueError('finding IDs must be exactly F-01 through F-14 in order')
    required = ('title','expected_baseline','expected_remediated','observed','status','limitations','manual_required')
    for finding in findings:
        if any(key not in finding for key in required):
            raise ValueError(f"incomplete finding object: {finding.get('id')}")
        if finding['status'] not in valid_statuses:
            raise ValueError(f"invalid status for {finding['id']}")
        if not isinstance(finding['observed'], dict) or not isinstance(finding['limitations'], str):
            raise ValueError(f"invalid evidence shape for {finding['id']}")
    calculated = summarize(findings)
    if report.get('summary') != calculated or report.get('overall') != calculated['overall']:
        raise ValueError('report summary does not match finding statuses')
    if calculated['unresolved_findings'] and calculated['overall'] == 'PASS':
        raise ValueError('unresolved findings cannot yield an overall PASS')
    if report['mode'] == 'baseline' and any(f['status'] == 'BASELINE_EXPOSURE' for f in findings) and report['overall'] == 'PASS':
        raise ValueError('baseline exposures cannot yield an overall PASS')
    serialized = json.dumps(report, sort_keys=True)
    secret_patterns = (
        r'postgres(?:ql)?://[^\s]+',
        r'(?i)bearer\s+[a-z0-9._~-]{12,}',
        r'eyJ[a-zA-Z0-9_-]{10,}\.[a-zA-Z0-9_-]{10,}',
    )
    import re
    if any(re.search(pattern, serialized) for pattern in secret_patterns):
        raise ValueError('sensitive connection/token material found in report')
    return True

def to_markdown(report):
    lines=[]
    lines.append('# Phase 3.3-C Clone Verification Report')
    lines.append('')
    lines.append('> Synthetic/approved-clone verification evidence only. No production access. No remediation performed by this report.')
    lines.append('')
    for k in ['schema_version','harness_version','commit_sha','timestamp_utc','mode','execution_mode','project_ref','verified_host','verified_db','postgresql_server_version_num','provenance_sha256','overall']:
        lines.append(f'- **{k}**: `{report.get(k,"")}`')
    lines.append('')
    lines.append('## Summary')
    lines.append('')
    lines.append(f"- overall: `{report['summary']['overall']}`")
    lines.append(f"- counts: `{json.dumps(report['summary']['counts'], sort_keys=True)}`")
    lines.append(f"- unresolved: `{', '.join(report['summary']['unresolved_findings']) or 'none'}`")
    lines.append('')
    lines.append('## Findings')
    lines.append('')
    lines.append('| ID | Status | Title | Manual |')
    lines.append('|---|---|---|---|')
    for f in report['findings']:
        lines.append(f"| {f['id']} | {f['status']} | {f['title']} | {'yes' if f.get('manual_required') else 'no'} |")
    lines.append('')
    lines.append('## Finding evidence')
    lines.append('')
    for f in report['findings']:
        lines.append(f"### {f['id']}: {f['title']}")
        lines.append('')
        lines.append(f"- **Status:** `{f['status']}`")
        lines.append(f"- **Baseline expectation:** {f['expected_baseline']}")
        lines.append(f"- **Remediated expectation:** {f['expected_remediated']}")
        lines.append(f"- **Manual required:** {'yes' if f.get('manual_required') else 'no'}")
        lines.append(f"- **Limitations:** {f['limitations']}")
        lines.append('')
        lines.append('Observed evidence:')
        lines.append('')
        lines.append('```json')
        lines.append(json.dumps(f['observed'], indent=2, sort_keys=True, default=str))
        lines.append('```')
        lines.append('')
    lines.append('## Limitations')
    lines.append('')
    for f in report['findings']:
        lines.append(f"- {f['id']}: {f['limitations']}")
    lines.append('')
    return '\n'.join(lines) + '\n'

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--json-in', required=True)
    ap.add_argument('--json-out', required=True)
    ap.add_argument('--md-out', required=True)
    ap.add_argument('--mode', required=True)
    ap.add_argument('--project-ref', required=True)
    ap.add_argument('--host', required=True)
    ap.add_argument('--dbname', required=True)
    ap.add_argument('--pg-version-num', required=True)
    ap.add_argument('--provenance-sha256', required=True)
    ap.add_argument('--commit', required=True)
    args = ap.parse_args()

    evidence = load_json(args.json_in)
    findings = eval_findings(evidence, args.mode)
    report = {
        'schema_version':'3.3-c.report.v1',
        'harness_version':'phase-3-3-c-v1',
        'commit_sha':args.commit,
        'timestamp_utc':_dt.datetime.now(_dt.timezone.utc).replace(microsecond=0).isoformat().replace('+00:00','Z'),
        'mode':args.mode,
        'execution_mode':'read_only',
        'project_ref':args.project_ref,
        'verified_host':args.host,
        'verified_db':args.dbname,
        'postgresql_server_version_num':int(args.pg_version_num),
        'provenance_sha256':args.provenance_sha256,
        'identity':evidence.get('identity'),
        'inventory':evidence.get('inventory'),
        'findings':findings,
        'summary': summarize(findings),
        'notes':[
            'No credentials included.',
            'No production project accessed by this harness.',
            'Project ref/host identity checked; clone lineage requires owner-attested provenance.',
            'Catalog inspection only; no behavioral mutation probes executed.'
        ]
    }
    report['overall'] = report['summary']['overall']
    validate_report(report)
    serialized = json.dumps(report, indent=2, sort_keys=False) + '\n'
    parsed = json.loads(serialized)
    validate_report(parsed)
    markdown = to_markdown(parsed)
    if not all(f"### {finding_id}:" in markdown for finding_id in [f"F-{n:02d}" for n in range(1,15)]):
        raise ValueError('Markdown report does not contain all 14 findings')
    with open(args.json_out,'w',encoding='utf-8') as stream:
        stream.write(serialized)
    with open(args.md_out,'w',encoding='utf-8') as stream:
        stream.write(markdown)

if __name__=='__main__':
    main()
