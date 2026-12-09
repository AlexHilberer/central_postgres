#!/usr/bin/env bash
# Unit test for scripts/backup.sh with a stubbed docker.
source "$(dirname "$0")/lib.sh"
make_sandbox

cat > "$STUBS/docker" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$DOCKER_LOG"
[[ -z "${DOCKER_FAIL:-}" ]] || exit 1
case "$*" in
  *pg_dumpall*) echo "-- globals" ;;
  *pg_dump*) printf '%s' "${DUMP_CONTENT-DUMPDATA}" ;;
esac
STUB
chmod +x "$STUBS/docker"
export PATH="$STUBS:$PATH" DOCKER_LOG="$SANDBOX/docker.log"
export BACKUP_DIR="$SANDBOX/backups" POSTGRES_USER=u POSTGRES_DB=d
script="$REPO_ROOT/scripts/backup.sh"

echo "backup.sh"
"$script" >/dev/null
assert_eq "$(cat "$BACKUP_DIR/latest.dump")" "DUMPDATA" "writes latest.dump"
assert_eq "$(cat "$BACKUP_DIR/globals.sql")" "-- globals" "writes globals.sql"
assert_contains "$(cat "$DOCKER_LOG")" "pg_dump -U u -d d -Fc" "dumps the configured database in custom format"
assert_no_file "$BACKUP_DIR/latest.dump.tmp" "leaves no temp files"

DUMP_CONTENT="NEWER" "$script" >/dev/null
assert_eq "$(cat "$BACKUP_DIR/latest.dump")" "NEWER" "overwrites the previous backup"

DUMP_CONTENT="" assert_fails "fails on an empty dump" "$script"
assert_eq "$(cat "$BACKUP_DIR/latest.dump")" "NEWER" "keeps the previous backup after an empty dump"

DOCKER_FAIL=1 assert_fails "fails when docker fails" "$script"
assert_eq "$(cat "$BACKUP_DIR/latest.dump")" "NEWER" "keeps the previous backup after a docker failure"
assert_no_file "$BACKUP_DIR/latest.dump.tmp" "cleans temp files after a failure"

finish
