#!/usr/bin/env bash
# Applies every *.sql under the given directory (any depth) in sorted order.
set -euo pipefail

root="${1:?usage: apply-schemas.sh <schemas-dir>}"
[[ -d "$root" ]] || { echo "not a directory: $root" >&2; exit 1; }

while IFS= read -r -d '' file; do
  echo "applying ${file#"$root"/}"
  psql -v ON_ERROR_STOP=1 --single-transaction -q -f "$file"
done < <(find "$root" -type f -name '*.sql' -print0 | sort -z)
