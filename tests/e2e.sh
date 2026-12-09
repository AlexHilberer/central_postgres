#!/usr/bin/env bash
# End-to-end test against real Docker, in an isolated compose project with its own volume and secrets.
source "$(dirname "$0")/lib.sh"
cd "$REPO_ROOT"
# Inside the repo because the Docker daemon may not see /tmp.
SANDBOX="$(mktemp -d "$REPO_ROOT/.e2e.XXXXXX")"
source scripts/lib.sh

export COMPOSE_PROJECT_NAME=central_postgres_e2e POSTGRES_NETWORK=central_postgres_e2e POSTGRES_PORT=0
export POSTGRES_USER=postgres POSTGRES_DB=central
export BACKUP_DIR="$SANDBOX/backups" SECRETS_DIR="$SANDBOX/secrets" SCHEMAS_DIR="$SANDBOX/schemas"
trap 'docker compose down -v >/dev/null 2>&1; rm -rf "$SANDBOX"' EXIT

mkdir "$SECRETS_DIR"
cp -r tests/fixtures/schemas "$SCHEMAS_DIR"
for name in postgres demo other; do generate_secret "$SECRETS_DIR/$name.password"; done
demo_password="$(cat "$SECRETS_DIR/demo.password")"

sql() { docker compose exec -T db psql -U postgres -d central -tA -c "$1"; }
apply() { docker compose run --rm -T schemas; }
# Connects over the docker network, where password authentication is enforced.
as_role() {
  docker compose run --rm -T --no-deps -e PGPASSWORD="$2" --entrypoint psql schemas \
    -h db -U "$1" -d central -tA -c "$3"
}

echo "end to end"
docker compose up -d --build --wait db >/dev/null 2>&1 || { fail "db starts"; finish; }
apply >/dev/null 2>&1 && apply >/dev/null 2>&1 && pass "apply succeeds twice" || fail "apply succeeds twice"

assert_eq "$(sql "select count(*) from pg_extension where extname in ('vector','timescaledb')")" 2 "extensions installed"
assert_eq "$(docker compose port db 5432 | cut -d: -f1)" 127.0.0.1 "port is bound to localhost only"
assert_eq "$(sql "select count(*) from demo.applied")" 1 "migration applied exactly once across two runs"
assert_eq "$(sql "select version from meta.schema_migrations")" 0001_log.sql "migration is recorded"
assert_eq "$(sql "select tableowner from pg_tables where tablename='items'")" demo "tables are owned by the project role"
assert_eq "$(sql "select count(*) from pg_roles where rolname in ('demo','other')")" 2 "folder name does not decide the role name"

assert_eq "$(as_role demo "$demo_password" "select current_user")" demo "project role logs in with its password"
assert_fails "wrong password is rejected" as_role demo wrong "select 1"
as_role demo "$demo_password" "insert into items(name, embedding) values ('a','[1,2,3]'), ('b','[9,9,9]')" >/dev/null
as_role demo "$demo_password" "insert into metrics values (now(), 1)" >/dev/null && pass "role can use its hypertable" || fail "role can use its hypertable"
assert_eq "$(as_role demo "$demo_password" "select name from items order by embedding <-> '[1,2,3]' limit 1")" a "role can run vector search"
as_role demo "$demo_password" "create table extra (i int)" >/dev/null && pass "role can create tables in its schema" || fail "role can create tables in its schema"
assert_fails "role cannot create tables in public" as_role demo "$demo_password" "create table public.nope (i int)"
assert_fails "role cannot read another schema" as_role demo "$demo_password" "select * from other.secrets"
assert_fails "role cannot read migration bookkeeping" as_role demo "$demo_password" "select * from meta.schema_migrations"

echo "-- tampered" >> "$SCHEMAS_DIR/demo/migrations/0001_log.sql"
apply >/dev/null 2>&1 && fail "edited migration is rejected" || pass "edited migration is rejected"
cp tests/fixtures/schemas/demo/migrations/0001_log.sql "$SCHEMAS_DIR/demo/migrations/0001_log.sql"
echo "INSERT INTO demo.applied VALUES ('0002');" > "$SCHEMAS_DIR/demo/migrations/0002_more.sql"
apply >/dev/null 2>&1
assert_eq "$(sql "select count(*) from demo.applied")" 2 "new migration is applied on the next run"

scripts/backup.sh >/dev/null 2>&1
assert_file "$BACKUP_DIR/latest.dump" "backup written"

sql "create schema unlisted" >/dev/null
sql "drop table demo.items" >/dev/null
sql "drop table demo.metrics" >/dev/null
scripts/restore.sh --yes >/dev/null 2>&1 && pass "restore succeeds" || fail "restore succeeds"
assert_eq "$(sql "select count(*) from demo.items")" 2 "items restored"
assert_eq "$(sql "select count(*) from demo.metrics")" 1 "hypertable data restored"
assert_eq "$(sql "select tableowner from pg_tables where tablename='items'")" demo "ownership is intact after restore"
assert_eq "$(sql "select count(*) from pg_namespace where nspname='unlisted'")" 1 "undeclared schema survived restore"
assert_eq "$(sql "select count(*) from demo.applied")" 2 "restore does not re-run migrations"

finish
