--
-- PostgreSQL database cluster dump
--

\restrict b9FAjGeSz0J09E8gHPqtCbLlunn0BFKwkqg8hqfeRuix54pmRtX0RmFRA2xS1KA

SET default_transaction_read_only = off;

SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;

--
-- Roles
--

CREATE ROLE postgres;
ALTER ROLE postgres WITH SUPERUSER INHERIT CREATEROLE CREATEDB LOGIN REPLICATION BYPASSRLS PASSWORD 'SCRAM-SHA-256$4096:uyqnXbSp+8OTkMyOexQk9Q==$Nqeo9TrX8SA4xPMS3mnazfaVduCr1CdnlLGsIsyIEgE=:3e2oeyR10u23X+uzkFmYhfQxdyguGmjZFDWd8IGT2qQ=';

--
-- User Configurations
--








\unrestrict b9FAjGeSz0J09E8gHPqtCbLlunn0BFKwkqg8hqfeRuix54pmRtX0RmFRA2xS1KA

--
-- PostgreSQL database cluster dump complete
--

