# central_postgres

One central PostgreSQL for all your projects, run in Docker.

- Built on the official `postgres:18` image, with pgvector and TimescaleDB installed on top.
- Schemas and tables are declared as SQL files in `schemas/` and applied on every start.
- Backup and restore are plain shell scripts. The latest backup lives in `backups/` so it can be committed.

## Quick start

```bash
cp .env.example .env        # then edit the password and, if 5432 is taken, POSTGRES_PORT
docker compose up -d --build
```

Connect with any client:

```bash
psql "postgresql://postgres:<password>@localhost:5432/central"
```

## Layout

| Path | Purpose |
|------|---------|
| `Dockerfile` | Postgres base image plus extensions |
| `docker-compose.yml` | `db` (the database) and `schemas` (one-shot job that applies `schemas/`) |
| `.env.example` | Settings template; copy to `.env` (git-ignored) |
| `schemas/` | Declarative SQL, applied on every `docker compose up` |
| `scripts/apply-schemas.sh` | Applies all SQL files in a folder |
| `scripts/backup.sh` | Writes `backups/latest.dump` and `backups/globals.sql` |
| `scripts/restore.sh` | Restores `backups/latest.dump` |
| `scripts/test.sh` | Runs all tests |
| `scripts/lib.sh` | Shared helper (loads `.env`) |
| `tests/` | Unit tests (stubbed) and the Docker end-to-end test |
| `backups/` | The latest backup |

## Declaring schemas and tables

Put `.sql` files anywhere under `schemas/`. Subfolders of any depth are fine, so you can group by project:

```
schemas/
  00_extensions.sql
  shop/
    orders.sql
  analytics/
    events/
      page_views.sql
```

Rules:

- Files must be idempotent. Use `CREATE SCHEMA IF NOT EXISTS`, `CREATE TABLE IF NOT EXISTS`, and so on.
- Files are applied in sorted path order. Prefix names with numbers (`00_`, `10_`) when order matters.
- Each file runs in its own transaction and stops the run on the first error.
- This is additive. Removing a file or a column from SQL does not drop anything from the database.

Apply changes to a running database:

```bash
docker compose run --rm schemas
```

Examples are in `schemas/demo/` (a vector column and a TimescaleDB hypertable).

## Backup

```bash
scripts/backup.sh
```

This dumps the whole database, including schemas that are not declared in `schemas/`, in compressed custom format. Roles are saved to `backups/globals.sql`. Each run overwrites the previous backup. Commit `backups/` yourself when you want it tracked.

To run it on a schedule, use cron on the host:

```
0 3 * * * /path/to/central_postgres/scripts/backup.sh
```

## Restore

```bash
scripts/restore.sh          # asks you to type the database name
scripts/restore.sh --yes    # no prompt
```

Restore replaces the objects that are in the dump and then re-applies `schemas/`. Schemas that exist in the database but not in the dump are left alone. To restore roles on a fresh instance, run `backups/globals.sql` with `psql` first.

## Adding extensions

Add the package to the `apt-get install` line in the `Dockerfile` (for example `postgresql-${PG_MAJOR}-postgis-3`), add `CREATE EXTENSION IF NOT EXISTS ...;` to `schemas/00_extensions.sql`, then rebuild:

```bash
docker compose up -d --build
```

Extensions that need `shared_preload_libraries` must also be added to the `command` of the `db` service in `docker-compose.yml`.

## Tests

```bash
scripts/test.sh         # unit tests plus the Docker end-to-end test
scripts/test.sh unit    # unit tests only, no Docker needed
```

The unit tests stub `docker` and `psql`. The end-to-end test starts its own isolated compose project with a temporary volume and removes it afterwards, so it never touches your real database or `backups/`.

## Common commands

| Task | Command |
|------|---------|
| Start | `docker compose up -d --build` |
| Stop | `docker compose down` |
| Logs | `docker compose logs -f db` |
| Open psql | `docker compose exec db psql -U postgres -d central` |
| Apply schemas | `docker compose run --rm schemas` |
| Backup | `scripts/backup.sh` |
| Restore | `scripts/restore.sh` |
| Test | `scripts/test.sh` |

`docker compose down -v` deletes the data volume. Make a backup first.
