#!/usr/bin/env bash
# Dumps the whole database and the roles into the backup dir, overwriting the previous backup.
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/lib.sh
load_env

backup_dir="${BACKUP_DIR:-backups}"
mkdir -p "$backup_dir"
trap 'rm -f "$backup_dir/latest.dump.tmp" "$backup_dir/globals.sql.tmp"' EXIT

docker compose exec -T db pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc > "$backup_dir/latest.dump.tmp"
docker compose exec -T db pg_dumpall -U "$POSTGRES_USER" --globals-only > "$backup_dir/globals.sql.tmp"

[[ -s "$backup_dir/latest.dump.tmp" ]] || { echo "backup is empty, keeping previous one" >&2; exit 1; }
mv "$backup_dir/latest.dump.tmp" "$backup_dir/latest.dump"
mv "$backup_dir/globals.sql.tmp" "$backup_dir/globals.sql"
echo "backup written to $backup_dir/latest.dump"
