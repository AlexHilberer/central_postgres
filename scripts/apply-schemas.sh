#!/usr/bin/env bash
# Applies top-level SQL as superuser, then each project folder as its own role.
set -euo pipefail
export LC_ALL=C

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/lib.sh"

root="${1:?usage: apply-schemas.sh <schemas-dir>}"
secrets_dir="${SECRETS_DIR:-secrets}"
[[ -d "$root" ]] || die "not a directory: $root"

if [[ -z "${PGPASSWORD:-}" && -n "${PGPASSWORD_FILE:-}" ]]; then
  PGPASSWORD="$(<"$PGPASSWORD_FILE")"
  export PGPASSWORD
fi

psql_quiet() { psql -v ON_ERROR_STOP=1 -q "$@"; }

# Validates every project before anything is applied.
folders=(); schemas=(); declare -A seen=()
while IFS= read -r -d '' dir; do
  folder="${dir##*/}"
  [[ "$folder" != .* ]] || continue
  line="$(grep -E '^SCHEMA=' "$dir/project.env" 2>/dev/null | tail -n 1 || true)"
  schema="${line#SCHEMA=}"
  schema="${schema:-$folder}"
  validate_identifier "$schema" \
    || die "project '$folder': invalid schema name '$schema' (set SCHEMA=<name> in project.env)"
  [[ -z "${seen[$schema]:-}" ]] \
    || die "schema '$schema' is used by both '${seen[$schema]}' and '$folder'"
  [[ -s "$secrets_dir/$schema.password" ]] \
    || die "project '$folder': missing secret $secrets_dir/$schema.password"
  seen[$schema]="$folder"
  folders+=("$folder"); schemas+=("$schema")
done < <(find "$root" -mindepth 1 -maxdepth 1 -type d -print0 | sort -z)

while IFS= read -r -d '' file; do
  echo "applying ${file#"$root"/}"
  psql_quiet --single-transaction -f "$file"
done < <(find "$root" -maxdepth 1 -type f -name '*.sql' -print0 | sort -z)

for i in "${!folders[@]}"; do
  folder="${folders[$i]}"; schema="${schemas[$i]}"; dir="$root/$folder"
  echo "project $folder (schema $schema)"
  PROJECT_PASSWORD="$(<"$secrets_dir/$schema.password")" \
    psql_quiet -v schema="$schema" -f "$script_dir/sql/bootstrap_project.sql"
  while IFS= read -r -d '' file; do
    echo "applying $folder/${file#"$dir"/}"
    psql_quiet --single-transaction -c "SET ROLE \"$schema\"" \
      -c "SET search_path = \"$schema\", public" -f "$file"
  done < <(find "$dir" -type f -name '*.sql' -not -path "$dir/migrations/*" -print0 | sort -z)
  "$script_dir/migrate.sh" "$dir" "$schema"
done
