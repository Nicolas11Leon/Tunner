#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
NEXT_SEMVER="$SCRIPT_DIR/../next_semver.sh"

assert_version() {
  local expected="$1"
  local actual
  actual="$("$NEXT_SEMVER" "$2" "$3")"
  if [[ "$actual" != "$expected" ]]; then
    echo "Expected $2 + $3 => $expected, got $actual" >&2
    exit 1
  fi
}

assert_invalid() {
  if "$NEXT_SEMVER" "$1" "$2" >/dev/null 2>&1; then
    echo "Expected invalid inputs to fail: $1 $2" >&2
    exit 1
  fi
}

assert_version v0.0.1 none patch
assert_version v0.1.0 none minor
assert_version v1.0.0 none major
assert_version v1.2.4 v1.2.3 patch
assert_version v1.3.0 v1.2.3 minor
assert_version v2.0.0 v1.2.3 major
assert_invalid v1.2 vminor
assert_invalid v01.2.3 patch
assert_invalid v1.2.3 preview

echo "SemVer bump checks passed."
