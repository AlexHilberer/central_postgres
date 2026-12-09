#!/usr/bin/env bash
# Unit test for scripts/migrate.sh with a stubbed psql.
source "$(dirname "$0")/lib.sh"
make_sandbox

cat > "$STUBS/psql" <<'STUB'
#!/usr/bin/env bash
echo "psql $*" >> "$PSQL_LOG"
if [[ "$*" == *"-f -"* ]]; then
  query="$(cat)"
  if [[ "$query" == *"SELECT checksum"* && "$*" =~ version=([^\ ]+) ]]; then
    cat "$APPLIED_DIR/${BASH_REMATCH[1]}" 2>/dev/null || true
  fi
fi
[[ -z "${PSQL_FAIL_ON:-}" || "$*" != *"$PSQL_FAIL_ON"* ]]
STUB
chmod +x "$STUBS/psql"
export PATH="$STUBS:$PATH" PSQL_LOG="$SANDBOX/psql.log" APPLIED_DIR="$SANDBOX/applied"
script="$REPO_ROOT/scripts/migrate.sh"

project="$SANDBOX/project"
mkdir -p "$project/migrations" "$APPLIED_DIR"
echo "create table a();" > "$project/migrations/0001_a.sql"
echo "create table b();" > "$project/migrations/0002_b.sql"
echo "ignored" > "$project/migrations/notes.txt"
sum() { sha256sum "$1" | cut -d' ' -f1; }
migrated() { grep -o '[0-9]*_[a-z]*\.sql' "$PSQL_LOG" | grep -v record | awk '!s[$0]++' | tr '\n' ' '; }

echo "migrate.sh"
: > "$PSQL_LOG"
"$script" "$project" demo >/dev/null
assert_eq "$(grep -c 'migrations/0001_a.sql' "$PSQL_LOG")" 1 "applies the first migration"
assert_eq "$(grep -c 'migrations/0002_b.sql' "$PSQL_LOG")" 1 "applies the second migration"
assert_eq "$(grep -n 'migrations/000[12]' "$PSQL_LOG" | cut -d: -f1 | tr '\n' ' ' | awk '{print ($1 < $2)}')" 1 "applies in sorted order"
assert_contains "$(cat "$PSQL_LOG")" 'SET ROLE "demo"' "migrations run as the project role"
assert_contains "$(cat "$PSQL_LOG")" "record_migration.sql" "each migration is recorded in the same run"
assert_contains "$(cat "$PSQL_LOG")" "-v checksum=$(sum "$project/migrations/0001_a.sql")" "records the file checksum"
assert_eq "$(grep -c 'notes.txt' "$PSQL_LOG")" 0 "ignores non-sql files"

sum "$project/migrations/0001_a.sql" > "$APPLIED_DIR/0001_a.sql"
: > "$PSQL_LOG"
"$script" "$project" demo >/dev/null
assert_eq "$(grep -c 'migrations/0001_a.sql' "$PSQL_LOG")" 0 "skips applied migrations"
assert_eq "$(grep -c 'migrations/0002_b.sql' "$PSQL_LOG")" 1 "still applies new ones"

echo "changed" > "$APPLIED_DIR/0001_a.sql"
assert_fails "fails when an applied migration was edited" "$script" "$project" demo

sum "$project/migrations/0001_a.sql" > "$APPLIED_DIR/0001_a.sql"
: > "$PSQL_LOG"
PSQL_FAIL_ON="migrations/0002_b.sql" assert_fails "fails when a migration fails" "$script" "$project" demo

mkdir "$SANDBOX/bare"
: > "$PSQL_LOG"
"$script" "$SANDBOX/bare" demo >/dev/null
assert_eq "$(wc -c < "$PSQL_LOG" | tr -d ' ')" 0 "project without migrations is a no-op"

assert_fails "rejects an invalid schema name" "$script" "$project" 'bad"name'
assert_fails "fails without arguments" "$script"

finish
