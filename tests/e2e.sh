#!/usr/bin/env bash
# End-to-end test against real Docker, in an isolated compose project with its own volume.
source "$(dirname "$0")/lib.sh"
cd "$REPO_ROOT"
make_sandbox

export COMPOSE_PROJECT_NAME=central_postgres_e2e POSTGRES_PORT=0 BACKUP_DIR="$SANDBOX/backups"
source scripts/lib.sh
load_env
trap 'docker compose down -v >/dev/null 2>&1; rm -rf "$SANDBOX"' EXIT

sql() { docker compose exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tA -c "$1"; }

echo "end to end"
docker compose up -d --build --wait db >/dev/null 2>&1 || { fail "db starts"; finish; }
docker compose run --rm schemas >/dev/null 2>&1
docker compose run --rm schemas >/dev/null 2>&1 && pass "apply is idempotent" || fail "apply is idempotent"

assert_eq "$(sql "select count(*) from pg_extension where extname='vector'")" 1 "pgvector installed"
assert_eq "$(sql "select count(*) from pg_extension where extname='timescaledb'")" 1 "timescaledb installed"
assert_eq "$(sql "select count(*) from timescaledb_information.hypertables where hypertable_name='metrics'")" 1 "hypertable exists"
assert_eq "$(sql "select to_regclass('demo.items') is not null")" t "nested schema file applied"

sql "insert into demo.items(name, embedding) values ('a', '[1,2,3]'), ('b', '[9,9,9]')" >/dev/null
sql "insert into demo.metrics values (now(), 1)" >/dev/null
assert_eq "$(sql "select name from demo.items order by embedding <-> '[1,2,3]' limit 1")" a "vector search works"

scripts/backup.sh >/dev/null 2>&1
assert_file "$BACKUP_DIR/latest.dump" "backup written"
assert_file "$BACKUP_DIR/globals.sql" "globals written"

sql "create schema unlisted" >/dev/null
sql "drop table demo.items" >/dev/null
sql "drop table demo.metrics" >/dev/null
scripts/restore.sh --yes >/dev/null 2>&1
assert_eq "$(sql "select count(*) from demo.items")" 2 "items restored"
assert_eq "$(sql "select count(*) from demo.metrics")" 1 "hypertable data restored"
assert_eq "$(sql "select count(*) from pg_namespace where nspname='unlisted'")" 1 "undeclared schema survived restore"

finish
