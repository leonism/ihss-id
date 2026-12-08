#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNNER="$ROOT/scripts/test-legacy-security-fixture.sh"
TMP_DIR="$(mktemp -d)"
DOCKER_LOG="$TMP_DIR/docker.log"
mkdir -p "$TMP_DIR/bin"
trap 'rm -rf "$TMP_DIR"' EXIT

cat > "$TMP_DIR/bin/docker" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${DOCKER_CALL_LOG:?}"
case "${1:-}" in
  context)
    case "${2:-}" in
      show) printf 'default\n'; exit 0 ;;
      inspect) printf '%s\n' "${DOCKER_CONTEXT_ENDPOINT:-unix:///var/run/docker.sock}"; exit 0 ;;
    esac
    ;;
  info) exit 1 ;;
esac
exit 1
SH
chmod +x "$TMP_DIR/bin/docker"

assert_rejected_without_docker() {
  local label="$1"
  shift
  : > "$DOCKER_LOG"
  if env -u IHSS_RUN_LEGACY_SECURITY_TESTS -u DATABASE_URL -u SUPABASE_DB_URL -u DOCKER_HOST -u DOCKER_CONTEXT \
    DOCKER_CALL_LOG="$DOCKER_LOG" PATH="$TMP_DIR/bin:$PATH" "$@"; then
    printf 'FAIL: %s unexpectedly succeeded\n' "$label" >&2
    exit 1
  fi
  if [[ -s "$DOCKER_LOG" ]]; then
    printf 'FAIL: %s reached Docker before rejecting the unsafe request\n' "$label" >&2
    cat "$DOCKER_LOG" >&2
    exit 1
  fi
  printf 'PASS: %s\n' "$label"
}

assert_rejected_without_docker "missing explicit opt-in" "$RUNNER"
assert_rejected_without_docker "positional database URL rejected" env IHSS_RUN_LEGACY_SECURITY_TESTS=1 "$RUNNER" "postgresql://localhost/other"
assert_rejected_without_docker "DATABASE_URL rejected" env IHSS_RUN_LEGACY_SECURITY_TESTS=1 DATABASE_URL="postgresql://localhost/other" "$RUNNER"
assert_rejected_without_docker "SUPABASE_DB_URL rejected" env IHSS_RUN_LEGACY_SECURITY_TESTS=1 SUPABASE_DB_URL="postgresql://db.example.invalid/remote" "$RUNNER"
assert_rejected_without_docker "DOCKER_HOST remote daemon rejected" env IHSS_RUN_LEGACY_SECURITY_TESTS=1 DOCKER_HOST="tcp://198.51.100.10:2375" "$RUNNER"
assert_rejected_without_docker "DOCKER_CONTEXT override rejected" env IHSS_RUN_LEGACY_SECURITY_TESTS=1 DOCKER_CONTEXT="remote-production" "$RUNNER"

# A remote endpoint selected as the configured default context must also be
# rejected after context inspection and before Docker daemon access/container creation.
: > "$DOCKER_LOG"
if env -u IHSS_RUN_LEGACY_SECURITY_TESTS -u DATABASE_URL -u SUPABASE_DB_URL -u DOCKER_HOST -u DOCKER_CONTEXT \
  IHSS_RUN_LEGACY_SECURITY_TESTS=1 DOCKER_CONTEXT_ENDPOINT="tcp://198.51.100.10:2375" \
  DOCKER_CALL_LOG="$DOCKER_LOG" PATH="$TMP_DIR/bin:$PATH" "$RUNNER"; then
  printf 'FAIL: configured remote Docker context unexpectedly succeeded\n' >&2
  exit 1
fi
if ! grep -q '^context inspect default ' "$DOCKER_LOG"; then
  printf 'FAIL: runner did not inspect the configured Docker endpoint\n' >&2
  cat "$DOCKER_LOG" >&2
  exit 1
fi
if grep -Eq '^(info|run)( |$)' "$DOCKER_LOG"; then
  printf 'FAIL: runner contacted or created a container on the remote Docker endpoint\n' >&2
  cat "$DOCKER_LOG" >&2
  exit 1
fi
printf 'PASS: configured remote Docker endpoint rejected before daemon access\n'

# With explicit opt-in but a Docker daemon that is unavailable, the runner must
# fail closed before creating a container.
: > "$DOCKER_LOG"
if env -u IHSS_RUN_LEGACY_SECURITY_TESTS -u DATABASE_URL -u SUPABASE_DB_URL -u DOCKER_HOST -u DOCKER_CONTEXT \
  IHSS_RUN_LEGACY_SECURITY_TESTS=1 DOCKER_CALL_LOG="$DOCKER_LOG" \
  PATH="$TMP_DIR/bin:$PATH" "$RUNNER"; then
  printf 'FAIL: unavailable Docker daemon unexpectedly succeeded\n' >&2
  exit 1
fi
if ! grep -q '^info$' "$DOCKER_LOG"; then
  printf 'FAIL: runner did not perform the Docker availability check\n' >&2
  cat "$DOCKER_LOG" >&2
  exit 1
fi
if grep -q '^run ' "$DOCKER_LOG"; then
  printf 'FAIL: runner attempted to create a container when Docker info failed\n' >&2
  cat "$DOCKER_LOG" >&2
  exit 1
fi
printf 'PASS: unavailable Docker daemon fails closed before container creation\n'
