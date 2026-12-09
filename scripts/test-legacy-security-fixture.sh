#!/usr/bin/env bash
set -Eeuo pipefail

# This runner owns its test database lifecycle. It accepts no database URL,
# does not publish a port, and never connects to a caller-supplied PostgreSQL.
readonly ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/legacy-security-guards.sh"
readonly DATABASE_NAME="ihss_legacy_security_test"
readonly POSTGRES_IMAGE="postgres:17.11-bookworm"
readonly CONTAINER_NAME="ihss-legacy-security-$(date +%s)-$RANDOM"

fail() {
  printf 'ERROR: %s\n' "$1" >&2
  exit "${2:-1}"
}

if [[ $# -ne 0 ]]; then
  fail "This runner does not accept database URLs or positional arguments. It provisions its own disposable database." 2
fi

if [[ "${IHSS_RUN_LEGACY_SECURITY_TESTS:-}" != "1" ]]; then
  fail "Set IHSS_RUN_LEGACY_SECURITY_TESTS=1 to explicitly opt in." 2
fi

if [[ -n "${DATABASE_URL:-}" || -n "${SUPABASE_DB_URL:-}" ]]; then
  fail "DATABASE_URL and SUPABASE_DB_URL must be unset. External database targets are not supported." 3
fi

if [[ -n "${DOCKER_HOST:-}" || -n "${DOCKER_CONTEXT:-}" ]]; then
  fail "DOCKER_HOST and DOCKER_CONTEXT overrides are not supported; only the default local Docker context is allowed." 3
fi

command -v docker >/dev/null 2>&1 || fail "Docker CLI is required."
docker_context="$(docker context show 2>/dev/null)" || fail "Could not inspect the active Docker context."
docker_endpoint="$(docker context inspect "$docker_context" --format '{{(index .Endpoints "docker").Host}}' 2>/dev/null)" || fail "Could not inspect the active Docker endpoint."
case "$docker_endpoint" in
  unix://*) ;;
  *) fail "Only a local Unix-socket Docker endpoint is allowed; refusing endpoint type: ${docker_endpoint%%:*}" 3 ;;
esac
docker info >/dev/null 2>&1 || fail "Local Docker daemon is unavailable."

# The database has no published port. The test process connects only through
# docker exec and the container's local Unix socket.
command -v od >/dev/null 2>&1 || fail "od is required to generate a temporary database password."
readonly POSTGRES_PASSWORD="$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')"
[[ "${#POSTGRES_PASSWORD}" -ge 32 ]] || fail "Could not generate a temporary database password."

cleanup() {
  local status=$?
  trap - EXIT
  docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
  exit "$status"
}
trap cleanup EXIT INT TERM

printf 'Starting disposable %s database in %s\n' "$POSTGRES_IMAGE" "$DATABASE_NAME"
docker run --detach \
  --name "$CONTAINER_NAME" \
  --label "com.ihss.purpose=legacy-security-test" \
  --env "POSTGRES_DB=$DATABASE_NAME" \
  --env "POSTGRES_USER=postgres" \
  --env "POSTGRES_PASSWORD=$POSTGRES_PASSWORD" \
  --volume "$ROOT:/workspace:ro" \
  "$POSTGRES_IMAGE" >/dev/null

ready=0
actual_database=""
for _ in $(seq 1 60); do
  # pg_isready only confirms the server accepts connections. During first-time
  # image initialization it may do so before POSTGRES_DB has been created.
  # Require a successful SQL connection to the exact target database instead.
  candidate_database="$(
    docker exec "$CONTAINER_NAME" psql -X -w -qAt -U postgres -d "$DATABASE_NAME" \
      -c 'SELECT current_database();' 2>/dev/null
  )" || candidate_database=""
  if legacy_security_database_connection_is_ready "$candidate_database"; then
    actual_database="$candidate_database"
    ready=1
    break
  fi
  sleep 1
done
[[ "$ready" -eq 1 ]] || fail "Disposable PostgreSQL fixture database did not become queryable within 60 seconds."
legacy_security_database_identity_is_valid "$actual_database" || fail "Unexpected database name; refusing fixture execution."

