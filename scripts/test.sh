#!/usr/bin/env bash
# Runs the unit tests, plus the Docker end-to-end test unless "unit" is passed.
set -uo pipefail

cd "$(dirname "$0")/../tests"
files=(test_*.sh)
[[ "${1:-}" == "unit" ]] || files+=(e2e.sh)

failed=0
for file in "${files[@]}"; do
  bash "$file" || failed=1
done

[[ "$failed" -eq 0 ]] && echo "ALL TESTS PASSED" || { echo "TESTS FAILED" >&2; exit 1; }
