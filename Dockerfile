ARG POSTGRES_MAJOR=18
FROM postgres:${POSTGRES_MAJOR}

# Add further extensions as extra postgresql-${PG_MAJOR}-<name> packages.
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl gnupg lsb-release \
    && curl -fsSL https://packagecloud.io/timescale/timescaledb/gpgkey | gpg --dearmor -o /usr/share/keyrings/timescaledb.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/timescaledb.gpg] https://packagecloud.io/timescale/timescaledb/debian/ $(lsb_release -cs) main" > /etc/apt/sources.list.d/timescaledb.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends postgresql-${PG_MAJOR}-pgvector timescaledb-2-postgresql-${PG_MAJOR} \
    && apt-get purge -y curl gnupg lsb-release && apt-get autoremove -y \
    && rm -rf /var/lib/apt/lists/*

COPY scripts/apply-schemas.sh /usr/local/bin/apply-schemas.sh
