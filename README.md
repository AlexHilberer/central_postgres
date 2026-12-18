# central_postgres

One central PostgreSQL for all projects of a single-host setup, run in Docker. Instead of one database container per application, every application gets its own schema and role in one shared database, so there is one instance to run, back up and restore.

- Official `postgres:18` image with pgvector and TimescaleDB installed on top.
- Every project gets its own schema and its own login role, with full rights on that schema only.
- Schemas and tables are declared as SQL files and applied on every start. Versioned migrations cover changes to existing tables.
- Backups are a shell script with rotation. Restore is a shell script.
- Secrets live in `secrets/` and are never committed.
- Shell tests (unit and an isolated Docker end-to-end test) cover the scripts.

## Quick start

```bash
scripts/init.sh                          # creates .env and secrets/postgres.password
scripts/create-project.sh shop           # creates schemas/shop/ and secrets/shop.password
docker compose up -d --build             # starts the db and applies everything in schemas/
```

Connect as a project role (password is in `secrets/<schema>.password`):

```bash
psql "postgresql://shop:$(cat secrets/shop.password)@localhost:5432/central"
```

If port 5432 is taken, set `POSTGRES_PORT` in `.env`.

## Layout

| Path | Purpose |
|------|---------|
| `Dockerfile` | Postgres base image plus extensions |
| `docker-compose.yml` | `db` (database) and `schemas` (one-shot job that applies `schemas/`) |
| `.env` | `POSTGRES_USER`, `POSTGRES_DB`, `POSTGRES_PORT` (git-ignored, template: `.env.example`) |
| `schemas/` | Declarative SQL, one folder per project |
| `secrets/` | One password file per role plus `postgres.password` (git-ignored) |
| `backups/` | Timestamped dumps and `latest.dump` (git-ignored) |
| `scripts/` | `init`, `create-project`, `apply-schemas`, `migrate`, `backup`, `restore`, `test` |
| `tests/` | Unit tests (stubbed) and the Docker end-to-end test |

## Projects, schemas and roles

```
schemas/
  00_extensions.sql              top-level files run as superuser
  shop/
    project.env                  SCHEMA=shop (optional, defaults to the folder name)
    orders.sql                   baseline, any subfolder depth, run as role "shop"
    reports/monthly.sql
    migrations/
      0001_add_status.sql        versioned changes, applied once
```

- Folder name, schema name and role name are separate. The folder can be long, `SCHEMA=` in `project.env` sets the short schema and role name (lowercase letters, digits, underscore, max 63 characters). Create one with `scripts/create-project.sh my-long-project-name short`.
- On every apply the role and schema are created if missing, the role password is set from `secrets/<schema>.password`, and the role owns the schema. To rotate a password, edit the secret file and run `docker compose run --rm schemas`.
- A role can do everything in its own schema and nothing in other schemas. It cannot create objects in `public`, and it cannot read the `meta` schema.
- Do not write `CREATE SCHEMA` in project files. The schema exists already, and files run with `search_path` set to it.
- Top-level `*.sql` files run as superuser. Use them for extensions and for cross-project grants.

## Baseline files

Files must be idempotent (`CREATE TABLE IF NOT EXISTS ...`). They run in sorted path order, each in one transaction, and stop at the first error. They only add things. Anything that changes or removes existing objects belongs in a migration.

## Migrations

Put `NNNN_description.sql` files in `schemas/<project>/migrations/`. After the baseline, each file that has not run yet is applied in sorted order, in its own transaction, as the project role. Applied files are recorded in `meta.schema_migrations` with a checksum.

- Never edit an applied migration. The apply fails with an error naming the file. Add a new one instead.
- On a fresh database the baseline already has the final shape, then all migrations run. Write them with `IF EXISTS` and `IF NOT EXISTS` so they work on both fresh and old databases.

Apply changes to a running database:

```bash
docker compose run --rm schemas
```

## Connecting from other systems

- Same host or LAN: `<host>:${POSTGRES_PORT}`. The port is published on all interfaces of the host, so keep it off untrusted networks (firewall or a restrictive port mapping in `docker-compose.yml`, for example `127.0.0.1:5432:5432`).
- Other Docker stacks: join the network and use host `central-postgres` (or `db`):

```yaml
services:
  app:
    networks: [central_postgres]
networks:
  central_postgres:
    external: true
```

## Backup

```bash
scripts/backup.sh
```

Writes `backups/<timestamp>.dump` (the whole database, custom format, owner-only permissions), points `latest.dump` at it, and keeps the newest `BACKUP_KEEP` dumps (default 7). Roles are not dumped, because they are recreated from `schemas/` and `secrets/`. A failed dump is tried again after `BACKUP_RETRY_SECONDS` (default 60), up to `BACKUP_ATTEMPTS` times (default 10), so a database that restarts after a crash still gets its backup; only then the script fails and the previous dumps stay.

`BACKUP_DIR` can point to another disk (in the reference setup the 1 TB HDD, `/mnt/bulk/backups/postgres`). With `BACKUP_REQUIRE_FILE` set to a file that exists only on that disk, the script fails instead of writing to the SD card when the disk is not mounted.

Run it on a schedule with any scheduler. In the reference setup the job scheduler (`local-cronn`) runs it daily at 00:00; plain cron works too:

```
0 0 * * * /path/to/central_postgres/scripts/backup.sh
```

Backups stay on this machine. Copy `backups/` somewhere else (rsync, restic) so a disk failure does not take them with it.

## Restore

```bash
scripts/restore.sh          # asks you to type the database name
scripts/restore.sh --yes    # no prompt
```

Order: apply `schemas/` (roles must exist), `pg_restore --clean --if-exists` from `latest.dump`, apply again. Only objects in the dump are replaced, so schemas that are not in the dump are left alone. On a fresh machine, restore `secrets/` first, otherwise the roles get new passwords.

## Adding extensions

Add the package to the `apt-get install` line in the `Dockerfile`, add `CREATE EXTENSION IF NOT EXISTS ...;` to `schemas/00_extensions.sql`, then `docker compose up -d --build`. Extensions that need `shared_preload_libraries` also go into the `command` of the `db` service.

## Tests

```bash
scripts/test.sh         # unit tests plus the Docker end-to-end test
scripts/test.sh unit    # unit tests only, no Docker needed
```

The end-to-end test uses its own compose project, volume, secrets and backup folder, and removes them afterwards. It never touches your real database.

## Common commands

| Task | Command |
|------|---------|
| First setup | `scripts/init.sh` |
| New project | `scripts/create-project.sh <folder> [schema]` |
| Start | `docker compose up -d --build` |
| Apply schemas and migrations | `docker compose run --rm schemas` |
| Stop | `docker compose down` |
| Logs | `docker compose logs -f db` shows only the start. The server log is in the data directory, `log/postgresql-<weekday>.log` (`docker compose exec db sh -c "ls -l /var/lib/postgresql/*/docker/log"`), one file per weekday, at most 100 MB each |
| Superuser psql | `docker compose exec db psql -U postgres -d central` |
| Backup / restore | `scripts/backup.sh` / `scripts/restore.sh` |
| Test | `scripts/test.sh` |

`docker compose down -v` deletes the data volume. Make a backup first.
