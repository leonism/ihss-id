#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNNER="$ROOT/scripts/run-phase-3-3-b-clone-verification.sh"
source "$ROOT/scripts/lib/clone-verification-guards.sh"

pass() { printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
assert_ok() { local label="$1"; shift; if "$@"; then pass "$label"; else fail "$label"; fi; }
assert_no() { local label="$1"; shift; if "$@"; then fail "$label"; else pass "$label"; fi; }

REF="abc123def456ghi789jk" # 20 lowercase alnum
HOST="db.${REF}.supabase.co"
GOOD_URL="postgresql://postgres@${HOST}:5432/postgres?sslmode=verify-full&sslrootcert=/tmp/fake-ca.crt"

assert_ok "opt-in 1 accepted" clone_verification_opt_in_is_valid "1"
assert_no "missing opt-in rejected" clone_verification_opt_in_is_valid ""
assert_ok "valid alnum ref accepted" clone_verification_expected_ref_is_valid "$REF"
assert_no "invalid ref rejected" clone_verification_expected_ref_is_valid "ABC"
assert_no "production ref rejected" clone_verification_ref_is_not_production "uitozuuuvypkqdnslsij"
assert_ok "non-production ref ok" clone_verification_ref_is_not_production "$REF"
assert_ok "host matches ref" clone_verification_host_matches_ref "$HOST" "$REF"
assert_no "host mismatch rejected" clone_verification_host_matches_ref "db.other.supabase.co" "$REF"
assert_ok "direct host supported" clone_verification_host_is_supported_direct "$HOST"
assert_no "pooler host rejected" clone_verification_host_is_supported_direct "aws-0-ap-northeast-1.pooler.supabase.com"
assert_ok "port 5432 ok" clone_verification_port_is_supported 5432
assert_no "port 6543 rejected" clone_verification_port_is_supported 6543
assert_no "bad port rejected" clone_verification_port_is_supported 99999
assert_ok "dbname postgres ok" clone_verification_dbname_is_supported postgres
assert_no "dbname other rejected" clone_verification_dbname_is_supported mydb
assert_ok "mode baseline ok" clone_verification_mode_is_valid "baseline"
assert_ok "mode remediated ok" clone_verification_mode_is_valid "remediated"
assert_no "mode bad rejected" clone_verification_mode_is_valid "prod"
assert_ok "safe url accepted" clone_verification_url_is_safe "$GOOD_URL" "$REF"
assert_no "mismatched url host rejected" clone_verification_url_is_safe "postgresql://postgres@db.otherprojectrefabcd.supabase.co/postgres?sslmode=verify-full&sslrootcert=/tmp/fake-ca.crt" "$REF"
assert_no "missing sslmode rejected" clone_verification_url_is_safe "postgresql://postgres@${HOST}/postgres?sslrootcert=/tmp/fake-ca.crt" "$REF"
assert_no "verify-ca rejected" clone_verification_url_is_safe "postgresql://postgres@${HOST}/postgres?sslmode=verify-ca&sslrootcert=/tmp/fake-ca.crt" "$REF"
assert_no "require rejected" clone_verification_url_is_safe "postgresql://postgres@${HOST}/postgres?sslmode=require&sslrootcert=/tmp/fake-ca.crt" "$REF"
assert_no "disable rejected" clone_verification_url_is_safe "postgresql://postgres@${HOST}/postgres?sslmode=disable&sslrootcert=/tmp/fake-ca.crt" "$REF"
assert_no "password in URL rejected" clone_verification_url_is_safe "postgresql://postgres:secret@${HOST}/postgres?sslmode=verify-full&sslrootcert=/tmp/fake-ca.crt" "$REF"
assert_no "URL user delimiter rejected" clone_verification_url_is_safe "postgresql://bad%7Cuser@${HOST}/postgres?sslmode=verify-full&sslrootcert=/tmp/fake-ca.crt" "$REF"
assert_no "URL port override rejected" clone_verification_url_is_safe "postgresql://postgres@${HOST}:6543/postgres?sslmode=verify-full&sslrootcert=/tmp/fake-ca.crt" "$REF"
assert_no "unsupported URL parameter rejected" clone_verification_url_is_safe "postgresql://postgres@${HOST}/postgres?sslmode=verify-full&sslrootcert=/tmp/fake-ca.crt&target_session_attrs=read-write" "$REF"
assert_no "pooler rejected" clone_verification_url_is_safe "postgresql://postgres@aws-0-ap-northeast-1.pooler.supabase.com/postgres?sslmode=verify-full&sslrootcert=/tmp/fake-ca.crt" "$REF"
assert_no "missing sslrootcert rejected" clone_verification_url_is_safe "postgresql://postgres@${HOST}/postgres?sslmode=verify-full" "$REF"
assert_no "generic env vars present rejected" env DATABASE_URL=x bash --noprofile --norc -c 'source scripts/lib/clone-verification-guards.sh; clone_verification_no_generic_db_env'
assert_ok "generic env vars absent ok" env -u DATABASE_URL -u SUPABASE_DB_URL -u POSTGRES_URL -u PGHOST -u PGHOSTADDR -u PGPORT -u PGUSER -u PGDATABASE -u PGSERVICE -u PGSERVICEFILE -u PGPASSWORD -u PGOPTIONS -u PGSSLMODE -u PGSSLROOTCERT -u PGSSLCERT -u PGSSLKEY bash --noprofile --norc -c 'source scripts/lib/clone-verification-guards.sh; clone_verification_no_generic_db_env'

assert_rejected() {
  local label="$1"; shift
  if "$@" >/tmp/clone-runner-test.out 2>&1; then
    printf 'FAIL: %s unexpectedly succeeded\n' "$label" >&2
    cat /tmp/clone-runner-test.out >&2
    exit 1
  fi
  pass "$label"
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
CA="$TMP/ca.crt"; echo "fake" > "$CA"
PROV="$TMP/prov.json"; echo '{"ok":true}' > "$PROV"
PASS="$TMP/pass"; printf 'secretpw' > "$PASS"; chmod 600 "$PASS"

CLEAN_ENV=(env -u IHSS_RUN_CLONE_VERIFICATION -u IHSS_EXPECTED_CLONE_PROJECT_REF -u IHSS_CLONE_DATABASE_URL -u IHSS_CLONE_VERIFICATION_MODE -u IHSS_CLONE_SSLROOTCERT -u IHSS_CLONE_DB_PASSWORD_FILE -u IHSS_CLONE_PROVENANCE_FILE -u IHSS_CLONE_REPORT_DIR -u DATABASE_URL -u SUPABASE_DB_URL -u POSTGRES_URL -u PGHOST -u PGHOSTADDR -u PGPORT -u PGUSER -u PGDATABASE -u PGSERVICE -u PGSERVICEFILE -u PGPASSWORD -u PGOPTIONS -u PGSSLMODE -u PGSSLROOTCERT -u PGSSLCERT -u PGSSLKEY)

assert_rejected "missing opt-in" "${CLEAN_ENV[@]}" "$RUNNER"
assert_rejected "missing expected ref" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_CLONE_DATABASE_URL="$GOOD_URL" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER"
assert_rejected "production ref rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF=uitozuuuvypkqdnslsij IHSS_CLONE_DATABASE_URL="postgresql://postgres@db.uitozuuuvypkqdnslsij.supabase.co/postgres?sslmode=verify-full&sslrootcert=$CA" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER"
assert_rejected "host/ref mismatch rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="postgresql://postgres@db.otherprojectrefabcd.supabase.co/postgres?sslmode=verify-full&sslrootcert=$CA" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER"
assert_rejected "missing db url rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER"
assert_rejected "bad mode rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_CLONE_VERIFICATION_MODE=prod IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="$GOOD_URL" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER"
assert_rejected "positional arg rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="$GOOD_URL" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER" foo
assert_rejected "generic DATABASE_URL rejected" "${CLEAN_ENV[@]}" DATABASE_URL=postgres://x IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="$GOOD_URL" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER"
assert_rejected "pooler/ambiguous host rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="postgresql://postgres@aws-0-ap-northeast-1.pooler.supabase.com/postgres?sslmode=verify-full&sslrootcert=$CA" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER"
assert_rejected "password in URL rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="postgresql://postgres:secret@${HOST}/postgres?sslmode=verify-full&sslrootcert=$CA" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER"
assert_rejected "missing sslrootcert rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="$GOOD_URL" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER"
assert_rejected "missing provenance rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="$GOOD_URL" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_DB_PASSWORD_FILE="$PASS" "$RUNNER"
assert_rejected "bad pass file perms rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="$GOOD_URL" IHSS_CLONE_SSLROOTCERT="$CA" IHSS_CLONE_PROVENANCE_FILE="$PROV" IHSS_CLONE_DB_PASSWORD_FILE="$CA" "$RUNNER"

# Validate the synthetic owner-attested manifest. This manifest is test data, not approval.
cat >"$TMP/provenance-valid.json" <<EOF
{
  "approved_clone_project_ref":"$REF",
  "source_project_ref":"uitozuuuvypkqdnslsij",
  "owner_approval_reference":"synthetic-test-only",
  "clone_created_at":"2026-12-09T00:00:00Z",
  "region":"synthetic-local",
  "backup_provenance_reference":"synthetic-backup-only",
  "restore_rehearsal_reference":"synthetic-restore-only",
  "responsible_operator":"synthetic-ci"
}
EOF
python3 "$ROOT/scripts/validate-clone-provenance.py" --manifest "$TMP/provenance-valid.json" --expected-clone-ref "$REF" --source-project-ref "uitozuuuvypkqdnslsij" >/dev/null || fail "valid synthetic provenance rejected"
if python3 "$ROOT/scripts/validate-clone-provenance.py" --manifest "$TMP/provenance-valid.json" --expected-clone-ref "$REF" --source-project-ref "aaaaaaaaaaaaaaaaaaaa" >/dev/null 2>&1; then fail "mismatched source ref accepted"; fi
python3 - <<'PY' "$TMP/provenance-valid.json" "$TMP/provenance-secret.json"
import json,sys
doc=json.load(open(sys.argv[1]))
doc['metadata']={'api_token':'DO_NOT_LOG_THIS_TOKEN'}
json.dump(doc,open(sys.argv[2],'w'))
PY
if python3 "$ROOT/scripts/validate-clone-provenance.py" --manifest "$TMP/provenance-secret.json" --expected-clone-ref "$REF" --source-project-ref "uitozuuuvypkqdnslsij" >/dev/null 2>&1; then fail "secret-like nested manifest key accepted"; fi

# Password sentinel is read by helper from a 0600 file, never passed as argv.
printf '%s' 'IHSS_SYNTHETIC_PASSWORD_SENTINEL_7f1c8e' >"$TMP/password-source"
chmod 600 "$TMP/password-source"
python3 - <<'PY' "$ROOT/scripts/write-clone-pgpass.py" "$TMP/password-source" "$TMP/pgpass-generated" "$HOST"
import os,subprocess,sys
script,source,destination,host=sys.argv[1:]
sentinel='IHSS_SYNTHETIC_PASSWORD_SENTINEL_7f1c8e'
command=['python3',script,'--password-file',source,'--output',destination,'--host',host,'--port','5432','--database','postgres','--username','postgres']
assert sentinel not in ' '.join(command)
result=subprocess.run(command,capture_output=True,text=True,check=True)
assert sentinel not in result.stdout and sentinel not in result.stderr
assert os.stat(destination).st_mode & 0o777 == 0o600
record=open(destination,encoding='utf-8').read()
assert sentinel in record
PY

printf 'All clone-verification runner guard tests passed.\n'
