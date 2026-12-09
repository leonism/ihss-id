#!/usr/bin/env bash
set -Eeuo pipefail
set +x

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/clone-verification-guards.sh"

fail() { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
cleanup() { rm -f "${TMP_PG_PASS:-}" 2>/dev/null || true; }
trap cleanup EXIT INT TERM

MODE="${IHSS_CLONE_VERIFICATION_MODE:-baseline}"
EXPECTED_REF="${IHSS_EXPECTED_CLONE_PROJECT_REF:-}"
OPT_IN="${IHSS_RUN_CLONE_VERIFICATION:-}"
ROLLBACK_PROBES="${IHSS_CLONE_ROLLBACK_PROBES:-0}"
DBURL="${IHSS_CLONE_DATABASE_URL:-}"
TMP_PG_PASS=""

[[ $# -eq 0 ]] || fail "No positional args. Use env vars only." 2
clone_verification_opt_in_is_valid "$OPT_IN" || fail "Set IHSS_RUN_CLONE_VERIFICATION=1 for explicit opt-in." 3
clone_verification_no_generic_db_env || fail "Unset generic DB env vars (DATABASE_URL/SUPABASE_DB_URL/POSTGRES_URL/PGHOST/PGPASSWORD)." 4
clone_verification_mode_is_valid "$MODE" || fail "IHSS_CLONE_VERIFICATION_MODE must be baseline or remediated." 5
clone_verification_expected_ref_is_valid "$EXPECTED_REF" || fail "IHSS_EXPECTED_CLONE_PROJECT_REF must be a 20-char lowercase project ref." 6
clone_verification_ref_is_not_production "$EXPECTED_REF" || fail "Production project ref is forbidden." 7
[[ -n "$DBURL" ]] || fail "IHSS_CLONE_DATABASE_URL is required (not printed)." 8
clone_verification_url_is_safe "$DBURL" "$EXPECTED_REF" >/dev/null || fail "Database URL does not match expected clone ref/shape or TLS requirements." 9
[[ "$ROLLBACK_PROBES" == "0" || "$ROLLBACK_PROBES" == "1" ]] || fail "IHSS_CLONE_ROLLBACK_PROBES must be 0 or 1." 10

command -v psql >/dev/null 2>&1 || fail "psql is required."

# Verify identity before probes. Never print URL.
ACTUAL_DB="$(psql "$DBURL" -Atqc "select current_database()" </dev/null 2>/dev/null)" || fail "Could not connect for identity check (TLS/identity may be unverified)." 11
[[ "$ACTUAL_DB" == "postgres" ]] || fail "Unexpected database name." 12
VER_NUM="$(psql "$DBURL" -Atqc "show server_version_num" </dev/null 2>/dev/null)" || fail "Could not read server version." 13
[[ "${VER_NUM:0:2}" == "17" ]] || fail "PostgreSQL 17 required." 14

OUT_DIR="${IHSS_CLONE_REPORT_DIR:-$ROOT/artifacts}"
mkdir -p "$OUT_DIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
JSON_OUT="$OUT_DIR/phase-3-3-c-clone-verification-$STAMP.json"
MD_OUT="$OUT_DIR/phase-3-3-c-clone-verification-$STAMP.md"

echo "Target verified (host/ref+TLS guard + PG17). Mode=$MODE rollback_probes=$ROLLBACK_PROBES"
echo "Report: $MD_OUT"

psql "$DBURL" -v ON_ERROR_STOP=1 \
  -v mode="$MODE" \
  -v expected_ref="$EXPECTED_REF" \
  -v rollback_probes="$ROLLBACK_PROBES" \
  -f "$ROOT/supabase/scripts/verify_phase_3_3_b_clone.sql" > "$MD_OUT"

python3 - "$JSON_OUT" "$MODE" "$EXPECTED_REF" "$STAMP" "$MD_OUT" <<'PY'
import json,sys
out,mode,ref,stamp,md = sys.argv[1:6]
json.dump({
  "timestamp_utc": stamp,
  "expected_clone_ref": ref,
  "mode": mode,
  "report_markdown": md,
  "status": "GENERATED",
  "note": "Sanitized report. No credentials. No production access. Clone lineage not technically proven by ref alone."
}, open(out,'w'), indent=2)
print(out)
PY
