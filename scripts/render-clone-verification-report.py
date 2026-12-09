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

    # F-01
    anon_read = has_grant(grants,'public','system_settings','anon','SELECT') or any(p['table']=='system_settings' and p['schema']=='public' and p['cmd'] in ('SELECT','ALL') and 'anon' in (p.get('roles') or []) for p in policies)
    out.append({
        'id':'F-01','title':'Anonymous access to public.system_settings',
        'expected_baseline':'anonymous SELECT/grant or permissive anon policy may exist (historical exposure)',
        'expected_remediated':'no anon SELECT, no anon/public permissive read policy',
        'observed':{'anon_select_grant': has_grant(grants,'public','system_settings','anon','SELECT'), 'policies': pols_for(policies,'public','system_settings')},
        'status': status_for(mode, baseline_exposed=anon_read, remediated_ok=not anon_read),
        'limitations':'Catalog/RLS metadata only; no setting values read.',
        'manual_required':False
    })

    # F-02
    anon_read_p = has_grant(grants,'public','products','anon','SELECT') or any(p['table']=='products' and p['schema']=='public' and p['cmd'] in ('SELECT','ALL') and 'anon' in (p.get('roles') or []) for p in policies)
    out.append({
        'id':'F-02','title':'Anonymous access to public.products',
        'expected_baseline':'anonymous product read exposure may exist',
        'expected_remediated':'no anon SELECT/policy unless explicitly approved (default deny)',
        'observed':{'anon_select_grant': has_grant(grants,'public','products','anon','SELECT'), 'policies': pols_for(policies,'public','products')},
        'status': status_for(mode, baseline_exposed=anon_read_p, remediated_ok=not anon_read_p),
        'limitations':'Catalog/RLS metadata only; no product rows read.',
        'manual_required':False
    })

    # F-03
    auth_write = any(has_grant(grants,'public','products','authenticated',priv) for priv in ('INSERT','UPDATE','DELETE'))
    # remediated expects no broad authenticated table write grants; RLS policy may exist but grant gate matters
    rem_ok = not auth_write
    out.append({
        'id':'F-03','title':'Authenticated catalog write access',
        'expected_baseline':'authenticated may have broad catalog write grants',
        'expected_remediated':'authenticated lacks broad catalog write grants; admin-only path enforced by approved design',
        'observed':{'authenticated_insert':has_grant(grants,'public','products','authenticated','INSERT'),'authenticated_update':has_grant(grants,'public','products','authenticated','UPDATE'),'authenticated_delete':has_grant(grants,'public','products','authenticated','DELETE'),'policies':pols_for(policies,'public','products')},
        'status': status_for(mode, baseline_exposed=auth_write, remediated_ok=rem_ok),
        'limitations':'ACL/policy inspection only; no behavioral CRUD mutation executed.',
        'manual_required':False
    })

    # F-04
    audit_policies = pols_for(policies,'public','audit_logs')
    auth_read_audit = has_grant(grants,'public','audit_logs','authenticated','SELECT')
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
        'observed':{'authenticated_select_grant':auth_read_audit,'broad_permissive_read':broad,'scoped_admin_policy_detected':scoped_admin,'policies':audit_policies},
        'status':status_for(mode, baseline_exposed=(auth_read_audit and broad) or broad, remediated_ok=(auth_read_audit and not broad and scoped_admin), not_verified=(mode=='remediated' and not (auth_read_audit and not broad and scoped_admin))),
        'limitations':'Policy metadata only. JWT claim evaluation and administrator positive/negative reads are not behaviorally exercised.',
        'manual_required':True
    })

    # F-05
    # check dangerous privs on public tables for anon/authenticated
    dangerous = []
    for g in grants:
        if g['schema']=='public' and g['grantee'] in ('anon','authenticated') and g['privilege'] in ('TRUNCATE','TRIGGER','REFERENCES','DELETE','UPDATE','INSERT'):
            dangerous.append(g)
    out.append({
        'id':'F-05','title':'Excessive grants and privileges',
        'expected_baseline':'broad grants may exist',
        'expected_remediated':'least-privilege grants only; no unnecessary dangerous privileges',
        'observed':{'dangerous_grant_count':len(dangerous),'dangerous_grants_sample':dangerous[:25]},
        'status': status_for(mode, baseline_exposed=len(dangerous)>0, remediated_ok=len(dangerous)==0),
        'limitations':'Sampled in report; full grant matrix in evidence JSON fields. Default privileges not fully enumerated unless present in grants snapshot.',
        'manual_required':False
    })

    # F-06
    parts_bad = [p for p in parts if (not p.get('rls_enabled')) or p.get('anon_select') or p.get('authenticated_select')]
    no_parts = len(parts)==0
    out.append({
        'id':'F-06','title':'audit.logs partition RLS/grants',
        'expected_baseline':'partitions may lack RLS/default-deny hardening',
        'expected_remediated':'all partitions RLS enabled, no unintended anon/authenticated direct select',
        'observed':{'partition_count':len(parts),'noncompliant_count':len(parts_bad),'noncompliant_sample':[p['child'] for p in parts_bad[:25]]},
        'status': status_for(mode, baseline_exposed=(no_parts or len(parts_bad)>0), remediated_ok=(not no_parts and len(parts_bad)==0)),
        'limitations':'Dynamic partition discovery used. Row contents/counts not exposed.',
        'manual_required':False
    })

    # F-07
    f = next((
        fn for fn in f08
        if fn.get('schema') == 'public'
        and fn.get('name') == 'set_audit_context'
        and ''.join(str(fn.get('args','')).split()) == 'text,text'
    ), None)
    exposed = bool(f and (f.get('anon_execute') or f.get('authenticated_execute')))
    rem_ok = bool(f and (not f.get('anon_execute')) and (not f.get('authenticated_execute')) and f.get('service_role_execute'))
    out.append({
        'id':'F-07','title':'set_audit_context trust boundary',
        'expected_baseline':'function may be executable by untrusted roles',
        'expected_remediated':'anon/authenticated cannot execute; service_role can execute; definer/search_path reviewed',
        'observed':{'function':f},
        'status': status_for(mode, baseline_exposed=exposed, remediated_ok=rem_ok, not_verified=(f is None)),
        'limitations':'Catalog inspection only. Metadata spoofing behavior and trigger-path integrity not behaviorally proven.',
        'manual_required':False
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
        ('audit','create_monthly_partition','target_month date'),
    }
    seen = set()
    bad=[]
    for fn in f08:
        key=(fn['schema'],fn['name'],fn.get('args',''))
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
        'status': status_for(mode, baseline_exposed=baseline_exposed, remediated_ok=rem_ok),
        'limitations':'Presence/config inspected. Definition-body safety review and dependency impact require manual SQL review.',
        'manual_required':False
    })

    # F-09
    sp = (data.get('schema_privs') or {}).get('audit') or {}
    anon_u = sp.get('anon_usage')
    auth_u = sp.get('authenticated_usage')
    svc_u = sp.get('service_role_usage')
    if anon_u is None or auth_u is None:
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
            'status': status_for(mode, baseline_exposed=exposed, remediated_ok=rem_ok),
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
        status=status_for(mode, baseline_exposed=not both, remediated_ok=both)
    out.append({
        'id':'F-13','title':'Security-invoker views',
        'expected_baseline':'views may lack security_invoker',
        'expected_remediated':'both views have security_invoker enabled',
        'observed':{'v_audit_logs_security_invoker':v_a,'v_dashboard_stats_security_invoker':v_d,'views':views},
        'status': status,
        'limitations':'reloptions inspected; effective underlying grants/RLS still matter. Missing views => NOT_VERIFIED.',
        'manual_required':False
    })

    # F-14
    parent = pols_for(policies,'audit','logs')
    broad = [p for p in parent if p.get('cmd') in ('SELECT','ALL') and str(p.get('permissive','')).upper() == 'PERMISSIVE' and str(p.get('qual') or '').strip().lower() in ('true','(true)')]
    out.append({
        'id':'F-14','title':'Permissive audit.logs parent policy',
        'expected_baseline':'broad permissive parent SELECT policy may exist',
        'expected_remediated':'no broad permissive true policy; scoped policy only',
        'observed':{'parent_policies':parent,'broad_true_policies':broad},
        'status': status_for(mode, baseline_exposed=len(broad)>0, remediated_ok=len(broad)==0),
        'limitations':'Policy semantics inspected; no data rows returned.',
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

def to_markdown(report):
    lines=[]
    lines.append('# Phase 3.3-C Clone Verification Report')
    lines.append('')
    lines.append('> Synthetic/approved-clone verification evidence only. No production access. No remediation performed by this report.')
    lines.append('')
    for k in ['schema_version','commit_sha','timestamp_utc','mode','project_ref','verified_host','verified_db','postgresql_server_version','provenance_sha256','overall']:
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
    open(args.json_out,'w',encoding='utf-8').write(json.dumps(report, indent=2, sort_keys=False) + '\n')
    open(args.md_out,'w',encoding='utf-8').write(to_markdown(report))

if __name__=='__main__':
    main()
