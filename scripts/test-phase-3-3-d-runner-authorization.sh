#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNNER="$ROOT/scripts/run-phase-3-3-b-clone-verification.sh"
INTERNAL="$ROOT/scripts/run-phase-3-3-b-clone-verification-internal.sh"
TMP="$(mktemp -d)"
LOG="$TMP/psql.log"
mkdir -p "$TMP/bin"
trap 'rm -rf "$TMP"' EXIT
cat >"$TMP/bin/psql" <<'SH'
#!/usr/bin/env bash
echo called >>"${PSQL_CALL_LOG:?}"
exit 99
SH
chmod +x "$TMP/bin/psql"
REF=abc123def456ghi789jk
HOST="db.$REF.supabase.co"
printf ca >"$TMP/ca"
printf '{"x":1}\n' >"$TMP/a.json"
printf '{"x":1}\n' >"$TMP/sig.json"
:>"$TMP/pass"
chmod 600 "$TMP/pass"
grep -q 'SCOPE=clone:read-only-verify' "$INTERNAL" || { echo 'FAIL: signed runner does not pin the read-only scope' >&2; exit 1; }
grep -q 'IHSS_CLONE_APPROVAL_SCOPE' "$INTERNAL" && { echo 'FAIL: scope override exists' >&2; exit 1; }
run_without_owner_key() {
  local entry="$1"
  if env -u DATABASE_URL -u SUPABASE_DB_URL -u POSTGRES_URL -u PGHOST -u PGHOSTADDR -u PGPORT -u PGUSER -u PGDATABASE -u PGSERVICE -u PGSERVICEFILE -u PGPASSWORD -u PGOPTIONS -u PGSSLMODE -u PGSSLROOTCERT -u PGSSLCERT -u PGSSLKEY -u DOCKER_HOST -u DOCKER_CONTEXT \
    PSQL_CALL_LOG="$LOG" PATH="$TMP/bin:$PATH" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" \
    IHSS_CLONE_DATABASE_URL="postgresql://postgres@$HOST:5432/postgres?sslmode=verify-full&sslrootcert=$TMP/ca" \
    IHSS_CLONE_SSLROOTCERT="$TMP/ca" IHSS_CLONE_PROVENANCE_FILE="$TMP/a.json" \
    IHSS_CLONE_PROVENANCE_SIGNATURE_FILE="$TMP/sig.json" IHSS_CLONE_APPROVAL_MANIFEST_FILE="$TMP/a.json" \
    IHSS_CLONE_APPROVAL_SIGNATURE_FILE="$TMP/sig.json" IHSS_CLONE_TRUSTED_KEY_FINGERPRINT="$(printf 'a%.0s' {1..64})" \
    IHSS_CLONE_EXPECTED_REGION=ap-northeast-1 IHSS_CLONE_DB_PASSWORD_FILE="$TMP/pass" \
    IHSS_CLONE_APPROVAL_SCOPE=restore:execute bash "$entry" >"$TMP/out" 2>"$TMP/err"; then
    echo "FAIL: $entry accepted invocation without a trusted owner public key" >&2
    exit 1
  fi
  grep -q 'Trusted owner public key is required' "$TMP/err" || { cat "$TMP/err" >&2; exit 1; }
  [[ ! -s "$LOG" ]] || { echo "FAIL: $entry invoked psql before authorization" >&2; exit 1; }
}
run_without_owner_key "$INTERNAL"
run_without_owner_key "$RUNNER"
echo 'PASS: public and internal entry points both require signed authorization and stop before psql without the owner trust anchor.'
