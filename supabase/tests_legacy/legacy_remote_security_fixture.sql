-- Legacy remote security fixture (isolated). NO live connection.
-- Purpose: reproduce verified remote policy/grant/trigger shapes for F-01..F-14
-- regression tests. This is NOT the canonical IHSS schema.
--
-- Simplifications (explicit):
-- - Uses minimal columns needed for policy/grant behavior.
-- - Recreates only roles/policies/functions/triggers named in Phase 3.3-B findings.
-- - Does not recreate full 28-table legacy data model.
-- - Uses Supabase-style roles when present (anon/authenticated/service_role).
-- - Auth identity is simulated via request.jwt.claim.* GUCs, matching Supabase.

CREATE SCHEMA IF NOT EXISTS audit;
CREATE SCHEMA IF NOT EXISTS auth;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN CREATE ROLE anon NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN CREATE ROLE service_role NOLOGIN BYPASSRLS; END IF;
END $$;

-- Minimal auth stubs for vanilla Postgres smoke (Supabase provides real ones).
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid
LANGUAGE sql STABLE AS $$ SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
CREATE OR REPLACE FUNCTION auth.role() RETURNS text
LANGUAGE sql STABLE AS $$ SELECT NULLIF(current_setting('request.jwt.claim.role', true), '') $$;
GRANT USAGE ON SCHEMA auth TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION auth.uid() TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION auth.role() TO anon, authenticated, service_role;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    CREATE ROLE service_role NOLOGIN BYPASSRLS;
  END IF;
END $$;

-- Minimal role lookup used by legacy policies.
CREATE TABLE IF NOT EXISTS public.users (
  id uuid PRIMARY KEY,
  role text NOT NULL
);

CREATE OR REPLACE FUNCTION public.get_auth_role()
RETURNS text
LANGUAGE sql
STABLE
-- INTENTIONALLY mutable search_path to mirror remote F-08.
AS $$ SELECT role FROM public.users WHERE id = auth.uid() LIMIT 1 $$;

-- F-01/F-02/F-03/F-05 surfaces.
CREATE TABLE IF NOT EXISTS public.system_settings (
  id int PRIMARY KEY,
  slack_webhook_url text
);
INSERT INTO public.system_settings (id, slack_webhook_url)
VALUES (1, 'https://hooks.slack.test/services/SECRET')
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.products (
  id int PRIMARY KEY,
  name text
);
INSERT INTO public.products (id, name) VALUES (1, 'Legacy product') ON CONFLICT (id) DO NOTHING;

-- Legacy broad grants (F-05).
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT SELECT ON public.system_settings TO anon, authenticated;
GRANT SELECT ON public.products TO anon, authenticated;
GRANT ALL ON public.products TO anon, authenticated; -- remote-observed broad grant shape
GRANT SELECT ON public.users TO authenticated;

-- Catalog permissive policy shape (F-03) - simplified.
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS products_authenticated_all ON public.products;
CREATE POLICY products_authenticated_all ON public.products
  FOR ALL TO PUBLIC
  USING (auth.role() = 'authenticated')
  WITH CHECK (auth.role() = 'authenticated');
-- Legacy exposure shape (F-02): anon/public read policy existed.
DROP POLICY IF EXISTS products_public_read ON public.products;
CREATE POLICY products_public_read ON public.products
  FOR SELECT TO PUBLIC USING (true);

ALTER TABLE public.system_settings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS system_settings_read ON public.system_settings;
CREATE POLICY system_settings_read ON public.system_settings
  FOR SELECT TO PUBLIC USING (true);

-- public.audit_logs (F-04).
CREATE TABLE IF NOT EXISTS public.audit_logs (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  actor_id uuid,
  action text,
  table_name text,
  record_id text,
  old_data jsonb,
  new_data jsonb,
  created_at timestamptz DEFAULT now()
);
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS audit_logs_read_all ON public.audit_logs;
CREATE POLICY audit_logs_read_all ON public.audit_logs
  FOR SELECT TO authenticated USING (true); -- F-04
