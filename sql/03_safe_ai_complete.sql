-- =============================================================================
-- 03_safe_ai_complete.sql  -  run as AIRS_GUARD_OWNER
-- SAFE_AI_COMPLETE(model, prompt): scan prompt -> AI_COMPLETE -> scan response.
-- Owner's rights: callers need only USAGE on this procedure.
-- EXAMPLE CODE - see LICENSE.
-- =============================================================================
USE ROLE AIRS_GUARD_OWNER;
USE SCHEMA AI_SEC.AIRS;

CREATE OR REPLACE PROCEDURE AI_SEC.AIRS.SAFE_AI_COMPLETE(MODEL STRING, PROMPT STRING)
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python')
HANDLER = 'run'
COMMENT = 'AI_COMPLETE with Prisma AIRS prompt + response scanning'
EXECUTE AS OWNER
AS
$$
import json

PROFILE = "snowflake-cortex"

def _scan(session, prompt, response, user, model):
    row = session.sql(
        "SELECT AI_SEC.AIRS.AIRS_SCAN(?, ?, ?, ?, ?) AS V",
        params=[prompt, response, PROFILE, user, model]).collect()[0]
    return json.loads(row["V"])

def run(session, model, prompt):
    user = session.sql("SELECT CURRENT_USER() AS U").collect()[0]["U"]
    p = _scan(session, prompt, None, user, model)
    if p.get("action") != "allow":
        return {"status": "blocked", "stage": "prompt", "category": p.get("category"),
                "detections": p.get("prompt_detected"), "scan_id": p.get("scan_id")}
    completion = session.sql(
        "SELECT AI_COMPLETE(?, ?)::STRING AS C", params=[model, prompt]).collect()[0]["C"]
    r = _scan(session, prompt, completion, user, model)
    if r.get("action") != "allow":
        return {"status": "blocked", "stage": "response", "category": r.get("category"),
                "detections": r.get("response_detected"), "scan_id": r.get("scan_id")}
    return {"status": "ok", "completion": completion,
            "scan_ids": [p.get("scan_id"), r.get("scan_id")]}
$$;
