CREATE TABLE IF NOT EXISTS demo.metrics (
    time  timestamptz NOT NULL,
    value double precision
);

SELECT create_hypertable('demo.metrics', 'time', if_not_exists => TRUE);
