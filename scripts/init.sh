#!/usr/bin/env bash
# Creates .env and the superuser secret if they do not exist yet.
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/lib.sh

env_file="${ENV_FILE:-.env}"
secrets_dir="${SECRETS_DIR:-secrets}"

[[ -f "$env_file" ]] || { cp .env.example "$env_file"; echo "created $env_file"; }
mkdir -p "$secrets_dir"
chmod 700 "$secrets_dir"
if [[ ! -e "$secrets_dir/postgres.password" ]]; then
  generate_secret "$secrets_dir/postgres.password"
  echo "created $secrets_dir/postgres.password"
fi
