-- =============================================================================
-- 04_enforcement.sql  -  OPTIONAL, run as ACCOUNTADMIN
-- Makes SAFE_AI_COMPLETE the only path to Cortex for business roles.
-- WARNING: revoking CORTEX_USER from PUBLIC affects EVERY existing Cortex use in
-- the account (Snowsight AI features, notebooks, jobs). Inventory first and grant
-- CORTEX_USER back explicitly to roles that must keep direct access.
-- EXAMPLE CODE - see LICENSE.
-- =============================================================================
USE ROLE ACCOUNTADMIN;

-- 1. Keep direct access for roles that need it (examples)
-- GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE <DATA_ENGINEERING_ROLE>;

-- 2. Remove the default grant
REVOKE DATABASE ROLE SNOWFLAKE.CORTEX_USER FROM ROLE PUBLIC;

-- 3. Business roles get ONLY the wrapper (owner's rights: it runs with AIRS_GUARD_OWNER's privileges)
GRANT USAGE ON WAREHOUSE <YOUR_WAREHOUSE> TO ROLE <ANALYST_ROLE>;
GRANT USAGE ON DATABASE AI_SEC TO ROLE <ANALYST_ROLE>;
GRANT USAGE ON SCHEMA AI_SEC.AIRS TO ROLE <ANALYST_ROLE>;
USE ROLE AIRS_GUARD_OWNER;
GRANT USAGE ON PROCEDURE AI_SEC.AIRS.SAFE_AI_COMPLETE(STRING, STRING) TO ROLE <ANALYST_ROLE>;

-- Roles that use the row-level pattern (05_examples.sql) also need:
-- GRANT USAGE ON FUNCTION AI_SEC.AIRS.AIRS_SCAN(STRING, STRING, STRING, STRING, STRING) TO ROLE <ROLE>;

-- Undo:
-- USE ROLE ACCOUNTADMIN; GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE PUBLIC;
