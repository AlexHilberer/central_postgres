#!/usr/bin/env bash
# Unit test for scripts/backup.sh with a stubbed docker.
source "$(dirname "$0")/lib.sh"
make_sandbox

cat > "$STUBS/docker" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$DOCKER_LOG"
[[ -z "${DOCKER_FAIL:-}" ]] || exit 1
if [[ -n "${DOCKER_FAIL_TIMES:-}" ]]; then
  count=$(cat "$DOCKER_COUNT" 2>/dev/null || echo 0)
  echo $((count + 1)) > "$DOCKER_COUNT"
  [[ "$count" -ge "$DOCKER_FAIL_TIMES" ]] || exit 1
fi
printf '%s' "${DUMP_CONTENT-DUMPDATA}"
STUB
chmod +x "$STUBS/docker"
export PATH="$STUBS:$PATH" DOCKER_LOG="$SANDBOX/docker.log"
export BACKUP_DIR="$SANDBOX/backups" POSTGRES_USER=u POSTGRES_DB=d BACKUP_RETRY_SECONDS=0 DOCKER_COUNT="$SANDBOX/docker.count"
script="$REPO_ROOT/scripts/backup.sh"

echo "backup.sh"
BACKUP_TIMESTAMP=20240101-000001 "$script" >/dev/null
assert_eq "$(cat "$BACKUP_DIR/20240101-000001.dump")" "DUMPDATA" "writes a timestamped dump"
assert_eq "$(readlink "$BACKUP_DIR/latest.dump")" "20240101-000001.dump" "latest.dump points at the newest dump"
assert_contains "$(cat "$DOCKER_LOG")" "pg_dump -U u -d d -Fc" "dumps the configured database in custom format"
assert_eq "$(stat -c %a "$BACKUP_DIR/20240101-000001.dump")" 600 "dump is owner-only"
assert_eq "$(ls "$BACKUP_DIR" | grep -c globals)" 0 "no roles file is written"
assert_eq "$(ls "$BACKUP_DIR" | grep -c tmp)" 0 "leaves no temp files"

for n in 2 3 4; do DUMP_CONTENT="D$n" BACKUP_TIMESTAMP="20240101-00000$n" BACKUP_KEEP=3 "$script" >/dev/null; done
assert_eq "$(ls "$BACKUP_DIR"/[0-9]*.dump | wc -l | tr -d ' ')" 3 "prunes to BACKUP_KEEP dumps"
assert_no_file "$BACKUP_DIR/20240101-000001.dump" "oldest dump is removed"
assert_eq "$(cat "$BACKUP_DIR/latest.dump")" "D4" "latest.dump reads the newest dump"

DUMP_CONTENT="" BACKUP_TIMESTAMP=20240101-000005 assert_fails "fails on an empty dump" "$script"
assert_eq "$(readlink "$BACKUP_DIR/latest.dump")" "20240101-000004.dump" "keeps latest after an empty dump"
assert_eq "$(ls "$BACKUP_DIR"/[0-9]*.dump | wc -l | tr -d ' ')" 3 "failed run does not prune"

DOCKER_FAIL=1 BACKUP_TIMESTAMP=20240101-000006 assert_fails "fails when docker fails" "$script"
assert_eq "$(readlink "$BACKUP_DIR/latest.dump")" "20240101-000004.dump" "keeps latest after a docker failure"
assert_eq "$(ls "$BACKUP_DIR" | grep -c tmp)" 0 "cleans temp files after a failure"

rm -f "$DOCKER_COUNT"
DOCKER_FAIL_TIMES=3 BACKUP_TIMESTAMP=20240101-000007 "$script" >/dev/null 2>&1
assert_eq "$(cat "$DOCKER_COUNT")" 4 "tries again after a failed dump until the database answers"
assert_eq "$(cat "$BACKUP_DIR/latest.dump")" "DUMPDATA" "writes the dump of the attempt that worked"
assert_eq "$(ls "$BACKUP_DIR" | grep -c tmp)" 0 "leaves no temp file after the retries"

DOCKER_FAIL=1 BACKUP_ATTEMPTS=3 BACKUP_TIMESTAMP=20240101-000008 "$script" >/dev/null 2>"$SANDBOX/err" || true
assert_eq "$(grep -c 'trying again' "$SANDBOX/err")" 2 "gives up after BACKUP_ATTEMPTS attempts"
BACKUP_ATTEMPTS=0 assert_fails "rejects BACKUP_ATTEMPTS=0" "$script"

BACKUP_REQUIRE_FILE="$SANDBOX/no-disk/.marker" BACKUP_TIMESTAMP=20240101-000009 assert_fails "refuses to write when the backup disk is missing" "$script"
assert_no_file "$BACKUP_DIR/20240101-000009.dump" "writes nothing without the disk"
mkdir -p "$SANDBOX/disk" && touch "$SANDBOX/disk/.marker"
BACKUP_REQUIRE_FILE="$SANDBOX/disk/.marker" BACKUP_TIMESTAMP=20240101-000010 "$script" >/dev/null
assert_file "$BACKUP_DIR/20240101-000010.dump" "writes the dump when the backup disk is there"

BACKUP_KEEP=0 assert_fails "rejects BACKUP_KEEP=0" "$script"
BACKUP_KEEP=abc assert_fails "rejects a non-numeric BACKUP_KEEP" "$script"

finish
