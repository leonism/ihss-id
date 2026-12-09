#!/usr/bin/env bash
set -Eeuo pipefail

# Synthetic clone-verification fixture. Local disposable PG17 only. No hosted targets.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DB_NAME="ihss_clone_verify_test"
IMAGE="postgres:17.11-bookworm"
CONTAINER="ihss-clone-verify-$(date +%s)-$RANDOM"

fail() { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
[[ "${IHSS_RUN_CLONE_VERIFICATION_FIXTURE:-}" == "1" ]] || fail "Set IHSS_RUN_CLONE_VERIFICATION_FIXTURE=1 to opt in." 2
[[ $# -eq 0 ]] || fail "No positional args." 2
command -v docker >/dev/null 2>&1 || fail "Docker required."
docker info >/dev/null 2>&1 || fail "Docker unavailable."

cleanup() { local s=$?; trap - EXIT; docker rm -f "$CONTAINER" >/dev/null 2>&1 || true; exit "$s"; }
trap cleanup EXIT INT TERM

docker run --detach --name "$CONTAINER" \
  --label com.ihss.purpose=clone-verification-fixture \
  -e POSTGRES_DB="$DB_NAME" -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=postgres \
  -v "$ROOT:/workspace:ro" "$IMAGE" >/dev/null

for _ in $(seq 1 45); do
  docker exec "$CONTAINER" pg_isready -U postgres -d "$DB_NAME" >/dev/null 2>&1 && break
  sleep 1
done
docker exec "$CONTAINER" pg_isready -U postgres -d "$DB_NAME" >/dev/null 2>&1 || fail "PG not ready."

ver="$(docker exec "$CONTAINER" psql -U postgres -d "$DB_NAME" -Atqc 'show server_version_num')"
[[ "${ver:0:2}" == "17" ]] || fail "PG17 required."

# Baseline synthetic: load legacy fixture (disposable DB only).
docker exec "$CONTAINER" psql -U postgres -d "$DB_NAME" -v ON_ERROR_STOP=1 -f /workspace/supabase/tests_legacy/legacy_remote_security_fixture.sql >/dev/null

# Inventory assertions (baseline)
docker exec "$CONTAINER" psql -U postgres -d "$DB_NAME" -v ON_ERROR_STOP=1 -Atqc "select count(*) from pg_inherits i join pg_class p on p.oid=i.inhparent join pg_namespace n on n.oid=p.relnamespace where n.nspname='audit' and p.relname='logs'" | grep -qx '24' || fail "expected 24 audit partitions"
docker exec "$CONTAINER" psql -U postgres -d "$DB_NAME" -v ON_ERROR_STOP=1 -Atqc "select count(*) from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where not t.tgisinternal and n.nspname='public' and t.tgname='audit_capture'" | grep -qx '1' || fail "expected audit_capture trigger"
docker exec "$CONTAINER" psql -U postgres -d "$DB_NAME" -v ON_ERROR_STOP=1 -Atqc "select count(*) from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where not t.tgisinternal and n.nspname='public' and t.tgname='audit_trigger'" | grep -qx '1' || fail "expected audit_trigger trigger"

echo "Synthetic clone-verification fixture passed (baseline inventory)."
