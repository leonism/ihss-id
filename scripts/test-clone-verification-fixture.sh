#!/usr/bin/env bash
set -Eeuo pipefail

# Synthetic clone-verification fixture. Local disposable PG17 only. No hosted targets.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DB_NAME="ihss_clone_verify_test"
IMAGE="postgres:17.11-bookworm"
CONTAINER="ihss-clone-verify-$(date +%s)-$RANDOM"
TLS_REF="abc123def456ghi789jk"
TLS_HOST="db.$TLS_REF.supabase.co"
WRONG_TLS_HOST="wrong.$TLS_REF.supabase.co"
TLS_DIR="$(mktemp -d)"
TLS_CA="$TLS_DIR/ca.crt"
TLS_UNTRUSTED_CA="$TLS_DIR/untrusted-ca.crt"

fail() { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
[[ "${IHSS_RUN_CLONE_VERIFICATION_FIXTURE:-}" == "1" ]] || fail "Set IHSS_RUN_CLONE_VERIFICATION_FIXTURE=1 to opt in." 2
[[ $# -eq 0 ]] || fail "No positional args." 2
command -v docker >/dev/null 2>&1 || fail "Docker required."
command -v openssl >/dev/null 2>&1 || fail "OpenSSL required for local TLS integration."
docker info >/dev/null 2>&1 || fail "Docker unavailable."

cleanup() {
  local status=$?
  trap - EXIT
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
  rm -rf "$TLS_DIR"
  exit "$status"
}
trap cleanup EXIT INT TERM

# Create a disposable CA and a TLS server certificate with the synthetic
# direct-host SAN. No real Supabase hostname or certificate is used.
chmod 755 "$TLS_DIR"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign" \
  -subj "/CN=IHSS Synthetic Test CA" \
  -keyout "$TLS_DIR/ca.key" -out "$TLS_CA" >/dev/null 2>&1
openssl req -newkey rsa:2048 -nodes \
  -subj "/CN=$TLS_HOST" \
  -keyout "$TLS_DIR/server.key" -out "$TLS_DIR/server.csr" >/dev/null 2>&1
cat >"$TLS_DIR/server.ext" <<EOF
subjectAltName=DNS:$TLS_HOST
extendedKeyUsage=serverAuth
keyUsage=digitalSignature,keyEncipherment
EOF
openssl x509 -req -in "$TLS_DIR/server.csr" \
  -CA "$TLS_CA" -CAkey "$TLS_DIR/ca.key" -CAcreateserial -days 1 \
  -extfile "$TLS_DIR/server.ext" -out "$TLS_DIR/server.crt" >/dev/null 2>&1
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign" \
  -subj "/CN=IHSS Untrusted Synthetic CA" \
  -keyout "$TLS_DIR/untrusted-ca.key" -out "$TLS_UNTRUSTED_CA" >/dev/null 2>&1
rm -f "$TLS_DIR/ca.key" "$TLS_DIR/untrusted-ca.key" "$TLS_DIR/server.csr" "$TLS_DIR/server.ext"
chmod 644 "$TLS_CA" "$TLS_UNTRUSTED_CA" "$TLS_DIR/server.crt"
chmod 600 "$TLS_DIR/server.key"
# Official postgres:17 images run the server as UID 999.
sudo chown 999:999 "$TLS_DIR/server.key"
printf '%s\n%s\n' \
  "$TLS_HOST:5432:$DB_NAME:postgres:postgres" \
  "$WRONG_TLS_HOST:5432:$DB_NAME:postgres:postgres" >"$TLS_DIR/pgpass"
chmod 600 "$TLS_DIR/pgpass"

docker run --detach --name "$CONTAINER" \
  --label com.ihss.purpose=clone-verification-fixture \
  --add-host "$TLS_HOST:127.0.0.1" \
  --add-host "$WRONG_TLS_HOST:127.0.0.1" \
  -e POSTGRES_DB="$DB_NAME" -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=postgres \
  -v "$ROOT:/workspace:ro" -v "$TLS_DIR:/tls:ro" \
  "$IMAGE" postgres -c ssl=on -c ssl_cert_file=/tls/server.crt \
  -c ssl_key_file=/tls/server.key -c listen_addresses='*' >/dev/null

# pg_isready alone can report success against the temporary PostgreSQL
# server used by the official image entrypoint while it initializes the
# database. Wait for the final TLS-enabled server configuration instead.
EXPECTED_READY="$DB_NAME|*|on"
READY=""
for _ in $(seq 1 60); do
  READY="$(docker exec "$CONTAINER" psql -X -w -U postgres -d "$DB_NAME" -Atqc \
    "select current_database() || '|' || current_setting('listen_addresses') || '|' || current_setting('ssl')" 2>/dev/null || true)"
  [[ "$READY" == "$EXPECTED_READY" ]] && break
  sleep 1
done
[[ "$READY" == "$EXPECTED_READY" ]] || fail "Final PostgreSQL TLS server did not become ready."

ver="$(docker exec "$CONTAINER" psql -X -w -U postgres -d "$DB_NAME" -Atqc 'show server_version_num')"
[[ "${ver:0:2}" == "17" ]] || fail "PG17 required."

# Exercise actual libpq TLS verification inside the isolated container.
# No port is published. The synthetic FQDN resolves only inside this container.
tls_connect() {
  local host="$1" rootcert="$2"
  docker exec -e PGPASSFILE=/tls/pgpass "$CONTAINER" psql -X --no-password \
    -v ON_ERROR_STOP=1 -Atq \
    "host=$host port=5432 dbname=$DB_NAME user=postgres sslmode=verify-full sslrootcert=$rootcert" \
    -c "select 1"
}
tls_connect "$TLS_HOST" /tls/ca.crt | grep -qx '1' || fail "trusted CA + matching hostname TLS connection failed"
if tls_connect "$TLS_HOST" /tls/untrusted-ca.crt >/tmp/ihss-tls-untrusted.log 2>&1; then
  fail "libpq unexpectedly trusted an untrusted CA"
fi
if tls_connect "$WRONG_TLS_HOST" /tls/ca.crt >/tmp/ihss-tls-hostname.log 2>&1; then
  fail "libpq unexpectedly accepted a mismatched certificate hostname"
fi

run_psql() {
  # -i is required: the baseline and remediation overlays are supplied via
  # heredoc stdin. Without it, docker exec closes stdin and silently skips
  # the fixture SQL, producing misleading NOT_VERIFIED results.
  docker exec -i "$CONTAINER" psql -X -U postgres -d "$DB_NAME" -v ON_ERROR_STOP=1 "$@"
}

# Minimal supabase_migrations schema expected by probe SQL.
run_psql -q -c "create schema if not exists supabase_migrations; create table if not exists supabase_migrations.schema_migrations(version text primary key); insert into supabase_migrations.schema_migrations(version) values ('20260101000000') on conflict do nothing;"

# BASELINE: load legacy synthetic fixture.
run_psql -q -f /workspace/supabase/tests_legacy/legacy_remote_security_fixture.sql >/dev/null

# Synthetic overlay for F-08/F-09/F-11 evidence completeness (no production data).
run_psql -q <<'SQL'
CREATE OR REPLACE FUNCTION public.get_auth_role() RETURNS text LANGUAGE sql STABLE AS $$ SELECT 'vendor'::text $$;
CREATE OR REPLACE FUNCTION public.get_auth_vendor_id() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT NULL::uuid $$;
CREATE OR REPLACE FUNCTION public.get_user_facility_id() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT NULL::uuid $$;
CREATE OR REPLACE FUNCTION public.generate_facility_code() RETURNS text LANGUAGE sql AS $$ SELECT 'FAC-001' $$;
CREATE OR REPLACE FUNCTION public.set_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NEW; END; $$;
CREATE OR REPLACE FUNCTION public.update_products_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NEW; END; $$;
CREATE OR REPLACE FUNCTION public.update_updated_at_column() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NEW; END; $$;
CREATE OR REPLACE FUNCTION audit.create_monthly_partition(target_month date) RETURNS void LANGUAGE plpgsql AS $$
DECLARE part_name text := format('logs_%s', to_char(target_month,'YYYY_MM'));
BEGIN
  EXECUTE format('CREATE TABLE IF NOT EXISTS audit.%I PARTITION OF audit.logs FOR VALUES FROM (%L) TO (%L)',
    part_name, date_trunc('month', target_month)::date, (date_trunc('month', target_month)+interval '1 month')::date);
END; $$;
-- baseline exposure shape
GRANT EXECUTE ON FUNCTION public.get_auth_role() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_auth_vendor_id() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_user_facility_id() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.generate_facility_code() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_updated_at() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_products_updated_at() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION audit.create_monthly_partition(date) TO anon, authenticated, service_role;
GRANT USAGE ON SCHEMA audit TO anon, authenticated;
GRANT SELECT ON public.system_settings TO anon;
GRANT SELECT ON public.products TO anon;
GRANT INSERT, UPDATE, DELETE ON public.products TO authenticated;
DROP POLICY IF EXISTS system_settings_public_read ON public.system_settings;
CREATE POLICY system_settings_public_read ON public.system_settings FOR SELECT TO PUBLIC USING (true);
DROP POLICY IF EXISTS products_public_read ON public.products;
CREATE POLICY products_public_read ON public.products FOR SELECT TO PUBLIC USING (true);
DROP POLICY IF EXISTS "Authenticated users can view audit logs" ON audit.logs;
CREATE POLICY "Authenticated users can view audit logs" ON audit.logs FOR SELECT TO authenticated USING (true);
-- ensure audit_logs broad read baseline
GRANT SELECT ON public.audit_logs TO authenticated;
DROP POLICY IF EXISTS audit_logs_read_all ON public.audit_logs;
CREATE POLICY audit_logs_read_all ON public.audit_logs FOR SELECT TO authenticated USING (true);
-- ensure set_audit_context exposed baseline
GRANT EXECUTE ON FUNCTION public.set_audit_context(text,text) TO anon, authenticated, service_role;
-- F-13 baseline views (no security_invoker)
CREATE OR REPLACE VIEW public.v_audit_logs AS SELECT * FROM public.audit_logs;
CREATE OR REPLACE VIEW public.v_dashboard_stats AS SELECT 1::int AS ok;
SQL


# Run baseline verification (same SQL + renderer as harness).
run_psql -qAtX \
  -v mode='baseline' \
  -v expected_ref='abc123def456ghi789jk' \
  -v provenance_sha256='synthetic' \
  -v verified_host='db.abc123def456ghi789jk.supabase.co' \
  -v verified_db="$DB_NAME" \
  -v verified_port='5432' \
  -v verified_user='postgres' \
  -f /workspace/supabase/scripts/verify_phase_3_3_b_clone.sql > /tmp/clone-baseline.json

python3 "$ROOT/scripts/render-clone-verification-report.py" \
  --json-in /tmp/clone-baseline.json \
  --json-out /tmp/clone-baseline-report.json \
  --md-out /tmp/clone-baseline-report.md \
  --mode baseline \
  --project-ref abc123def456ghi789jk \
  --host db.abc123def456ghi789jk.supabase.co \
  --dbname "$DB_NAME" \
  --pg-version-num "$ver" \
  --provenance-sha256 synthetic \
  --commit local-synthetic

python3 - <<'PY'
import json
r=json.load(open('/tmp/clone-baseline-report.json'))
ids={f['id']:f['status'] for f in r['findings']}
# baseline should show exposures for the known bad states
expect={
 'F-01':'BASELINE_EXPOSURE','F-02':'BASELINE_EXPOSURE','F-03':'BASELINE_EXPOSURE',
 'F-04':'BASELINE_EXPOSURE','F-05':'BASELINE_EXPOSURE','F-06':'BASELINE_EXPOSURE',
 'F-07':'BASELINE_EXPOSURE','F-08':'BASELINE_EXPOSURE','F-09':'BASELINE_EXPOSURE',
 'F-10':'MANUAL_REQUIRED','F-11':'NOT_VERIFIED','F-12':'NOT_VERIFIED',
 'F-13':'BASELINE_EXPOSURE','F-14':'BASELINE_EXPOSURE'
}
for k,v in expect.items():
    actual=next((item for item in r['findings'] if item['id']==k), None)
    assert ids.get(k)==v, (k, ids.get(k), v, actual)
assert len(r['findings'])==14
assert r['summary']['overall'] in ('NOT_SECURE_OR_INCOMPLETE','BASELINE_CAPTURED')
# Exact sentinel must be absent from both machine and human reports.
sentinel='IHSS_SYNTHETIC_PASSWORD_SENTINEL_7f1c8e'
for path in ('/tmp/clone-baseline-report.json','/tmp/clone-baseline-report.md'):
    assert sentinel not in open(path,encoding='utf-8').read(), path
print('baseline-ok', r['summary']['counts'])
PY

# REMEDIATED: apply minimal remediation on same disposable DB.
run_psql -q <<'SQL'
-- F-01
REVOKE ALL ON public.system_settings FROM anon;
DROP POLICY IF EXISTS system_settings_public_read ON public.system_settings;
-- F-02
REVOKE ALL ON public.products FROM anon;
DROP POLICY IF EXISTS products_public_read ON public.products;
-- F-03
REVOKE INSERT, UPDATE, DELETE ON public.products FROM authenticated;
-- F-04: remove anonymous/broad reads, preserve scoped authenticated admin read.
REVOKE ALL ON public.audit_logs FROM anon;
REVOKE INSERT, UPDATE, DELETE ON public.audit_logs FROM authenticated;
DROP POLICY IF EXISTS audit_logs_read_all ON public.audit_logs;
-- F-05 synthetic least-privilege cleanup for untrusted and PUBLIC roles.
DO $$ DECLARE r record; BEGIN
  FOR r IN SELECT table_schema, table_name FROM information_schema.tables WHERE table_schema IN ('public','audit') AND table_type='BASE TABLE'
  LOOP
    EXECUTE format('REVOKE INSERT, UPDATE, DELETE, TRUNCATE, TRIGGER, REFERENCES ON %I.%I FROM PUBLIC, anon, authenticated', r.table_schema, r.table_name);
  END LOOP;
END $$;
REVOKE CREATE ON SCHEMA public FROM PUBLIC, anon, authenticated;
REVOKE CREATE ON SCHEMA audit FROM PUBLIC, anon, authenticated;
-- F-06 partition hardening
DO $$ DECLARE r record; BEGIN
  FOR r IN SELECT c.relname child FROM pg_inherits i JOIN pg_class p ON p.oid=i.inhparent JOIN pg_class c ON c.oid=i.inhrelid JOIN pg_namespace n ON n.oid=p.relnamespace WHERE n.nspname='audit' AND p.relname='logs'
  LOOP
    EXECUTE format('ALTER TABLE audit.%I ENABLE ROW LEVEL SECURITY', r.child);
    EXECUTE format('REVOKE ALL ON audit.%I FROM anon, authenticated', r.child);
  END LOOP;
END $$;
REVOKE ALL ON audit.logs FROM anon, authenticated;
REVOKE USAGE ON SCHEMA audit FROM anon, authenticated;
-- F-07
REVOKE ALL ON FUNCTION public.set_audit_context(text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_audit_context(text,text) TO service_role;
REVOKE ALL ON FUNCTION public.get_auth_facility_id() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.handle_audit_log() FROM PUBLIC, anon, authenticated;
-- F-08
ALTER FUNCTION public.get_auth_role() SET search_path = pg_catalog;
ALTER FUNCTION public.get_auth_vendor_id() SET search_path = pg_catalog;
ALTER FUNCTION public.get_user_facility_id() SET search_path = pg_catalog;
ALTER FUNCTION public.set_audit_context(text,text) SET search_path = pg_catalog;
ALTER FUNCTION public.generate_facility_code() SET search_path = pg_catalog;
ALTER FUNCTION public.set_updated_at() SET search_path = pg_catalog;
ALTER FUNCTION public.update_products_updated_at() SET search_path = pg_catalog;
ALTER FUNCTION public.update_updated_at_column() SET search_path = pg_catalog;
ALTER FUNCTION audit.create_monthly_partition(date) SET search_path = pg_catalog;
-- F-09 done by schema revoke above
-- F-13
CREATE OR REPLACE VIEW public.v_audit_logs WITH (security_invoker = true) AS SELECT * FROM public.audit_logs;
CREATE OR REPLACE VIEW public.v_dashboard_stats WITH (security_invoker = true) AS SELECT 1::int AS ok;

-- F-14
DROP POLICY IF EXISTS "Authenticated users can view audit logs" ON audit.logs;
SQL

run_psql -qAtX \
  -v mode='remediated' \
  -v expected_ref='abc123def456ghi789jk' \
  -v provenance_sha256='synthetic' \
  -v verified_host='db.abc123def456ghi789jk.supabase.co' \
  -v verified_db="$DB_NAME" \
  -v verified_port='5432' \
  -v verified_user='postgres' \
  -f /workspace/supabase/scripts/verify_phase_3_3_b_clone.sql > /tmp/clone-remediated.json

python3 "$ROOT/scripts/render-clone-verification-report.py" \
  --json-in /tmp/clone-remediated.json \
  --json-out /tmp/clone-remediated-report.json \
  --md-out /tmp/clone-remediated-report.md \
  --mode remediated \
  --project-ref abc123def456ghi789jk \
  --host db.abc123def456ghi789jk.supabase.co \
  --dbname "$DB_NAME" \
  --pg-version-num "$ver" \
  --provenance-sha256 synthetic \
  --commit local-synthetic

python3 - <<'PY'
import json
r=json.load(open('/tmp/clone-remediated-report.json'))
ids={f['id']:f['status'] for f in r['findings']}
expect_pass=['F-01','F-02','F-06','F-09','F-14']
for k in expect_pass:
    assert ids.get(k)=='PASS', (k, ids.get(k))
for unresolved_id in ('F-03','F-04','F-05','F-07','F-08','F-10','F-11','F-12','F-13'):
    assert ids[unresolved_id] in ('NOT_VERIFIED','MANUAL_REQUIRED'), (unresolved_id, ids[unresolved_id])
# F-12 remains unresolved pending real event-level correlation.
assert ids['F-12']=='NOT_VERIFIED'
assert len(r['findings'])==14
# overall still not secure because manual/unverified remain
assert r['summary']['overall']=='NOT_SECURE_OR_INCOMPLETE'
sentinel='IHSS_SYNTHETIC_PASSWORD_SENTINEL_7f1c8e'
for path in ('/tmp/clone-remediated-report.json','/tmp/clone-remediated-report.md'):
    assert sentinel not in open(path,encoding='utf-8').read(), path
print('remediated-ok', r['summary']['counts'])
PY

# Read-only enforcement test: verification SQL must not create persistent objects.
run_psql -Atq -v mode='baseline' -v expected_ref='abc123def456ghi789jk' -v provenance_sha256='synthetic' -v verified_host='db.abc123def456ghi789jk.supabase.co' -v verified_db="$DB_NAME" -v verified_port='5432' -v verified_user='postgres' -f /workspace/supabase/scripts/verify_phase_3_3_b_clone.sql >/tmp/clone-ro.json
# Prove PostgreSQL rejects DDL inside a READ ONLY transaction.
if run_psql -q -c "BEGIN READ ONLY; CREATE TABLE public.__ro_probe__(id int);" >/tmp/clone-read-only.out 2>&1; then
  fail "PostgreSQL unexpectedly allowed DDL in a READ ONLY transaction"
fi
run_psql -qAtX -c "select count(*) from information_schema.tables where table_schema='public' and table_name='__ro_probe__'" | grep -qx '0' || fail "read-only DDL probe left a persistent table"
# ensure the verifier itself creates no persistent artefact tables.
run_psql -qAtX -c "select count(*) from information_schema.tables where table_schema='public' and table_name like 'phase_3_3_c_%'" | grep -qx '0' || fail "verification SQL created persistent artifacts"

echo "Synthetic clone-verification fixture passed (baseline+remediated+read-only)."
