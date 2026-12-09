#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNNER="$ROOT/scripts/run-phase-3-3-b-clone-verification.sh"
source "$ROOT/scripts/lib/clone-verification-guards.sh"

pass() { printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
assert_ok() { local label="$1"; shift; if "$@"; then pass "$label"; else fail "$label"; fi; }
assert_no() { local label="$1"; shift; if "$@"; then fail "$label"; else pass "$label"; fi; }

REF="abcdefghijklmnopqrst"
HOST="db.${REF}.supabase.co"
GOOD_URL="postgresql://postgres@${HOST}/postgres?sslmode=verify-full&sslhost=${HOST}"

assert_ok "opt-in 1 accepted" clone_verification_opt_in_is_valid "1"
assert_no "missing opt-in rejected" clone_verification_opt_in_is_valid ""
assert_ok "valid ref accepted" clone_verification_expected_ref_is_valid "$REF"
assert_no "bad ref rejected" clone_verification_expected_ref_is_valid "ABC"
assert_no "production ref rejected" clone_verification_ref_is_not_production "uitozuuuvypkqdnslsij"
assert_ok "non-production ref ok" clone_verification_ref_is_not_production "$REF"
assert_ok "host matches ref" clone_verification_host_matches_ref "$HOST" "$REF"
assert_no "host mismatch rejected" clone_verification_host_matches_ref "db.other.supabase.co" "$REF"
assert_ok "direct host supported" clone_verification_host_is_supported_direct "$HOST"
assert_no "pooler host rejected" clone_verification_host_is_supported_direct "aws-0-ap-northeast-1.pooler.supabase.com"
assert_ok "mode baseline ok" clone_verification_mode_is_valid "baseline"
assert_ok "mode remediated ok" clone_verification_mode_is_valid "remediated"
assert_no "mode bad rejected" clone_verification_mode_is_valid "prod"
assert_ok "safe url accepted" clone_verification_url_is_safe "$GOOD_URL" "$REF"
assert_no "mismatched url host rejected" clone_verification_url_is_safe "postgresql://postgres@db.other.supabase.co/postgres?sslmode=verify-full&sslhost=db.other.supabase.co" "$REF"
assert_no "missing sslmode rejected" clone_verification_url_is_safe "postgresql://postgres@${HOST}/postgres" "$REF"
assert_no "wrong sslhost rejected" clone_verification_url_is_safe "postgresql://postgres@${HOST}/postgres?sslmode=verify-full&sslhost=evil.example" "$REF"
assert_no "generic env vars present rejected" env DATABASE_URL=x bash --noprofile --norc -c 'source scripts/lib/clone-verification-guards.sh; clone_verification_no_generic_db_env'
assert_ok "generic env vars absent ok" env -u DATABASE_URL -u SUPABASE_DB_URL -u POSTGRES_URL -u PGHOST -u PGPASSWORD bash --noprofile --norc -c 'source scripts/lib/clone-verification-guards.sh; clone_verification_no_generic_db_env'

assert_rejected() {
  local label="$1"; shift
  if "$@" >/tmp/clone-runner-test.out 2>&1; then
    printf 'FAIL: %s unexpectedly succeeded\n' "$label" >&2
    cat /tmp/clone-runner-test.out >&2
    exit 1
  fi
  pass "$label"
}

CLEAN_ENV=(env -u IHSS_RUN_CLONE_VERIFICATION -u IHSS_EXPECTED_CLONE_PROJECT_REF -u IHSS_CLONE_DATABASE_URL -u IHSS_CLONE_VERIFICATION_MODE -u IHSS_CLONE_ROLLBACK_PROBES -u DATABASE_URL -u SUPABASE_DB_URL -u POSTGRES_URL -u PGHOST -u PGPASSWORD)

assert_rejected "missing opt-in" "${CLEAN_ENV[@]}" "$RUNNER"
assert_rejected "missing expected ref" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_CLONE_DATABASE_URL="$GOOD_URL" "$RUNNER"
assert_rejected "production ref rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF=uitozuuuvypkqdnslsij IHSS_CLONE_DATABASE_URL="postgresql://postgres@db.uitozuuuvypkqdnslsij.supabase.co/postgres?sslmode=verify-full&sslhost=db.uitozuuuvypkqdnslsij.supabase.co" "$RUNNER"
assert_rejected "host/ref mismatch rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="postgresql://postgres@db.otherprojectrefabcd.supabase.co/postgres?sslmode=verify-full&sslhost=db.otherprojectrefabcd.supabase.co" "$RUNNER"
assert_rejected "missing db url rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" "$RUNNER"
assert_rejected "bad mode rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_CLONE_VERIFICATION_MODE=prod IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="$GOOD_URL" "$RUNNER"
assert_rejected "positional arg rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="$GOOD_URL" "$RUNNER" foo
assert_rejected "generic DATABASE_URL rejected" "${CLEAN_ENV[@]}" DATABASE_URL=postgres://x IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="$GOOD_URL" "$RUNNER"
assert_rejected "pooler/ambiguous host rejected" "${CLEAN_ENV[@]}" IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF="$REF" IHSS_CLONE_DATABASE_URL="postgresql://postgres@aws-0-ap-northeast-1.pooler.supabase.com/postgres?sslmode=require" "$RUNNER"

printf 'All clone-verification runner guard tests passed.\n'
