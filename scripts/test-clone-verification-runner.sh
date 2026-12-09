#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNNER="$ROOT/scripts/run-phase-3-3-b-clone-verification.sh"
source "$ROOT/scripts/lib/clone-verification-guards.sh"

pass() { printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }

assert_ok() { local label="$1"; shift; if "$@"; then pass "$label"; else fail "$label"; fi; }
assert_no() { local label="$1"; shift; if "$@"; then fail "$label"; else pass "$label"; fi; }

assert_ok "opt-in 1 accepted" clone_verification_opt_in_is_valid "1"
assert_no "missing opt-in rejected" clone_verification_opt_in_is_valid ""
assert_ok "valid ref accepted" clone_verification_expected_ref_is_valid "abcdefghijklmnopqrst"
assert_no "bad ref rejected" clone_verification_expected_ref_is_valid "ABC"
assert_no "production ref rejected" clone_verification_ref_is_not_production "uitozuuuvypkqdnslsij"
assert_ok "non-production ref ok" clone_verification_ref_is_not_production "abcdefghijklmnopqrst"
assert_ok "host matches ref" clone_verification_host_matches_ref "db.abcdefghijklmnopqrst.supabase.co" "abcdefghijklmnopqrst"
assert_no "host mismatch rejected" clone_verification_host_matches_ref "db.other.supabase.co" "abcdefghijklmnopqrst"
assert_no "mode bad rejected" clone_verification_mode_is_valid "prod"
assert_ok "mode baseline ok" clone_verification_mode_is_valid "baseline"
assert_ok "mode remediated ok" clone_verification_mode_is_valid "remediated"

# Runner preflight (must fail before psql connect)
assert_rejected() {
  local label="$1"; shift
  if "$@" >/tmp/clone-runner-test.out 2>&1; then
    printf 'FAIL: %s unexpectedly succeeded\n' "$label" >&2
    cat /tmp/clone-runner-test.out >&2
    exit 1
  fi
  pass "$label"
}

assert_rejected "missing opt-in" env -u IHSS_RUN_CLONE_VERIFICATION -u IHSS_EXPECTED_CLONE_PROJECT_REF -u IHSS_CLONE_DATABASE_URL "$RUNNER"
assert_rejected "missing expected ref" env IHSS_RUN_CLONE_VERIFICATION=1 -u IHSS_EXPECTED_CLONE_PROJECT_REF -u IHSS_CLONE_DATABASE_URL "$RUNNER"
assert_rejected "production ref rejected" env IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF=uitozuuuvypkqdnslsij IHSS_CLONE_DATABASE_URL='postgresql://postgres@db.uitozuuuvypkqdnslsij.supabase.co/postgres' "$RUNNER"
assert_rejected "host/ref mismatch rejected" env IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF=abcdefghijklmnopqrst IHSS_CLONE_DATABASE_URL='postgresql://postgres@db.otherproject.supabase.co/postgres' "$RUNNER"
assert_rejected "missing db url rejected" env IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF=abcdefghijklmnopqrst -u IHSS_CLONE_DATABASE_URL "$RUNNER"
assert_rejected "bad mode rejected" env IHSS_RUN_CLONE_VERIFICATION=1 IHSS_CLONE_VERIFICATION_MODE=prod IHSS_EXPECTED_CLONE_PROJECT_REF=abcdefghijklmnopqrst IHSS_CLONE_DATABASE_URL='postgresql://postgres@db.abcdefghijklmnopqrst.supabase.co/postgres' "$RUNNER"
assert_rejected "positional arg rejected" env IHSS_RUN_CLONE_VERIFICATION=1 IHSS_EXPECTED_CLONE_PROJECT_REF=abcdefghijklmnopqrst IHSS_CLONE_DATABASE_URL='postgresql://postgres@db.abcdefghijklmnopqrst.supabase.co/postgres' "$RUNNER" foo

printf 'All clone-verification runner guard tests passed.\n'
