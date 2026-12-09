#!/usr/bin/env bash
# Unit test for scripts/apply-schemas.sh with a stubbed psql.
source "$(dirname "$0")/lib.sh"
make_sandbox

cat > "$STUBS/psql" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$PSQL_LOG"
[[ -z "${PSQL_FAIL_ON:-}" || "$*" != *"$PSQL_FAIL_ON"* ]]
STUB
chmod +x "$STUBS/psql"
export PATH="$STUBS:$PATH" PSQL_LOG="$SANDBOX/psql.log"
script="$REPO_ROOT/scripts/apply-schemas.sh"

echo "apply-schemas.sh"
schemas="$SANDBOX/schemas"
mkdir -p "$schemas/b_project/nested" "$schemas/a_project"
touch "$schemas/00_first.sql" "$schemas/b_project/nested/deep.sql" "$schemas/a_project/one.sql" "$schemas/notes.txt"

"$script" "$schemas" >/dev/null
applied="$(grep -o '[^ ]*\.sql' "$PSQL_LOG" | sed "s|$schemas/||" | tr '\n' ' ')"
assert_eq "$applied" "00_first.sql a_project/one.sql b_project/nested/deep.sql " "applies nested files in sorted order"
assert_contains "$(cat "$PSQL_LOG")" "ON_ERROR_STOP=1" "psql runs with ON_ERROR_STOP"
assert_contains "$(cat "$PSQL_LOG")" "--single-transaction" "each file runs in one transaction"
assert_eq "$(grep -c 'notes.txt' "$PSQL_LOG")" 0 "ignores non-sql files"

: > "$PSQL_LOG"
PSQL_FAIL_ON="a_project" assert_fails "stops when a file fails" "$script" "$schemas"
assert_eq "$(grep -c 'deep.sql' "$PSQL_LOG")" 0 "later files are not applied after a failure"

assert_fails "fails without an argument" "$script"
assert_fails "fails for a missing directory" "$script" "$SANDBOX/nope"

empty="$SANDBOX/empty"; mkdir "$empty"
: > "$PSQL_LOG"
"$script" "$empty" >/dev/null
assert_eq "$(wc -c < "$PSQL_LOG" | tr -d ' ')" 0 "empty directory is a no-op"

finish
