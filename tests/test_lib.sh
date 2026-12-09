#!/usr/bin/env bash
# Unit test for scripts/lib.sh.
source "$(dirname "$0")/lib.sh"
make_sandbox
source "$REPO_ROOT/scripts/lib.sh"

echo "lib.sh"
cd "$SANDBOX"
(unset POSTGRES_USER POSTGRES_DB; load_env; echo "$POSTGRES_USER $POSTGRES_DB") > out
assert_eq "$(cat out)" "postgres central" "missing .env gives defaults"

printf '# comment\nLIB_A=one\nLIB_B=two=2\nnot a pair\n' > .env
export LIB_A=preset
load_env
assert_eq "$LIB_A" "preset" "does not override variables that are already set"
assert_eq "$LIB_B" "two=2" "loads new variables and keeps '=' in values"

validate_identifier demo && pass "accepts a plain name" || fail "accepts a plain name"
validate_identifier a_b_9 && pass "accepts digits and underscores" || fail "accepts digits and underscores"
for bad in "" Demo 1demo my-project "a b" 'a"b' "$(printf 'a%.0s' {1..64})"; do
  validate_identifier "$bad" && fail "rejects '$bad'" || pass "rejects '$bad'"
done

generate_secret "$SANDBOX/secret"
assert_eq "$(stat -c %a "$SANDBOX/secret")" 600 "secret is owner-only"
assert_eq "$(wc -c < "$SANDBOX/secret" | tr -d ' ')" 48 "secret has 48 characters"
first="$(cat "$SANDBOX/secret")"
assert_fails "does not overwrite an existing secret" generate_secret "$SANDBOX/secret"
assert_eq "$(cat "$SANDBOX/secret")" "$first" "existing secret is unchanged"
generate_secret "$SANDBOX/secret2"
[[ "$(cat "$SANDBOX/secret2")" != "$first" ]] && pass "secrets differ" || fail "secrets differ"

finish
