#!/usr/bin/env bash
# Unit test for scripts/restore.sh with a stubbed docker.
source "$(dirname "$0")/lib.sh"
make_sandbox

cat > "$STUBS/docker" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$DOCKER_LOG"
case "$*" in *pg_restore*) cat > "$RESTORE_STDIN" ;; esac
STUB
chmod +x "$STUBS/docker"
export PATH="$STUBS:$PATH" DOCKER_LOG="$SANDBOX/docker.log" RESTORE_STDIN="$SANDBOX/stdin"
export BACKUP_DIR="$SANDBOX/backups" POSTGRES_USER=u POSTGRES_DB=mydb
script="$REPO_ROOT/scripts/restore.sh"

echo "restore.sh"
assert_fails "fails when there is no dump" "$script" --yes

mkdir "$BACKUP_DIR"
: > "$BACKUP_DIR/latest.dump"
assert_fails "fails when the dump is empty" "$script" --yes

printf 'DUMPDATA' > "$BACKUP_DIR/latest.dump"
: > "$DOCKER_LOG"
"$script" --yes >/dev/null
assert_eq "$(cat "$RESTORE_STDIN")" "DUMPDATA" "pipes the dump into pg_restore"
assert_contains "$(cat "$DOCKER_LOG")" "--clean --if-exists --no-owner" "uses non-destructive clean flags"
assert_contains "$(cat "$DOCKER_LOG")" "run --rm schemas" "re-applies declarative schemas afterwards"

: > "$DOCKER_LOG"
assert_fails "aborts on a wrong confirmation" bash -c "echo wrong | '$script'"
assert_eq "$(wc -c < "$DOCKER_LOG" | tr -d ' ')" 0 "does not touch the database when aborted"

echo mydb | "$script" >/dev/null
assert_contains "$(cat "$DOCKER_LOG")" "pg_restore" "restores after typing the database name"

finish
