#!/usr/bin/env bash
# Pure safety predicates for clone-verification runner. No side effects.

clone_verification_opt_in_is_valid() {
  [[ "${1:-}" == "1" ]]
}

clone_verification_expected_ref_is_valid() {
  local ref="${1:-}"
  [[ "$ref" =~ ^[a-z0-9]{20}$ ]]
}

clone_verification_ref_is_not_production() {
  local ref="${1:-}"
  [[ "$ref" != "uitozuuuvypkqdnslsij" ]]
}

clone_verification_host_matches_ref() {
  local host="${1:-}" ref="${2:-}"
  [[ "$host" == "db.${ref}.supabase.co" ]]
}

clone_verification_url_is_safe() {
  # Accept only postgres/postgresql URL with exact expected host and no userinfo password printed.
  local url="${1:-}" ref="${2:-}"
  python3 - "$url" "$ref" <<'PY'
import sys
from urllib.parse import urlparse
url, ref = sys.argv[1], sys.argv[2]
u = urlparse(url)
if u.scheme not in ('postgres','postgresql'):
    sys.exit(1)
if (u.hostname or '').lower() != f'db.{ref}.supabase.co':
    sys.exit(2)
if not u.username:
    sys.exit(3)
if (u.path or '') not in ('/postgres',''):
    # allow /postgres only
    sys.exit(4)
# reject localhost/private/local socket hints
h=(u.hostname or '').lower()
if h in ('localhost','127.0.0.1','::1'):
    sys.exit(5)
print('ok')
PY
}

clone_verification_mode_is_valid() {
  case "${1:-}" in
    baseline|remediated) return 0 ;;
    *) return 1 ;;
  esac
}
