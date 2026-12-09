#!/usr/bin/env bash
set -Eeuo pipefail
set +x
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/clone-verification-guards.sh"
fail(){ printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
MODE="${IHSS_CLONE_VERIFICATION_MODE:-baseline}"
REF="${IHSS_EXPECTED_CLONE_PROJECT_REF:-}"
PROV="${IHSS_CLONE_PROVENANCE_FILE:-}"
PROV_SIG="${IHSS_CLONE_PROVENANCE_SIGNATURE_FILE:-}"
APP="${IHSS_CLONE_APPROVAL_MANIFEST_FILE:-}"
APP_SIG="${IHSS_CLONE_APPROVAL_SIGNATURE_FILE:-}"
KEY="${IHSS_CLONE_TRUSTED_PUBLIC_KEY_FILE:-}"
FP="${IHSS_CLONE_TRUSTED_KEY_FINGERPRINT:-}"
REGION="${IHSS_CLONE_EXPECTED_REGION:-}"
SCOPE=clone:read-only-verify
[[ $# -eq 0 ]]||fail "No positional arguments." 2
clone_verification_opt_in_is_valid "${IHSS_RUN_CLONE_VERIFICATION:-}"||fail "Explicit opt-in required." 3
clone_verification_no_generic_db_env||fail "Unset generic PostgreSQL environment variables." 4
clone_verification_mode_is_valid "$MODE"||fail "Invalid verification mode." 5
clone_verification_expected_ref_is_valid "$REF"||fail "Expected clone ref is invalid." 6
clone_verification_ref_is_not_production "$REF"||fail "Production project ref is forbidden." 7
[[ -r "$PROV" ]]||fail "Signed post-operation provenance is required." 8
[[ -r "$PROV_SIG" ]]||fail "Detached provenance signature is required." 8
[[ -r "$APP" ]]||fail "Signed pre-operation approval is required." 8
[[ -r "$APP_SIG" ]]||fail "Detached approval signature is required." 8
[[ -n "$KEY" && -r "$KEY" ]]||fail "Trusted owner public key is required; live operation remains MANUAL_REQUIRED." 9
[[ "$FP" =~ ^[a-f0-9]{64}$ ]]||fail "Out-of-band trusted key fingerprint is required." 9
[[ -n "$REGION" ]]||fail "Independently verified target region is required." 9
command -v node >/dev/null 2>&1||fail "Node.js is required." 9
node "$ROOT/scripts/phase-3-3-d-evidence.mjs" verify-approval --manifest "$APP" --signature "$APP_SIG" --trusted-public-key "$KEY" --trusted-fingerprint "$FP" --source-ref "uitozuuuvypkqdnslsij" --target-ref "$REF" --region "$REGION" --scope "$SCOPE" >/dev/null||fail "Signed owner approval failed." 10
node "$ROOT/scripts/phase-3-3-d-evidence.mjs" verify-provenance --manifest "$PROV" --signature "$PROV_SIG" --approval-manifest "$APP" --approval-signature "$APP_SIG" --scope "$SCOPE" --trusted-public-key "$KEY" --trusted-fingerprint "$FP" --source-ref "uitozuuuvypkqdnslsij" --target-ref "$REF" --region "$REGION" >/dev/null||fail "Signed clone provenance or approval linkage failed." 10
python3 "$ROOT/scripts/validate-clone-provenance.py" --manifest "$PROV" --expected-clone-ref "$REF" --source-project-ref "uitozuuuvypkqdnslsij" >/dev/null||fail "Legacy provenance structural check failed." 10

# Authorization is enforced here as well as through the public shim.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/clone-verification-guards.sh"

fail() { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
TMP_DIR=""
cleanup() {
  local exit_code=$?
  trap - EXIT
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
    rm -rf -- "$TMP_DIR" || true
  fi
  exit "$exit_code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

MODE="${IHSS_CLONE_VERIFICATION_MODE:-baseline}"
EXPECTED_REF="${IHSS_EXPECTED_CLONE_PROJECT_REF:-}"
OPT_IN="${IHSS_RUN_CLONE_VERIFICATION:-}"
DBURL="${IHSS_CLONE_DATABASE_URL:-}"
SSLROOTCERT="${IHSS_CLONE_SSLROOTCERT:-}"
PROVENANCE_FILE="${IHSS_CLONE_PROVENANCE_FILE:-}"
OUT_DIR="${IHSS_CLONE_REPORT_DIR:-$ROOT/artifacts/phase-3-3-c}"

[[ $# -eq 0 ]] || fail "No positional args. Use env vars only." 2
clone_verification_opt_in_is_valid "$OPT_IN" || fail "Set IHSS_RUN_CLONE_VERIFICATION=1 for explicit opt-in." 3
clone_verification_no_generic_db_env || fail "Unset generic DB env vars." 4
clone_verification_mode_is_valid "$MODE" || fail "IHSS_CLONE_VERIFICATION_MODE must be baseline or remediated." 5
clone_verification_expected_ref_is_valid "$EXPECTED_REF" || fail "IHSS_EXPECTED_CLONE_PROJECT_REF must be 20 lowercase alphanumeric chars." 6
clone_verification_ref_is_not_production "$EXPECTED_REF" || fail "Production project ref is forbidden." 7
[[ -n "$DBURL" ]] || fail "IHSS_CLONE_DATABASE_URL is required (not printed)." 8
[[ -n "$SSLROOTCERT" ]] || fail "IHSS_CLONE_SSLROOTCERT is required (trusted CA file)." 9
[[ -r "$SSLROOTCERT" ]] || fail "IHSS_CLONE_SSLROOTCERT is not readable." 10
[[ -n "$PROVENANCE_FILE" ]] || fail "IHSS_CLONE_PROVENANCE_FILE is required (owner-attested manifest path)." 11
[[ -r "$PROVENANCE_FILE" ]] || fail "IHSS_CLONE_PROVENANCE_FILE is not readable." 12

# Validate owner-attested provenance before any database connection.
PROV_HASH="$(python3 "$ROOT/scripts/validate-clone-provenance.py" \
  --manifest "$PROVENANCE_FILE" \
  --expected-clone-ref "$EXPECTED_REF" \
  --source-project-ref "uitozuuuvypkqdnslsij")" || fail "Clone provenance manifest is invalid." 13

PARSED="$(clone_verification_parse_url "$DBURL" "$EXPECTED_REF")" || fail "Database URL invalid/unsupported/missing TLS verify-full/mismatched host/ref/contains password." 13
IFS='|' read -r HOST PORT DBNAME USER SSLMODE URL_SSLROOTCERT <<<"$PARSED"

[[ "$HOST" == "db.${EXPECTED_REF}.supabase.co" ]] || fail "Host/ref mismatch." 14
clone_verification_host_is_supported_direct "$HOST" || fail "Unsupported host." 15
clone_verification_port_is_supported "$PORT" || fail "Unsupported port." 16
clone_verification_dbname_is_supported "$DBNAME" || fail "Unsupported database name." 17
[[ "$SSLMODE" == "verify-full" ]] || fail "sslmode verify-full required." 18
[[ "$URL_SSLROOTCERT" == "$SSLROOTCERT" ]] || fail "URL sslrootcert must match IHSS_CLONE_SSLROOTCERT." 19
[[ -n "$USER" ]] || fail "DB user required." 20

# Password must come from explicit secret file, never URL/argv.
PASS_FILE="${IHSS_CLONE_DB_PASSWORD_FILE:-}"
[[ -n "$PASS_FILE" ]] || fail "IHSS_CLONE_DB_PASSWORD_FILE is required (chmod 0600, password only)." 20
[[ -r "$PASS_FILE" ]] || fail "Password file not readable." 21
PASS_PERMS="$(python3 - <<'PY' "$PASS_FILE"
import os,sys,stat
m=os.stat(sys.argv[1]).st_mode
print(oct(m & 0o777))
PY
)"
[[ "$PASS_PERMS" == "0o600" ]] || fail "Password file must have 0600 permissions." 22
command -v psql >/dev/null 2>&1 || fail "psql is required."
command -v python3 >/dev/null 2>&1 || fail "python3 is required."

TMP_DIR="$(mktemp -d)"
chmod 700 "$TMP_DIR"
PGPASS="$TMP_DIR/.pgpass"
# Password content is read only inside this process. The command line contains
# the credential-file path and non-secret connection metadata, never the secret.
python3 "$ROOT/scripts/write-clone-pgpass.py" \
  --password-file "$PASS_FILE" \
  --output "$PGPASS" \
  --host "$HOST" --port "$PORT" --database "$DBNAME" --username "$USER" || fail "Could not safely prepare PostgreSQL credentials." 23
chmod 600 "$PGPASS"
unset DBURL

# Controlled libpq env only.
export PGPASSFILE="$PGPASS"
export PGSSLMODE="verify-full"
export PGSSLROOTCERT="$SSLROOTCERT"
export PGAPPNAME="ihss-phase-3-3-c-clone-verification"
export PGCONNECT_TIMEOUT="10"
unset PGPASSWORD

PSQL=(psql -X -q --no-password -v ON_ERROR_STOP=1 -h "$HOST" -p "$PORT" -U "$USER" -d "$DBNAME" -Atq)

# Identity preflight before probes.
ACTUAL_DB="$("${PSQL[@]}" -c "select current_database()" </dev/null 2>/dev/null)" || fail "Could not connect for identity check (TLS/identity may be unverified)." 24
[[ "$ACTUAL_DB" == "$DBNAME" ]] || fail "Unexpected database name." 25
VER_NUM="$("${PSQL[@]}" -c "show server_version_num" </dev/null 2>/dev/null)" || fail "Could not read server version." 26
[[ "${VER_NUM:0:2}" == "17" ]] || fail "PostgreSQL 17 required." 27
ACTUAL_USER="$("${PSQL[@]}" -c "select current_user" </dev/null 2>/dev/null)" || fail "Could not read current_user." 28

mkdir -p "$OUT_DIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
JSON_OUT="$OUT_DIR/phase-3-3-c-verification-$STAMP.json"
MD_OUT="$OUT_DIR/phase-3-3-c-verification-$STAMP.md"
RAW_JSON="$TMP_DIR/report.json"

# The owner-attested manifest was validated before connecting; only its hash is reported.

echo "Target verified (host/ref+TLS+identity). Mode=$MODE"

"${PSQL[@]}" \
  -v mode="$MODE" \
  -v expected_ref="$EXPECTED_REF" \
  -v provenance_sha256="$PROV_HASH" \
  -v verified_host="$HOST" \
  -v verified_db="$DBNAME" \
  -v verified_port="$PORT" \
  -v verified_user="$USER" \
  -f "$ROOT/supabase/scripts/verify_phase_3_3_b_clone.sql" > "$RAW_JSON"

python3 "$ROOT/scripts/render-clone-verification-report.py" \
  --json-in "$RAW_JSON" \
  --json-out "$JSON_OUT" \
  --md-out "$MD_OUT" \
  --mode "$MODE" \
  --project-ref "$EXPECTED_REF" \
  --host "$HOST" \
  --dbname "$DBNAME" \
  --pg-version-num "$VER_NUM" \
  --provenance-sha256 "$PROV_HASH" \
  --commit "$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"

echo "JSON: $JSON_OUT"
echo "MD:   $MD_OUT"
