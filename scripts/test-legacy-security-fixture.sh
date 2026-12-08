#!/usr/bin/env bash
set -euo pipefail
# Runs legacy security regression against a DISPOSABLE local Postgres.
# Refuses hosted Supabase targets.

DBURL="${1:-${DATABASE_URL:-}}"
if [[ -z "$DBURL" ]]; then
  echo "usage: $0 <postgres://user@host:port/db>" >&2
  echo "Refuses supabase.co/supabase.com hosts." >&2
  exit 2
fi
if [[ "$DBURL" == *"supabase.co"* || "$DBURL" == *"supabase.com"* ]]; then
  echo "Refusing hosted Supabase target." >&2
  exit 3
fi

PSQL="${PSQL:-psql}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$PSQL" "$DBURL" -v ON_ERROR_STOP=1 -f "$ROOT/supabase/tests_legacy/legacy_security_regression.test.sql"
