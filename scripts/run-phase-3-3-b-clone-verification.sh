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
export IHSS_PHASE_3_3_D_VERIFIED=1
exec bash "$ROOT/scripts/run-phase-3-3-b-clone-verification-internal.sh"
