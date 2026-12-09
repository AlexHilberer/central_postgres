#!/usr/bin/env bash
# Unit test for load_env in scripts/lib.sh.
source "$(dirname "$0")/lib.sh"
make_sandbox
source "$REPO_ROOT/scripts/lib.sh"

echo "lib.sh"
cd "$SANDBOX"
load_env
pass "missing .env is not an error"

printf '# comment\nLIB_A=one\nLIB_B=two=2\nnot a pair\n' > .env
export LIB_A=preset
load_env
assert_eq "$LIB_A" "preset" "does not override variables that are already set"
assert_eq "$LIB_B" "two=2" "loads new variables and keeps '=' in values"

finish
