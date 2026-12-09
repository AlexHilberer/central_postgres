-- Creates or updates the role and schema of one project. Variables: schema, env PROJECT_PASSWORD.
\getenv project_password PROJECT_PASSWORD

SELECT format('CREATE ROLE %I LOGIN CONNECTION LIMIT 20', :'schema')
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'schema') \gexec

SELECT format('ALTER ROLE %I WITH PASSWORD %L', :'schema', :'project_password') \gexec
SELECT format('ALTER ROLE %I SET search_path = %I, public', :'schema', :'schema') \gexec

SELECT format('CREATE SCHEMA IF NOT EXISTS %I AUTHORIZATION %I', :'schema', :'schema') \gexec
SELECT format('ALTER SCHEMA %I OWNER TO %I', :'schema', :'schema') \gexec

REVOKE ALL ON SCHEMA public FROM PUBLIC;
SELECT format('GRANT USAGE ON SCHEMA public TO %I', :'schema') \gexec

SELECT format('REVOKE CONNECT ON DATABASE %I FROM PUBLIC', current_database()) \gexec
SELECT format('GRANT CONNECT ON DATABASE %I TO %I', current_database(), :'schema') \gexec
