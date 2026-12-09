#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOL="$ROOT/scripts/phase-3-3-d-evidence.mjs"
DB=ihss_recovery_fixture
IMAGE=postgres:17.11-bookworm
TAG="$(date +%s)-$RANDOM"
SRC="ihss-recovery-source-$TAG"; DST="ihss-recovery-target-$TAG"; BAD="ihss-recovery-failure-$TAG"
TMP="$(mktemp -d)"; ART="$TMP/artifacts"; MAN="$TMP/manifest.json"; SIG="$TMP/manifest.sig.json"
PRIV="$TMP/test-private.pem"; PUB="$TMP/test-public.pem"
fail(){ printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
pass(){ printf 'PASS: %s\n' "$1"; }
cleanup(){ local rc=$?;trap - EXIT INT TERM; if command -v docker >/dev/null 2>&1;then docker rm -f "$SRC" "$DST" "$BAD" >/dev/null 2>&1||true;for c in "$SRC" "$DST" "$BAD";do if docker container inspect "$c" >/dev/null 2>&1;then echo "ERROR: leftover container $c" >&2;rc=1;fi;done;fi;rm -rf -- "$TMP";exit "$rc"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
[[ "${IHSS_RUN_PHASE_3_3_D_RECOVERY_FIXTURE:-}" == 1 ]]||fail "Explicit fixture opt-in required." 2
[[ $# -eq 0 ]]||fail "No positional arguments accepted." 2
for n in DATABASE_URL SUPABASE_DB_URL POSTGRES_URL PGHOST PGHOSTADDR PGPORT PGUSER PGDATABASE PGSERVICE PGSERVICEFILE PGPASSWORD PGOPTIONS PGSSLMODE PGSSLROOTCERT PGSSLCERT PGSSLKEY DOCKER_HOST DOCKER_CONTEXT;do [[ -z "${!n:-}" ]]||fail "Unset $n before running fixture." 3;done
command -v docker >/dev/null 2>&1||fail "Docker required."
command -v node >/dev/null 2>&1||fail "Node.js required."
command -v openssl >/dev/null 2>&1||fail "OpenSSL required."
command -v python3 >/dev/null 2>&1||fail "Python required."
CTX="$(docker context show 2>/dev/null)"||fail "Cannot identify Docker context."
ENDPOINT="$(docker context inspect "$CTX" --format '{{(index .Endpoints "docker").Host}}' 2>/dev/null)"||fail "Cannot inspect Docker endpoint."
[[ "$ENDPOINT" == unix://* ]]||fail "Only local Unix-socket Docker endpoint permitted."
docker info >/dev/null 2>&1||fail "Local Docker daemon unavailable."
mkdir -p "$ART/database" "$ART/roles-grants-extensions-config" "$ART/auth-identities" "$ART/storage-metadata" "$ART/storage-object-bytes" "$ART/migrations-seeds" "$ART/project-settings" "$ART/edge-functions" "$ART/external-integrations"
cat >"$ART/migrations-seeds/schema.sql" <<'SQL'
CREATE SCHEMA ihss_recovery_fixture;
CREATE TABLE ihss_recovery_fixture.asset_records(id integer PRIMARY KEY,asset_code text NOT NULL UNIQUE,lifecycle_status text NOT NULL CHECK(lifecycle_status IN('available','deployed','maintenance')));
CREATE INDEX asset_records_status_idx ON ihss_recovery_fixture.asset_records(lifecycle_status);
INSERT INTO ihss_recovery_fixture.asset_records VALUES(1,'SYN-ASSET-001','available'),(2,'SYN-ASSET-002','deployed'),(3,'SYN-ASSET-003','maintenance');
SQL
printf 'CREATE ROLE ihss_fixture_reader NOLOGIN;\n' >"$ART/roles-grants-extensions-config/roles.sql"
cat >"$ART/roles-grants-extensions-config/grants.sql" <<'SQL'
GRANT CONNECT ON DATABASE ihss_recovery_fixture TO ihss_fixture_reader;
GRANT USAGE ON SCHEMA ihss_recovery_fixture TO ihss_fixture_reader;
GRANT SELECT ON ihss_recovery_fixture.asset_records TO ihss_fixture_reader;
SQL
printf '%s\n' '{"classification":"synthetic-only","identity_count":0,"credential_material_included":false,"recovery_state":"NOT_VERIFIED"}' >"$ART/auth-identities/inventory.json"
printf '%s\n' '{"classification":"synthetic-only","bucket_count":0,"object_metadata_count":0,"recovery_state":"NOT_VERIFIED"}' >"$ART/storage-metadata/inventory.json"
printf '%s\n' '{"classification":"synthetic-only","object_byte_count":0,"object_contents_included":false,"recovery_state":"NOT_VERIFIED"}' >"$ART/storage-object-bytes/inventory.json"
printf '%s\n' '{"classification":"synthetic-only","settings_inventory_created":true,"secret_values_included":false,"recovery_state":"NOT_VERIFIED"}' >"$ART/project-settings/inventory.json"
printf '%s\n' '{"classification":"synthetic-only","function_count":0,"secret_values_included":false,"recovery_state":"NOT_VERIFIED"}' >"$ART/edge-functions/inventory.json"
printf '%s\n' '{"classification":"synthetic-only","integration_count":0,"credentials_included":false,"recovery_state":"NOT_VERIFIED"}' >"$ART/external-integrations/inventory.json"
printf '%s\n' '{"classification":"synthetic-only","role_names":["postgres","ihss_fixture_reader"],"password_material_included":false}' >"$ART/roles-grants-extensions-config/inventory.json"
openssl genpkey -algorithm ED25519 -out "$PRIV" >/dev/null 2>&1
openssl pkey -in "$PRIV" -pubout -out "$PUB" >/dev/null 2>&1
chmod 600 "$PRIV" "$PUB"
FP="$(node "$TOOL" fingerprint --public-key "$PUB")"
docker run --network none -d --name "$SRC" --label com.ihss.purpose=phase-3-3-d-recovery-fixture -e POSTGRES_DB="$DB" -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=synthetic-local-only "$IMAGE" >/dev/null
wait_db(){ local c="$1" x="";for _ in $(seq 1 60);do x="$(docker exec "$c" psql -X -U postgres -d "$DB" -Atqc 'select current_database()' 2>/dev/null||true)";[[ "$x" == "$DB" ]]&&return 0;sleep 1;done;return 1; }
wait_db "$SRC"||fail "Source database not ready."
SV="$(docker exec "$SRC" psql -X -U postgres -d "$DB" -Atqc 'show server_version_num')";[[ "${SV:0:2}" == 17 ]]||fail "Source PostgreSQL major mismatch."
docker exec -i "$SRC" psql -X -U postgres -d postgres -v ON_ERROR_STOP=1 <"$ART/roles-grants-extensions-config/roles.sql"
docker exec -i "$SRC" psql -X -U postgres -d "$DB" -v ON_ERROR_STOP=1 <"$ART/migrations-seeds/schema.sql"
docker exec -i "$SRC" psql -X -U postgres -d "$DB" -v ON_ERROR_STOP=1 <"$ART/roles-grants-extensions-config/grants.sql"
EXPECTED="$(docker exec "$SRC" psql -X -U postgres -d "$DB" -Atqc "select count(*)||':'||md5(string_agg(asset_code||'|'||lifecycle_status,',' order by asset_code)) from ihss_recovery_fixture.asset_records")"
docker exec "$SRC" pg_dump -U postgres --format=custom --no-owner --no-acl --dbname="$DB" >"$ART/database/application.dump"
docker exec "$SRC" pg_dump -U postgres --schema-only --no-owner --no-acl --dbname="$DB" >"$ART/database/schema-only.sql"
[[ -s "$ART/database/application.dump" && -s "$ART/database/schema-only.sql" ]]||fail "Backup artifact empty."
node "$TOOL" create-backup-manifest --directory "$ART" --output "$MAN" --target-id synthetic-local-postgres17 --postgres-major 17 --signing-key "$PRIV" --signature-output "$SIG" >/dev/null
node "$TOOL" verify-backup-manifest --directory "$ART" --manifest "$MAN" --expected-target synthetic-local-postgres17 --expected-postgres-major 17 --signature "$SIG" --trusted-public-key "$PUB" --trusted-fingerprint "$FP" >/dev/null
pass "Signed backup manifest and artifact checksums verified."
docker rm -f "$SRC" >/dev/null
! docker container inspect "$SRC" >/dev/null 2>&1||fail "Source still exists before restore."
pass "Source container destroyed before restore."
docker run --network none -d --name "$DST" --label com.ihss.purpose=phase-3-3-d-recovery-fixture -e POSTGRES_DB="$DB" -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=synthetic-local-only "$IMAGE" >/dev/null
wait_db "$DST"||fail "Restore target not ready."
TV="$(docker exec "$DST" psql -X -U postgres -d "$DB" -Atqc 'show server_version_num')";[[ "${TV:0:2}" == 17 ]]||fail "Restore target major mismatch."
docker exec -i "$DST" psql -X -U postgres -d postgres -v ON_ERROR_STOP=1 <"$ART/roles-grants-extensions-config/roles.sql"
docker cp "$ART/database/application.dump" "$DST:/tmp/application.dump" >/dev/null
docker exec "$DST" pg_restore -U postgres --exit-on-error --no-owner --no-acl -d "$DB" /tmp/application.dump
docker exec -i "$DST" psql -X -U postgres -d "$DB" -v ON_ERROR_STOP=1 <"$ART/roles-grants-extensions-config/grants.sql"
ACTUAL="$(docker exec "$DST" psql -X -U postgres -d "$DB" -Atqc "select count(*)||':'||md5(string_agg(asset_code||'|'||lifecycle_status,',' order by asset_code)) from ihss_recovery_fixture.asset_records")"
[[ "$ACTUAL" == "$EXPECTED" ]]||fail "Restored data fingerprint mismatch."
docker exec "$DST" pg_dump -U postgres --schema-only --no-owner --no-acl --dbname="$DB" >"$TMP/restored-schema.sql"
sed '/^\\restrict /d; /^\\unrestrict /d' "$ART/database/schema-only.sql" >"$TMP/source-schema.normalized.sql"
sed '/^\\restrict /d; /^\\unrestrict /d' "$TMP/restored-schema.sql" >"$TMP/restored-schema.normalized.sql"
cmp -s "$TMP/source-schema.normalized.sql" "$TMP/restored-schema.normalized.sql"||fail "Restored schema snapshot mismatch."
ROWS="${ACTUAL%%:*}";[[ "$ROWS" == 3 ]]||fail "Restored row count mismatch."
assert_count(){ [[ "$1" == "$2" ]]; }
assert_count "$ROWS" 3||fail "Expected row count assertion failed."
if assert_count "$ROWS" 4;then fail "Wrong row-count guard unexpectedly passed.";else pass "Wrong expected row count rejected.";fi
docker exec "$DST" psql -X -U postgres -d "$DB" -c 'CREATE TABLE ihss_recovery_fixture.schema_drift(id integer)' >/dev/null
docker exec "$DST" pg_dump -U postgres --schema-only --no-owner --no-acl --dbname="$DB" >"$TMP/drift-schema.sql"
sed '/^\\restrict /d; /^\\unrestrict /d' "$TMP/drift-schema.sql" >"$TMP/drift-schema.normalized.sql"
cmp -s "$TMP/source-schema.normalized.sql" "$TMP/drift-schema.normalized.sql"&&fail "Schema drift was not detected."||pass "Schema drift detected."
docker exec "$DST" psql -X -U postgres -d "$DB" -c 'DROP TABLE ihss_recovery_fixture.schema_drift' >/dev/null
node "$TOOL" verify-backup-manifest --directory "$ART" --manifest "$MAN" --expected-target wrong-target --expected-postgres-major 17 --signature "$SIG" --trusted-public-key "$PUB" --trusted-fingerprint "$FP" >/dev/null 2>&1&&fail "Wrong target accepted."||true
node "$TOOL" verify-backup-manifest --directory "$ART" --manifest "$MAN" --expected-target synthetic-local-postgres17 --expected-postgres-major 16 --signature "$SIG" --trusted-public-key "$PUB" --trusted-fingerprint "$FP" >/dev/null 2>&1&&fail "Wrong PostgreSQL major accepted."||true
cp -a "$ART" "$TMP/corrupt"
python3 - "$TMP/corrupt/database/application.dump" <<'PY'
import pathlib,sys
p=pathlib.Path(sys.argv[1]);b=bytearray(p.read_bytes())
if not b: raise SystemExit("empty backup")
b[0]^=255;p.write_bytes(b)
PY
node "$TOOL" verify-backup-manifest --directory "$TMP/corrupt" --manifest "$MAN" --expected-target synthetic-local-postgres17 --expected-postgres-major 17 --signature "$SIG" --trusted-public-key "$PUB" --trusted-fingerprint "$FP" >/dev/null 2>&1&&fail "Corrupt checksum accepted."||true
docker run --network none -d --name "$BAD" -e POSTGRES_DB="$DB" -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=synthetic-local-only "$IMAGE" >/dev/null
wait_db "$BAD"||fail "Failure target not ready."
docker cp "$TMP/corrupt/database/application.dump" "$BAD:/tmp/bad.dump" >/dev/null
docker exec "$BAD" pg_restore -U postgres --exit-on-error --no-owner --no-acl -d "$DB" /tmp/bad.dump >/dev/null 2>&1&&fail "Corrupt restore unexpectedly succeeded."||true
printf '{"phase":"3.3-D","status":"PASS","mode":"synthetic-local-only","postgresql_major":17,"source_destroyed_before_restore":true,"separate_target_used":true,"restored_row_count":3,"signed_backup_manifest":true,"negative_tests":["wrong-target","wrong-postgresql-major","corrupt-artifact","restore-failure","schema-drift","row-count-mismatch"],"hosted_operations_performed":false}\n' >"$TMP/report.json"
cat "$TMP/report.json"
pass "Synthetic recovery fixture complete; EXIT cleanup removes containers and temporary artifacts."
