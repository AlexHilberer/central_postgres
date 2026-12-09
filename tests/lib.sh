#!/usr/bin/env bash
# Minimal assertion helpers for the test files; each test file sources this.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
failures=0

pass() { echo "  ok: $1"; }
fail() { echo "  FAIL: $1" >&2; failures=$((failures + 1)); }

assert_eq() { [[ "$1" == "$2" ]] && pass "$3" || fail "$3 (got '$1', want '$2')"; }
assert_contains() { [[ "$1" == *"$2"* ]] && pass "$3" || fail "$3 (missing '$2' in '$1')"; }
assert_file() { [[ -s "$1" ]] && pass "$2" || fail "$2 (missing or empty: $1)"; }
assert_no_file() { [[ ! -e "$1" ]] && pass "$2" || fail "$2 (exists: $1)"; }

# Runs a command and asserts it exits non-zero.
assert_fails() {
  local description="$1"; shift
  if "$@" >/dev/null 2>&1; then fail "$description (expected failure)"; else pass "$description"; fi
}

# Creates a temp dir and a PATH stub dir; removed on exit.
make_sandbox() {
  SANDBOX="$(mktemp -d)"
  STUBS="$SANDBOX/stubs"
  mkdir -p "$STUBS"
  trap 'rm -rf "$SANDBOX"' EXIT
}

finish() {
  [[ "$failures" -eq 0 ]] || { echo "$failures failure(s)" >&2; exit 1; }
}
