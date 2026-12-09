-- Records an applied migration. Variables: schema, version, checksum.
RESET ROLE;
INSERT INTO meta.schema_migrations (schema_name, version, checksum)
VALUES (:'schema', :'version', :'checksum');
