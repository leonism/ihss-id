#!/usr/bin/env bash
set -Eeuo pipefail

# This runner owns its test database lifecycle. It accepts no database URL,
# does not publish a port, and never connects to a caller-supplied PostgreSQL.
readonly ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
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

command -v docker >/dev/null 2>&1 || fail "Docker CLI is required."
docker info >/dev/null 2>&1 || fail "Docker daemon is unavailable."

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
for _ in $(seq 1 45); do
  if docker exec "$CONTAINER_NAME" pg_isready -U postgres -d "$DATABASE_NAME" >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 1
done
[[ "$ready" -eq 1 ]] || fail "Disposable PostgreSQL did not become ready."

actual_database="$(docker exec "$CONTAINER_NAME" psql -U postgres -d "$DATABASE_NAME" -Atqc 'SELECT current_database();')"
[[ "$actual_database" == "$DATABASE_NAME" ]] || fail "Unexpected database name; refusing fixture execution."

server_version_num="$(docker exec "$CONTAINER_NAME" psql -U postgres -d "$DATABASE_NAME" -Atqc 'SHOW server_version_num;')"
server_major=$((server_version_num / 10000))
[[ "$server_major" -eq 17 ]] || fail "Expected PostgreSQL 17, got server_version_num=$server_version_num."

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
[[ "$empty_database" == "t" ]] || fail "Database is not empty; refusing fixture execution."

printf 'Verified database=%s PostgreSQL=%s\n' "$actual_database" "$server_major"

# The official PostgreSQL image includes the PGDG apt repository. Install the
# version-matched pgTAP extension and pg_prove test runner inside this throwaway
# container only.
server_version_before_install="$(docker exec "$CONTAINER_NAME" psql -U postgres -d "$DATABASE_NAME" -Atqc 'SHOW server_version;')"

docker exec --user root "$CONTAINER_NAME" sh -lc \
  'apt-get update -qq && apt-get install -y --no-install-recommends --no-upgrade postgresql-17-pgtap libtap-parser-sourcehandler-pgtap-perl >/dev/null && rm -rf /var/lib/apt/lists/*'

server_version_after_install="$(docker exec "$CONTAINER_NAME" psql -U postgres -d "$DATABASE_NAME" -Atqc 'SHOW server_version;')"
[[ "$server_version_after_install" == "$server_version_before_install" ]] || fail "Installing pgTAP changed the PostgreSQL server version."

docker exec "$CONTAINER_NAME" psql -U postgres -d "$DATABASE_NAME" -v ON_ERROR_STOP=1 \
  -c 'CREATE EXTENSION pgtap;'

extension_present="$(docker exec "$CONTAINER_NAME" psql -U postgres -d "$DATABASE_NAME" -Atqc \
  "SELECT count(*) = 1 FROM pg_extension WHERE extname = 'pgtap';")"
[[ "$extension_present" == "t" ]] || fail "pgTAP extension was not installed."

# Packages are installed while the container can reach Debian repositories.
# Detach it from the bridge before loading/executing the SQL fixture. The test
# process uses only the container-local PostgreSQL Unix socket thereafter.
docker network disconnect bridge "$CONTAINER_NAME"

pg_prove_present="$(docker exec "$CONTAINER_NAME" sh -lc 'command -v pg_prove >/dev/null 2>&1 && echo yes || echo no')"
[[ "$pg_prove_present" == "yes" ]] || fail "pg_prove is unavailable; refusing to treat psql exit status as a TAP pass."

printf 'Running legacy security regression with pg_prove\n'
docker exec --user postgres "$CONTAINER_NAME" pg_prove \
  --dbname="$DATABASE_NAME" \
  --username=postgres \
  /workspace/supabase/tests_legacy/legacy_security_regression.test.sql

printf 'Legacy security regression passed. Disposable container will now be destroyed.\n'
