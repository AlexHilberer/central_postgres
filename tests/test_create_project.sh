#!/usr/bin/env bash
# Unit test for scripts/init.sh and scripts/create-project.sh.
source "$(dirname "$0")/lib.sh"
make_sandbox
export SCHEMAS_DIR="$SANDBOX/schemas" SECRETS_DIR="$SANDBOX/secrets" ENV_FILE="$SANDBOX/env"
mkdir "$SCHEMAS_DIR"
create="$REPO_ROOT/scripts/create-project.sh"
init="$REPO_ROOT/scripts/init.sh"

echo "init.sh"
"$init" >/dev/null
assert_file "$ENV_FILE" "creates the env file"
assert_file "$SECRETS_DIR/postgres.password" "creates the superuser secret"
assert_eq "$(stat -c %a "$SECRETS_DIR/postgres.password")" 600 "superuser secret is owner-only"
assert_eq "$(stat -c %a "$SECRETS_DIR")" 700 "secrets dir is owner-only"
secret="$(cat "$SECRETS_DIR/postgres.password")"
echo "POSTGRES_DB=kept" > "$ENV_FILE"
"$init" >/dev/null
assert_eq "$(cat "$SECRETS_DIR/postgres.password")" "$secret" "second run keeps the secret"
assert_eq "$(cat "$ENV_FILE")" "POSTGRES_DB=kept" "second run keeps the env file"

echo "create-project.sh"
"$create" shop >/dev/null
assert_eq "$(cat "$SCHEMAS_DIR/shop/project.env")" "SCHEMA=shop" "writes project.env"
[[ -d "$SCHEMAS_DIR/shop/migrations" ]] && pass "creates migrations folder" || fail "creates migrations folder"
assert_eq "$(stat -c %a "$SECRETS_DIR/shop.password")" 600 "role secret is owner-only"

"$create" very-long-project-name short >/dev/null
assert_eq "$(cat "$SCHEMAS_DIR/very-long-project-name/project.env")" "SCHEMA=short" "schema can differ from the folder"
assert_file "$SECRETS_DIR/short.password" "secret is named after the schema"

assert_fails "refuses an existing folder" "$create" shop
assert_fails "refuses an existing secret" "$create" other-folder short
assert_fails "refuses a folder that is no identifier without a schema" "$create" "Bad-Name"
assert_fails "refuses a bad schema name" "$create" good-folder 'Bad Schema'
assert_fails "refuses path traversal" "$create" ../escape escape
assert_fails "fails without arguments" "$create"
[[ ! -e "$SANDBOX/escape" ]] && pass "nothing created outside schemas dir" || fail "nothing created outside schemas dir"

finish
