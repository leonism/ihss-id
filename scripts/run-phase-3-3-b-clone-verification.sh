#!/usr/bin/env bash
set -Eeuo pipefail
set +x

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/clone-verification-guards.sh"

fail() { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
TMP_DIR=""
cleanup() {
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT INT TERM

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

# Validate the owner-attested manifest before any database connection.
PROV_HASH="$(python3 - "$PROVENANCE_FILE" "$EXPECTED_REF" <<'PY'
import datetime as dt
import hashlib
import json
import re
import sys
from pathlib import Path

path, expected = Path(sys.argv[1]), sys.argv[2]
source_ref = "uitozuuuvypkqdnslsij"
ref_re = re.compile(r"^[a-z0-9]{20}$")
required = (
    "approved_clone_project_ref", "source_project_ref",
    "owner_approval_reference", "clone_created_at", "region",
    "backup_provenance_reference", "restore_rehearsal_reference",
    "responsible_operator",
)
if path.is_symlink() or not path.is_file():
    raise SystemExit("invalid manifest file")
raw = path.read_bytes()
if len(raw) > 65536:
    raise SystemExit("manifest too large")
doc = json.loads(raw)
if not isinstance(doc, dict):
    raise SystemExit("manifest root must be an object")
if not ref_re.fullmatch(expected):
    raise SystemExit("invalid expected reference")
for key in required:
    value = doc.get(key)
    if not isinstance(value, str) or not value.strip() or len(value) > 512:
        raise SystemExit("manifest required field missing")
    if re.search(r"(password|secret|token|credential|connection.?string|database.?url|api.?key|jwt)", key, re.I):
        raise SystemExit("sensitive manifest key rejected")
    if re.search(r"(postgres(?:ql)?://|bearer\s+|eyJ[A-Za-z0-9_-]{10,}\.)", value, re.I):
        raise SystemExit("secret-like manifest value rejected")
if doc["approved_clone_project_ref"] != expected or doc["source_project_ref"] != source_ref:
    raise SystemExit("manifest project reference mismatch")
created = dt.datetime.fromisoformat(doc["clone_created_at"].replace("Z", "+00:00"))
if created.tzinfo is None:
    raise SystemExit("manifest timestamp requires timezone")
print(hashlib.sha256(raw).hexdigest())
PY
)" || fail "Clone provenance manifest is invalid." 13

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
python3 - "$PASS_FILE" "$PGPASS" "$HOST" "$PORT" "$DBNAME" "$USER" <<'PY'
import os
import stat
import sys
from pathlib import Path

source, destination, host, port, database, username = map(Path, sys.argv[1:3]) + [] if False else (None,)*6
source = Path(sys.argv[1])
destination = Path(sys.argv[2])
host, port, database, username = sys.argv[3:7]
if source.is_symlink() or not source.is_file():
    raise SystemExit("credential source must be a regular non-symlink file")
info = source.stat(follow_symlinks=False)
if not stat.S_ISREG(info.st_mode) or (info.st_mode & 0o777) != 0o600:
    raise SystemExit("credential source must be a regular 0600 file")
if hasattr(os, "geteuid") and info.st_uid != os.geteuid():
    raise SystemExit("credential source owner mismatch")
password = source.read_text(encoding="utf-8")
if password.endswith("\n"):
    password = password[:-1]
if not password or any(ord(c) < 32 or ord(c) == 127 for c in password):
    raise SystemExit("credential content is empty or contains control characters")
fields = (host, port, database, username)
if any(not value or any(ord(c) < 32 or ord(c) == 127 or c in "\r\n\x00:" for c in value) for value in fields):
    raise SystemExit("invalid pgpass connection field")
def escape(value):
    return value.replace("\\", "\\\\").replace(":", "\\:")
record = ":".join(escape(value) for value in (*fields, password)) + "\n"
flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL
if hasattr(os, "O_NOFOLLOW"):
    flags |= os.O_NOFOLLOW
fd = os.open(destination, flags, 0o600)
with os.fdopen(fd, "w", encoding="utf-8") as stream:
    os.fchmod(stream.fileno(), 0o600)
    stream.write(record)
    stream.flush()
    os.fsync(stream.fileno())
PY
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