DROP POLICY IF EXISTS audit_logs_admin_read ON public.audit_logs;
CREATE POLICY audit_logs_admin_read ON public.audit_logs
  FOR SELECT TO authenticated
  USING (public.get_auth_role() IN ('thc_admin','administrator','dinas_kesehatan','kemenkes'));

GRANT SELECT, INSERT ON public.audit_logs TO authenticated;
GRANT SELECT, INSERT ON public.audit_logs TO anon;

-- audit.logs parent + 24 children (F-06/F-14/F-09).
CREATE TABLE IF NOT EXISTS audit.logs (
  id bigint GENERATED ALWAYS AS IDENTITY,
  actor_id uuid,
  action text,
  target_table text,
  target_id uuid,
  transaction_id bigint,
  pre_state jsonb,
  post_state jsonb,
  delta jsonb,
  client_ip inet,
  user_agent text,
  created_at timestamptz NOT NULL DEFAULT now()
) PARTITION BY RANGE (created_at);

CREATE TABLE IF NOT EXISTS audit.logs_2026_01 PARTITION OF audit.logs FOR VALUES FROM ('2026-01-01') TO ('2026-02-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_02 PARTITION OF audit.logs FOR VALUES FROM ('2026-02-01') TO ('2026-03-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_03 PARTITION OF audit.logs FOR VALUES FROM ('2026-03-01') TO ('2026-04-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_04 PARTITION OF audit.logs FOR VALUES FROM ('2026-04-01') TO ('2026-05-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_05 PARTITION OF audit.logs FOR VALUES FROM ('2026-05-01') TO ('2026-06-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_06 PARTITION OF audit.logs FOR VALUES FROM ('2026-06-01') TO ('2026-07-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_07 PARTITION OF audit.logs FOR VALUES FROM ('2026-07-01') TO ('2026-08-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_08 PARTITION OF audit.logs FOR VALUES FROM ('2026-08-01') TO ('2026-09-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_09 PARTITION OF audit.logs FOR VALUES FROM ('2026-09-01') TO ('2026-10-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_10 PARTITION OF audit.logs FOR VALUES FROM ('2026-10-01') TO ('2026-11-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_11 PARTITION OF audit.logs FOR VALUES FROM ('2026-11-01') TO ('2026-12-01');
CREATE TABLE IF NOT EXISTS audit.logs_2026_12 PARTITION OF audit.logs FOR VALUES FROM ('2026-12-01') TO ('2027-01-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_01 PARTITION OF audit.logs FOR VALUES FROM ('2027-01-01') TO ('2027-02-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_02 PARTITION OF audit.logs FOR VALUES FROM ('2027-02-01') TO ('2027-03-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_03 PARTITION OF audit.logs FOR VALUES FROM ('2027-03-01') TO ('2027-04-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_04 PARTITION OF audit.logs FOR VALUES FROM ('2027-04-01') TO ('2027-05-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_05 PARTITION OF audit.logs FOR VALUES FROM ('2027-05-01') TO ('2027-06-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_06 PARTITION OF audit.logs FOR VALUES FROM ('2027-06-01') TO ('2027-07-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_07 PARTITION OF audit.logs FOR VALUES FROM ('2027-07-01') TO ('2027-08-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_08 PARTITION OF audit.logs FOR VALUES FROM ('2027-08-01') TO ('2027-09-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_09 PARTITION OF audit.logs FOR VALUES FROM ('2027-09-01') TO ('2027-10-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_10 PARTITION OF audit.logs FOR VALUES FROM ('2027-10-01') TO ('2027-11-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_11 PARTITION OF audit.logs FOR VALUES FROM ('2027-11-01') TO ('2027-12-01');
CREATE TABLE IF NOT EXISTS audit.logs_2027_12 PARTITION OF audit.logs FOR VALUES FROM ('2027-12-01') TO ('2028-01-01');

ALTER TABLE audit.logs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Authenticated users can view audit logs" ON audit.logs;
CREATE POLICY "Authenticated users can view audit logs" ON audit.logs
  FOR SELECT TO authenticated USING (true); -- F-14
DROP POLICY IF EXISTS "Authorized roles read audit logs" ON audit.logs;
CREATE POLICY "Authorized roles read audit logs" ON audit.logs
  FOR SELECT TO authenticated
  USING (public.get_auth_role() IN ('thc_admin','administrator','dinas_kesehatan','kemenkes'));

-- Remote shape: USAGE granted; no table grants.
GRANT USAGE ON SCHEMA audit TO anon, authenticated, service_role;
REVOKE ALL ON audit.logs FROM anon, authenticated, service_role;

-- F-07: set_audit_context definer, mutable search_path.
CREATE OR REPLACE FUNCTION public.set_audit_context(p_client_ip text, p_user_agent text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  IF p_client_ip IS NOT NULL THEN
    PERFORM set_config('app.client_ip', p_client_ip, true);
  END IF;
  IF p_user_agent IS NOT NULL THEN
    PERFORM set_config('app.user_agent', p_user_agent, true);
  END IF;
END;
$$;
GRANT EXECUTE ON FUNCTION public.set_audit_context(text,text) TO anon, authenticated, service_role;

-- F-08: mutable search_path definer helper.
CREATE OR REPLACE FUNCTION public.get_auth_facility_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$ SELECT '00000000-0000-0000-0000-000000000000'::uuid $$;
GRANT EXECUTE ON FUNCTION public.get_auth_facility_id() TO anon, authenticated;

-- Audit capture trigger (definer) writes to audit.logs.
CREATE OR REPLACE FUNCTION audit.capture_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_ip inet;
BEGIN
  BEGIN v_ip := NULLIF(current_setting('app.client_ip', true), '')::inet; EXCEPTION WHEN others THEN v_ip := NULL; END;
  INSERT INTO audit.logs(actor_id, action, target_table, target_id, transaction_id, pre_state, post_state, client_ip, user_agent, created_at)
  VALUES (auth.uid(), TG_OP, TG_TABLE_NAME, NULL, txid_current(), to_jsonb(OLD), to_jsonb(NEW), v_ip, NULLIF(current_setting('app.user_agent', true), ''), now());
  RETURN COALESCE(NEW, OLD);
END;
$$;
REVOKE ALL ON FUNCTION audit.capture_change() FROM PUBLIC, anon, authenticated;

-- Sensitive table with trigger (simulates remote captured table).
CREATE TABLE IF NOT EXISTS public.distribution_logs (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  note text
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.distribution_logs TO authenticated;
GRANT INSERT ON public.distribution_logs TO service_role;
ALTER TABLE public.distribution_logs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS distribution_logs_all ON public.distribution_logs;
CREATE POLICY distribution_logs_all ON public.distribution_logs FOR ALL TO authenticated USING (true) WITH CHECK (true);
DROP TRIGGER IF EXISTS audit_capture ON public.distribution_logs;
CREATE TRIGGER audit_capture AFTER INSERT OR DELETE OR UPDATE ON public.distribution_logs
FOR EACH ROW EXECUTE FUNCTION audit.capture_change();

-- public.handle_audit_log() shape (F-07 trigger function with execute exposed in remote)
CREATE OR REPLACE FUNCTION public.handle_audit_log()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  INSERT INTO public.audit_logs(actor_id, action, table_name, record_id, old_data, new_data)
  VALUES (auth.uid(), TG_OP, TG_TABLE_NAME, NULL, to_jsonb(OLD), to_jsonb(NEW));
  RETURN COALESCE(NEW, OLD);
END;
$$;
GRANT EXECUTE ON FUNCTION public.handle_audit_log() TO anon, authenticated;

-- Attach the second historical trigger family to the same mutation target.
DROP TRIGGER IF EXISTS public_audit_capture ON public.distribution_logs;
CREATE TRIGGER public_audit_capture AFTER INSERT OR DELETE OR UPDATE ON public.distribution_logs
FOR EACH ROW EXECUTE FUNCTION public.handle_audit_log();


-- Seed identities
INSERT INTO public.users (id, role) VALUES
  ('90000000-0000-0000-0000-000000000001', 'thc_admin'),
  ('90000000-0000-0000-0000-000000000002', 'vendor')
ON CONFLICT (id) DO UPDATE SET role = EXCLUDED.role;
