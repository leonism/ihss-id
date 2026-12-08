#!/usr/bin/env bash
# Pure safety predicates shared by the isolated legacy fixture runner and tests.
# These functions intentionally have no side effects and never access a database.

legacy_security_database_identity_is_valid() {
  [[ "${1:-}" == "ihss_legacy_security_test" ]]
}

legacy_security_postgres17_is_valid() {
  local version_num="${1:-}"
  [[ "$version_num" =~ ^[0-9]+$ ]] || return 1
  (( version_num / 10000 == 17 ))
}

legacy_security_database_is_empty() {
  [[ "${1:-}" == "t" ]]
}
