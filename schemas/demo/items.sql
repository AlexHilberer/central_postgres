CREATE SCHEMA IF NOT EXISTS demo;

CREATE TABLE IF NOT EXISTS demo.items (
    id        bigserial PRIMARY KEY,
    name      text NOT NULL,
    embedding vector(3)
);
