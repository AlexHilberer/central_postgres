#!/usr/bin/env bash
# Unit test for scripts/apply-schemas.sh with a stubbed psql.
source "$(dirname "$0")/lib.sh"
make_sandbox

cat > "$STUBS/psql" <<'STUB'
#!/usr/bin/env bash
echo "psql PROJECT_PASSWORD=${PROJECT_PASSWORD:-} :: $*" >> "$PSQL_LOG"
[[ -z "${PSQL_FAIL_ON:-}" || "$*" != *"$PSQL_FAIL_ON"* ]]
STUB
chmod +x "$STUBS/psql"
export PATH="$STUBS:$PATH" PSQL_LOG="$SANDBOX/psql.log" PGPASSWORD=x
export SECRETS_DIR="$SANDBOX/secrets"
script="$REPO_ROOT/scripts/apply-schemas.sh"
mkdir "$SECRETS_DIR"

new_schemas() {
  schemas="$SANDBOX/schemas"; rm -rf "$schemas"; mkdir -p "$schemas"; : > "$PSQL_LOG"
}
applied_files() { grep -v 'record_migration' "$PSQL_LOG" | grep -o "$schemas/[^ ]*\.sql" | sed "s|$schemas/||" | tr '\n' ' '; }

echo "apply-schemas.sh"
new_schemas
mkdir -p "$schemas/b_project/nested" "$schemas/a_project/migrations"
touch "$schemas/00_first.sql" "$schemas/b_project/nested/deep.sql" "$schemas/a_project/one.sql" \
  "$schemas/a_project/migrations/0001_m.sql" "$schemas/notes.txt"
echo "pw-a" > "$SECRETS_DIR/a_project.password"; echo "pw-b" > "$SECRETS_DIR/b_project.password"

"$script" "$schemas" >/dev/null
assert_eq "$(applied_files)" "00_first.sql a_project/one.sql b_project/nested/deep.sql " "top-level first, then projects, nested, sorted"
log="$(cat "$PSQL_LOG")"
assert_contains "$log" "ON_ERROR_STOP=1" "psql runs with ON_ERROR_STOP"
assert_contains "$log" 'SET ROLE "a_project"' "project files run as the project role"
assert_contains "$log" 'SET search_path = "b_project", public' "search_path is the project schema"
assert_eq "$(grep -c "00_first.sql" "$PSQL_LOG")" 1 "top-level file is applied once"
assert_eq "$(grep '00_first.sql' "$PSQL_LOG" | grep -c 'SET ROLE')" 0 "top-level files run as superuser"
assert_eq "$(grep 'migrations/0001_m.sql' "$PSQL_LOG" | grep -vc 'record_migration')" 0 "migrations go through migrate.sh"
assert_eq "$(grep -c 'migrations/0001_m.sql' "$PSQL_LOG")" 1 "project migrations are applied"
assert_eq "$(grep -c 'notes.txt' "$PSQL_LOG")" 0 "ignores non-sql files"
assert_contains "$log" "PROJECT_PASSWORD=pw-a :: -v ON_ERROR_STOP=1 -q -v schema=a_project" "bootstrap gets the password via env"
assert_eq "$(grep -c 'pw-a' "$PSQL_LOG")" 1 "password never appears in arguments"

new_schemas
mkdir "$schemas/long-folder-name"
echo "SCHEMA=short" > "$schemas/long-folder-name/project.env"; touch "$schemas/long-folder-name/t.sql"
echo "pw-short" > "$SECRETS_DIR/short.password"
"$script" "$schemas" >/dev/null
assert_contains "$(cat "$PSQL_LOG")" 'SET ROLE "short"' "project.env overrides the schema name"
assert_contains "$(cat "$PSQL_LOG")" "PROJECT_PASSWORD=pw-short" "secret is named after the schema"

new_schemas
mkdir "$schemas/long-folder-name"
assert_fails "folder name that is no identifier needs project.env" "$script" "$schemas"
assert_eq "$(wc -c < "$PSQL_LOG" | tr -d ' ')" 0 "nothing is applied when validation fails"

new_schemas
mkdir "$schemas/a" "$schemas/b"; echo SCHEMA=same > "$schemas/a/project.env"; echo SCHEMA=same > "$schemas/b/project.env"
echo pw > "$SECRETS_DIR/same.password"
assert_fails "duplicate schema names fail" "$script" "$schemas"

new_schemas
mkdir "$schemas/nosecret"
assert_fails "missing secret fails" "$script" "$schemas"

new_schemas
mkdir "$schemas/a_project" "$schemas/b_project"; touch "$schemas/a_project/one.sql" "$schemas/b_project/two.sql"
PSQL_FAIL_ON="a_project/one.sql" assert_fails "stops when a file fails" "$script" "$schemas"
assert_eq "$(grep -c 'two.sql' "$PSQL_LOG")" 0 "later projects are not applied after a failure"

assert_fails "fails without an argument" "$script"
assert_fails "fails for a missing directory" "$script" "$SANDBOX/nope"

new_schemas
"$script" "$schemas" >/dev/null
assert_eq "$(wc -c < "$PSQL_LOG" | tr -d ' ')" 0 "empty directory is a no-op"

finish
