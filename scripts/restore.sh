#!/usr/bin/env bash
# Restores latest.dump; schemas absent from the dump are left untouched.
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/lib.sh
load_env

dump="${BACKUP_DIR:-backups}/latest.dump"
[[ -s "$dump" ]] || die "missing or empty: $dump"

if [[ "${1:-}" != "--yes" ]]; then
  read -r -p "Restore $dump into '$POSTGRES_DB'? Type the database name to confirm: " answer
  [[ "$answer" == "$POSTGRES_DB" ]] || die "aborted"
fi

docker compose run --rm -T schemas
docker compose exec -T db pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --clean --if-exists < "$dump"
docker compose run --rm -T schemas
echo "restore complete"
