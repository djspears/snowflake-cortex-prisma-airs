-- =============================================================================
-- 01_admin_setup.sql  -  run as ACCOUNTADMIN (or a role with CREATE INTEGRATION)
-- Creates: database/schema, egress network rule, secret for the Prisma AIRS
-- AI Runtime API key, External Access Integration, and the owner role.
-- EXAMPLE CODE - see LICENSE. Replace every <...> placeholder.
-- NOTE: trial accounts can't create external access integrations.
-- =============================================================================
USE ROLE ACCOUNTADMIN;

CREATE DATABASE IF NOT EXISTS AI_SEC;
CREATE SCHEMA IF NOT EXISTS AI_SEC.AIRS;
USE SCHEMA AI_SEC.AIRS;

-- Egress to your Prisma AIRS regional scan endpoint ONLY (must match AIRS_URL in 02_airs_scan.sql)
--   US: service.api.aisecurity.paloaltonetworks.com     EU (DE): service-de.api.aisecurity.paloaltonetworks.com
--   IN: service-in.api.aisecurity.paloaltonetworks.com  others: see the Prisma AIRS API docs (regional endpoints)
CREATE OR REPLACE NETWORK RULE AIRS_API_EGRESS
  MODE = EGRESS
  TYPE = HOST_PORT
  VALUE_LIST = ('service.api.aisecurity.paloaltonetworks.com:443');

-- The AI Runtime API key from Strata Cloud Manager (AI Security > AI Runtime API > API Applications > API Keys).
-- NOT an AI Gateway API key and NOT an SCM service-account secret.
CREATE OR REPLACE SECRET AIRS_API_KEY
  TYPE = GENERIC_STRING
  SECRET_STRING = '<PRISMA_AIRS_AI_RUNTIME_API_KEY>';

CREATE OR REPLACE EXTERNAL ACCESS INTEGRATION AIRS_API_ACCESS
  ALLOWED_NETWORK_RULES = (AI_SEC.AIRS.AIRS_API_EGRESS)
  ALLOWED_AUTHENTICATION_SECRETS = (AI_SEC.AIRS.AIRS_API_KEY)
  ENABLED = TRUE
  COMMENT = 'Prisma AIRS Runtime API scans for Cortex AI functions';

-- Role that owns the scan function and the wrapper procedure
CREATE ROLE IF NOT EXISTS AIRS_GUARD_OWNER;
GRANT USAGE ON INTEGRATION AIRS_API_ACCESS TO ROLE AIRS_GUARD_OWNER;
GRANT USAGE ON DATABASE AI_SEC TO ROLE AIRS_GUARD_OWNER;
GRANT USAGE, CREATE FUNCTION, CREATE PROCEDURE ON SCHEMA AI_SEC.AIRS TO ROLE AIRS_GUARD_OWNER;
GRANT READ ON SECRET AI_SEC.AIRS.AIRS_API_KEY TO ROLE AIRS_GUARD_OWNER;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE AIRS_GUARD_OWNER;
GRANT USAGE ON WAREHOUSE <YOUR_WAREHOUSE> TO ROLE AIRS_GUARD_OWNER;
GRANT ROLE AIRS_GUARD_OWNER TO USER <YOUR_ADMIN_USER>;

-- Check
SHOW EXTERNAL ACCESS INTEGRATIONS LIKE 'AIRS_API_ACCESS';   -- enabled = true

-- Key rotation later (no code change needed):
-- ALTER SECRET AI_SEC.AIRS.AIRS_API_KEY SET SECRET_STRING = '<NEW_KEY>';
