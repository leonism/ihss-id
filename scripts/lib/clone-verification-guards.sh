#!/usr/bin/env bash
# Pure safety predicates for clone-verification runner. No side effects.

clone_verification_opt_in_is_valid() { [[ "${1:-}" == "1" ]]; }

clone_verification_expected_ref_is_valid() {
  local ref="${1:-}"
  [[ "$ref" =~ ^[a-z]{20}$ ]] # supabase project refs are lowercase letters in practice; reject ambiguous
}

clone_verification_ref_is_not_production() {
  [[ "${1:-}" != "uitozuuuvypkqdnslsij" ]]
}

clone_verification_host_matches_ref() {
  local host="${1:-}" ref="${2:-}"
  [[ "$host" == "db.${ref}.supabase.co" ]]
}

clone_verification_host_is_supported_direct() {
  # Only direct db.<ref>.supabase.co. Reject pooler/ambiguous hosts.
  local host="${1:-}"
  [[ "$host" =~ ^db\.[a-z]{20}\.supabase\.co$ ]]
}

clone_verification_url_is_safe() {
  local url="${1:-}" ref="${2:-}"
  python3 - "$url" "$ref" <<'PY'
import sys
from urllib.parse import urlparse, parse_qs
url, ref = sys.argv[1], sys.argv[2]
u = urlparse(url)
if u.scheme not in ('postgres','postgresql'):
    sys.exit(10)
host=(u.hostname or '').lower()
if host != f'db.{ref}.supabase.co':
    sys.exit(11)
if not u.username:
    sys.exit(12)
# reject pooler-like usernames/hosts hints
if 'pooler' in host or host.endswith('.pooler.supabase.com'):
    sys.exit(13)
db=(u.path or '')
if db not in ('/postgres',''):
    sys.exit(14)
qs=parse_qs(u.query)
sslmode=(qs.get('sslmode',[''])[-1] or '').lower()
# require encrypted; verify-full preferred. accept verify-full/verify-ca/require? spec says encrypted and verify server identity.
if sslmode not in ('verify-full','verify-ca'):
    sys.exit(15)
if sslmode == 'verify-full':
    sslhost=(qs.get('sslhost',[''])[-1] or '').lower()
    if sslhost != host:
        sys.exit(16)
sys.exit(0)
PY
}

clone_verification_mode_is_valid() {
  case "${1:-}" in baseline|remediated) return 0 ;; *) return 1 ;; esac
}

clone_verification_no_generic_db_env() {
  [[ -z "${DATABASE_URL:-}" && -z "${SUPABASE_DB_URL:-}" && -z "${POSTGRES_URL:-}" && -z "${PGHOST:-}" && -z "${PGPASSWORD:-}" ]]
}
