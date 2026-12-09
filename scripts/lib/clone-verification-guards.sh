#!/usr/bin/env bash
# Pure safety predicates for clone-verification runner. No side effects.

clone_verification_opt_in_is_valid() { [[ "${1:-}" == "1" ]]; }

clone_verification_expected_ref_is_valid() {
  local ref="${1:-}"
  [[ "$ref" =~ ^[a-z0-9]{20}$ ]]
}

clone_verification_ref_is_not_production() {
  [[ "${1:-}" != "uitozuuuvypkqdnslsij" ]]
}

clone_verification_host_matches_ref() {
  local host="${1:-}" ref="${2:-}"
  [[ "$host" == "db.${ref}.supabase.co" ]]
}

clone_verification_host_is_supported_direct() {
  local host="${1:-}"
  [[ "$host" =~ ^db\.[a-z0-9]{20}\.supabase\.co$ ]]
}

clone_verification_port_is_supported() {
  local port="${1:-5432}"
  [[ "$port" == "5432" ]]
}

clone_verification_dbname_is_supported() {
  local db="${1:-}"
  [[ "$db" == "postgres" ]]
}

clone_verification_mode_is_valid() {
  case "${1:-}" in baseline|remediated) return 0 ;; *) return 1 ;; esac
}

clone_verification_no_generic_db_env() {
  local v
  for v in DATABASE_URL SUPABASE_DB_URL POSTGRES_URL PGHOST PGHOSTADDR PGPORT PGUSER PGDATABASE PGSERVICE PGSERVICEFILE PGPASSWORD PGOPTIONS PGSSLMODE PGSSLROOTCERT PGSSLCERT PGSSLKEY; do
    [[ -z "${!v:-}" ]] || return 1
  done
  return 0
}

# Parses and validates URL shape. Prints "host|port|dbname|user|sslmode|sslrootcert" on success.
clone_verification_parse_url() {
  local url="${1:-}" ref="${2:-}"
  python3 - "$url" "$ref" <<'PY'
import sys
from urllib.parse import urlparse, parse_qs, unquote

url, ref = sys.argv[1], sys.argv[2]
try:
    u = urlparse(url)
except Exception:
    sys.exit(20)
if u.scheme not in ('postgres', 'postgresql'):
    sys.exit(10)
host = (u.hostname or '').lower()
if not host:
    sys.exit(11)
if host != f'db.{ref}.supabase.co':
    sys.exit(12)
if 'pooler' in host:
    sys.exit(13)
if u.username is None or u.username == '':
    sys.exit(14)
# reject password in URL
if u.password is not None:
    sys.exit(15)
port = u.port or 5432
if port < 1 or port > 65535:
    sys.exit(16)
path = u.path or ''
dbname = path.lstrip('/') if path else 'postgres'
if dbname == '':
    dbname = 'postgres'
if dbname != 'postgres':
    sys.exit(17)
qs = parse_qs(u.query, keep_blank_values=True)
# reject ambiguous multi-values
for k, v in qs.items():
    if len(v) != 1:
        sys.exit(18)
sslmode = (qs.get('sslmode', [''])[-1] or '').lower()
if sslmode != 'verify-full':
    sys.exit(19)
# reject unsupported params that could redirect/relax
allowed = {'sslmode', 'sslrootcert', 'connect_timeout', 'application_name'}
bad = set(k.lower() for k in qs.keys()) - allowed
if bad:
    sys.exit(21)
sslrootcert = qs.get('sslrootcert', [''])[-1]
if not sslrootcert:
    sys.exit(22)
# no userinfo tricks
if '@' in (u.netloc.split('@')[0]) and ':' in unquote(u.netloc.split('@')[0]):
    # password already rejected above; extra colon guard
    pass
print(f"{host}|{port}|{dbname}|{unquote(u.username)}|{sslmode}|{sslrootcert}")
sys.exit(0)
PY
}


clone_verification_url_is_safe() {
  local url="${1:-}" ref="${2:-}"
  clone_verification_parse_url "$url" "$ref" >/dev/null
}