server_version_num="$(docker exec "$CONTAINER_NAME" psql -U postgres -d "$DATABASE_NAME" -Atqc 'SHOW server_version_num;')"
server_major=$((server_version_num / 10000))
legacy_security_postgres17_is_valid "$server_version_num" || fail "Expected PostgreSQL 17, got server_version_num=$server_version_num."

empty_database="$(docker exec "$CONTAINER_NAME" psql -U postgres -d "$DATABASE_NAME" -Atqc "
  SELECT
    NOT EXISTS (
      SELECT 1 FROM pg_namespace
      WHERE nspname IN ('audit', 'auth')
    )
    AND NOT EXISTS (
      SELECT 1
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND c.relkind IN ('r', 'p', 'v', 'm', 'S', 'f')
    );
")"
legacy_security_database_is_empty "$empty_database" || fail "Database is not empty; refusing fixture execution."

printf 'Verified database=%s PostgreSQL=%s\n' "$actual_database" "$server_major"

# The official PostgreSQL image includes the PGDG apt repository. Install the
# version-matched pgTAP extension and pg_prove test runner inside this throwaway
# container only.
# Extract only pgTAP's SQL extension files from the matching PostgreSQL 17
# package. Do not install the server package: that could replace files used by
# the already-running PostgreSQL container and create a server/library mismatch.
server_share="$(docker exec "$CONTAINER_NAME" pg_config --sharedir)"
docker exec --user root --env "SERVER_SHARE=$server_share" "$CONTAINER_NAME" sh -lc \
  'set -eu
   apt-get update -qq
   mkdir -p /tmp/pgtap-download /tmp/pgtap-unpacked
   cd /tmp/pgtap-download
   apt-get download postgresql-17-pgtap
   dpkg-deb -x postgresql-17-pgtap_*.deb /tmp/pgtap-unpacked
   cp /tmp/pgtap-unpacked/usr/share/postgresql/17/extension/pgtap.control "$SERVER_SHARE/extension/"
   cp /tmp/pgtap-unpacked/usr/share/postgresql/17/extension/pgtap--*.sql "$SERVER_SHARE/extension/"
   rm -rf /tmp/pgtap-download /tmp/pgtap-unpacked /var/lib/apt/lists/*'

docker exec "$CONTAINER_NAME" psql -U postgres -d "$DATABASE_NAME" -v ON_ERROR_STOP=1 \
  -c 'CREATE EXTENSION pgtap;'

extension_present="$(docker exec "$CONTAINER_NAME" psql -U postgres -d "$DATABASE_NAME" -Atqc \
  "SELECT count(*) = 1 FROM pg_extension WHERE extname = 'pgtap';")"
[[ "$extension_present" == "t" ]] || fail "pgTAP extension was not installed."

# Packages are downloaded while the container can reach Debian repositories.
# Detach it from the bridge before fixture SQL executes. Tests use only the
# container-local PostgreSQL Unix socket.
docker network disconnect bridge "$CONTAINER_NAME"

printf 'Running legacy security regression with pgTAP TAP-output validation\n'
set +e
tap_output="$(docker exec --user postgres "$CONTAINER_NAME" psql \
  -X -A -t -q -U postgres -d "$DATABASE_NAME" -v ON_ERROR_STOP=1 \
  -f /workspace/supabase/tests_legacy/legacy_security_regression.test.sql 2>&1)"
test_status=$?
set -e
printf '%s\n' "$tap_output"
[[ "$test_status" -eq 0 ]] || fail "Legacy pgTAP SQL execution failed with exit code $test_status."

plan_count="$(printf '%s\n' "$tap_output" | grep -E '^1\.\.[0-9]+$' | tail -n 1 | sed 's/^1\.\.//')"
ok_count="$(printf '%s\n' "$tap_output" | grep -Ec '^ok [0-9]+($| )' || true)"
not_ok_count="$(printf '%s\n' "$tap_output" | grep -Ec '^not ok [0-9]+($| )' || true)"
[[ "$plan_count" == "50" ]] || fail "Expected pgTAP plan 50, received ${plan_count:-missing}."
[[ "$ok_count" == "50" ]] || fail "Expected 50 successful assertions, received $ok_count."
[[ "$not_ok_count" == "0" ]] || fail "pgTAP reported $not_ok_count failed assertions."

printf 'Legacy security regression passed. Disposable container will now be destroyed.\n'
