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

# Parses the URL from stdin so a caller-supplied password-bearing URL is
# never copied into the Python process argument list. Prints only validated,
# non-secret connection metadata.
clone_verification_parse_url() {
  local url="${1:-}" ref="${2:-}"
  printf '%s' "$url" | python3 -c '
import re
import sys
from urllib.parse import urlparse, parse_qs, unquote

url = sys.stdin.read()
ref = sys.argv[1]
if not url or any(ord(ch) < 32 or ord(ch) == 127 for ch in url):
    sys.exit(20)
try:
    u = urlparse(url)
    port = u.port or 5432
except Exception:
    sys.exit(20)
if u.scheme not in ("postgres", "postgresql"):
    sys.exit(10)
host = (u.hostname or "").lower()
if host != f"db.{ref}.supabase.co":
    sys.exit(12)
if "pooler" in host:
    sys.exit(13)
if not u.username or u.password is not None:
    sys.exit(14 if not u.username else 15)
username = unquote(u.username)
if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_.-]{0,62}", username):
    sys.exit(23)
if port != 5432:
    sys.exit(16)
dbname = (u.path or "/postgres").lstrip("/") or "postgres"
if dbname != "postgres":
    sys.exit(17)
query = parse_qs(u.query, keep_blank_values=True)
if any(len(values) != 1 for values in query.values()):
    sys.exit(18)
if set(key.lower() for key in query) != {"sslmode", "sslrootcert"}:
    sys.exit(21)
sslmode = (query.get("sslmode", [""])[0] or "").lower()
if sslmode != "verify-full":
    sys.exit(19)
sslrootcert = query.get("sslrootcert", [""])[0]
if not sslrootcert or not sslrootcert.startswith("/"):
    sys.exit(22)
if "|" in sslrootcert or any(ord(ch) < 32 or ord(ch) == 127 for ch in sslrootcert):
    sys.exit(24)
print(f"{host}|{port}|{dbname}|{username}|{sslmode}|{sslrootcert}")
' "$ref"
}


clone_verification_url_is_safe() {
  local url="${1:-}" ref="${2:-}"
  clone_verification_parse_url "$url" "$ref" >/dev/null
}
