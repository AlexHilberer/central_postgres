#!/usr/bin/env bash
# Applies the unapplied migrations/*.sql of one project in order, each in its own transaction.
set -euo pipefail
export LC_ALL=C

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/lib.sh"

project_dir="${1:?usage: migrate.sh <project-dir> <schema>}"
schema="${2:?usage: migrate.sh <project-dir> <schema>}"
validate_identifier "$schema" || die "invalid schema name: $schema"

migrations_dir="$project_dir/migrations"
[[ -d "$migrations_dir" ]] || exit 0

psql_quiet() { psql -v ON_ERROR_STOP=1 -q "$@"; }

psql_quiet -c "CREATE SCHEMA IF NOT EXISTS meta; CREATE TABLE IF NOT EXISTS meta.schema_migrations (
  schema_name text NOT NULL, version text NOT NULL, checksum text NOT NULL,
  applied_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY (schema_name, version))"

while IFS= read -r -d '' file; do
  version="${file##*/}"
  checksum="$(sha256sum "$file")"; checksum="${checksum%% *}"
  recorded="$(psql_quiet -tA -v schema="$schema" -v version="$version" -f - \
    <<< "SELECT checksum FROM meta.schema_migrations WHERE schema_name = :'schema' AND version = :'version';")"
  if [[ -n "$recorded" ]]; then
    [[ "$recorded" == "$checksum" ]] || die "migration $version of $schema changed after it was applied"
    continue
  fi
  echo "migrating $schema: $version"
  psql_quiet --single-transaction -v schema="$schema" -v version="$version" -v checksum="$checksum" \
    -c "SET ROLE \"$schema\"" -c "SET search_path = \"$schema\", public" \
    -f "$file" -f "$script_dir/sql/record_migration.sql"
done < <(find "$migrations_dir" -maxdepth 1 -type f -name '*.sql' -print0 | sort -z)
