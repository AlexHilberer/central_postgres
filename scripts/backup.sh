#!/usr/bin/env bash
# Writes a timestamped dump, points latest.dump at it and keeps only the newest BACKUP_KEEP dumps.
set -euo pipefail
export LC_ALL=C

cd "$(dirname "$0")/.."
source scripts/lib.sh
load_env

backup_dir="${BACKUP_DIR:-backups}"
keep="${BACKUP_KEEP:-7}"
[[ "$keep" =~ ^[1-9][0-9]*$ ]] || die "BACKUP_KEEP must be a positive integer: $keep"
name="${BACKUP_TIMESTAMP:-$(date +%Y%m%d-%H%M%S)}.dump"

# A missing disk must not make the backup land on the SD card.
[[ -z "${BACKUP_REQUIRE_FILE:-}" || -e "$BACKUP_REQUIRE_FILE" ]] || die "$BACKUP_REQUIRE_FILE is missing, the backup disk is not mounted"

mkdir -p "$backup_dir"
chmod 700 "$backup_dir"
trap 'find "$backup_dir" -maxdepth 1 -type f -name "*.tmp" -delete' EXIT

attempts="${BACKUP_ATTEMPTS:-10}"
pause="${BACKUP_RETRY_SECONDS:-60}"
[[ "$attempts" =~ ^[1-9][0-9]*$ ]] || die "BACKUP_ATTEMPTS must be a positive integer: $attempts"
[[ "$pause" =~ ^[0-9]+$ ]] || die "BACKUP_RETRY_SECONDS must be a number: $pause"

# The database may be restarting after a crash, so a failed dump is tried again after a pause.
for ((attempt = 1; attempt <= attempts; attempt++)); do
  if ( umask 077; docker compose exec -T db pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc > "$backup_dir/$name.tmp" ) \
      && [[ -s "$backup_dir/$name.tmp" ]]; then
    break
  fi
  [[ "$attempt" -lt "$attempts" ]] || die "backup failed $attempts times, keeping previous ones"
  echo "backup attempt $attempt of $attempts failed, trying again in ${pause}s" >&2
  sleep "$pause"
done
mv "$backup_dir/$name.tmp" "$backup_dir/$name"
ln -sfn "$name" "$backup_dir/latest.dump"

find "$backup_dir" -maxdepth 1 -type f -name '[0-9]*.dump' | sort -r | tail -n +"$((keep + 1))" \
  | while IFS= read -r old; do unlink "$old"; done
echo "backup written to $backup_dir/$name"
