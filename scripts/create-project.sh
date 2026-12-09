#!/usr/bin/env bash
# Creates a project folder in schemas/ and a password secret for its role.
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/lib.sh
load_env

folder="${1:?usage: create-project.sh <folder> [schema]}"
schema="${2:-$folder}"
schemas_dir="${SCHEMAS_DIR:-schemas}"
secrets_dir="${SECRETS_DIR:-secrets}"

[[ "$folder" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "invalid folder name: $folder"
validate_identifier "$schema" || die "invalid schema name '$schema' (pass a valid one as second argument)"
[[ ! -e "$schemas_dir/$folder" ]] || die "already exists: $schemas_dir/$folder"
[[ ! -e "$secrets_dir/$schema.password" ]] || die "schema '$schema' already has a secret"

mkdir -p "$schemas_dir/$folder/migrations" "$secrets_dir"
chmod 700 "$secrets_dir"
echo "SCHEMA=$schema" > "$schemas_dir/$folder/project.env"
generate_secret "$secrets_dir/$schema.password"

echo "created $schemas_dir/$folder (schema and role: $schema)"
echo "password: $secrets_dir/$schema.password"
echo "connect:  postgresql://$schema:<password>@localhost:${POSTGRES_PORT:-5432}/$POSTGRES_DB"
