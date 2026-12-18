# Snowflake Cortex AI functions + Prisma AIRS (example)

Scan the prompts and responses of Snowflake Cortex AI SQL functions (`AI_COMPLETE` and others) with the
**Prisma AIRS AI Runtime API**, from inside Snowflake. Also includes a client example that sends Cortex
HTTP inference through the **Prisma AIRS AI Gateway**.

> **Example code.** This isn't a built-in Snowflake or Prisma AIRS feature, and it isn't an official or supported product
> of either company. It's a reference pattern assembled from documented building blocks, released under the MIT
> license ([LICENSE](LICENSE)). Test it in a non-production account first.

Validated December 2026: Snowflake (AWS, paid account), Python 3.11 runtime, `claude-sonnet-4-5`, Prisma AIRS
(US endpoint).

---

## Contents

| Path | What it is |
|---|---|
| `sql/01_admin_setup.sql` | ACCOUNTADMIN setup: schema, egress network rule, secret (AIRS API key), External Access Integration, owner role |
| `sql/02_airs_scan.sql` | `AIRS_SCAN` Python UDF: sends a prompt and/or response to Prisma AIRS and returns the verdict |
| `sql/03_safe_ai_complete.sql` | `SAFE_AI_COMPLETE` Python procedure: scan prompt → `AI_COMPLETE` → scan response |
| `sql/04_enforcement.sql` | Optional: make the wrapper the only path to Cortex for business roles |
| `sql/05_examples_and_tests.sql` | Tests with expected results, plus the row-level pattern for any AI SQL function |
| `sql/99_teardown.sql` | Remove everything |
| `streamlit/streamlit_app.py` | Streamlit in Snowflake app that calls the wrapper |
| `examples/cortex_via_airs_gateway.py` | Client example: Cortex REST inference through the Prisma AIRS AI Gateway (or direct, for comparison) |

## Why this is needed

Cortex AI SQL functions run **inside Snowflake** on Snowflake-hosted models. There's no setting that sends them to an
external proxy, so an inline AI gateway can't see them. This pattern adds Prisma AIRS from the inside: Snowflake
calls the Prisma AIRS scan API before and after the model call.

| Snowflake surface | Use |
|---|---|
| AI SQL functions (`AI_COMPLETE`, `AI_CLASSIFY`, `AI_FILTER`, …), Streamlit in Snowflake, stored procedures | **This repo** (`sql/`, `streamlit/`) |
| Apps calling the Cortex REST API over HTTP | Prisma AIRS **AI Gateway** (`examples/`) |
| CoCo in Snowsight, Snowflake CoWork chat, Cortex Agent orchestration | Not reachable by either: Snowflake-managed (use Snowflake Cortex AI Guardrails) |

## How it works

```
 SQL / Streamlit / procedure
        │  CALL SAFE_AI_COMPLETE(model, prompt)
        ▼
 ┌──────────────── Snowflake ────────────────┐
 │ 1. AIRS_SCAN(prompt) ── EAI ──────────────┼──► Prisma AIRS AI Runtime API ─► allow / block
 │ 2. if allow: AI_COMPLETE(model, prompt)   │    (POST /v1/scan/sync/request, x-pan-token)
 │ 3. AIRS_SCAN(prompt, response) ── EAI ────┼──►                              ─► allow / block
 │ 4. return completion  OR  blocked + reason│
 └───────────────────────────────────────────┘
```

- **`AIRS_SCAN`** is a Python UDF. A network rule allows HTTPS to one host (your Prisma AIRS regional
  endpoint), and the API key comes from a Snowflake `SECRET`. It returns
  `{action, category, prompt_detected, response_detected, scan_id, report_id}`. It **fails closed**: any error
  returns `action: block, category: error`.
- **`SAFE_AI_COMPLETE`** is an owner's-rights stored procedure (a UDF can't run SQL; a procedure can). It
  returns `{"status":"ok","completion":…}` or `{"status":"blocked","stage":"prompt|response",…}`.
- The calling user (`CURRENT_USER()`) is sent to Prisma AIRS as `app_user`, so the scan logs show who asked.
- **Enforcement** (optional): remove `SNOWFLAKE.CORTEX_USER` from `PUBLIC` and grant business roles only `USAGE` on the
  wrapper. Without this, the wrapper is opt-in.

## Prerequisites

- Snowflake **paid** account (trial accounts can't create External Access Integrations), `ACCOUNTADMIN` for setup,
  Cortex AI functions available in your region (or cross-region inference enabled), a warehouse.
- Prisma AIRS (AI Runtime Security, API intercept) activated in Strata Cloud Manager (SCM) with a deployment profile.

## Changes in Strata Cloud Manager (SCM)

### For the SQL functions (this repo's `sql/`)

| # | Where in SCM | What to do |
|---|---|---|
| 1 | **AI Security → AI Runtime API → API Applications → Security Profiles** (or **AI Security → API Applications → Manage → Security Profiles**) | Create a profile, e.g. `snowflake-cortex`. Set Prompt Injection, Sensitive Data (DLP), Malicious URL, Toxic Content and Malicious Code to **Block** for prompts and responses. Optional: set the timeout action to block |
| 2 | **… → API Applications → API Keys** | Create an **AI Runtime API key** for your deployment profile. Shown once; it goes into the Snowflake secret |
| 3 | Check | The key must be an **AI Runtime API key** (`x-pan-token`). An **AI Gateway API key** or an SCM service-account secret fails with `403 Invalid API Key or OAuth Token` |

### For HTTP inference through the AI Gateway (`examples/`)

| # | Where in SCM | What to do |
|---|---|---|
| 1 | **AI Gateway → Integrations → Add → OpenAI** | Custom Host: `https://<org>-<account>.snowflakecomputing.com/api/v2/cortex/v1`. Auth: API key = Snowflake **PAT**, *or* OAuth Client Credentials (token endpoint, client ID/secret, scope of your IdP app registered with a Snowflake `EXTERNAL_OAUTH` integration) |
| 2 | Same integration → **Workspaces** | Enable it for the workspace(s) that will call it |
| 3 | **AI Gateway → Guardrails** | Attach a Prisma AIRS guardrail (input + output) to the workspace or config |
| 4 | **AI Gateway → API Keys** | Create an API key in that workspace for the client |
| 5 | Snowflake side | The service user's **network policy** must allow the gateway's egress IPs. The SaaS gateway egresses from shared Cloudflare ranges, so blocked calls fail with `390422 … IP … is not allowed`. The account must be allowed to use Cortex REST: `403 003001` means it isn't, so contact Snowflake support |

## Install

1. **SCM:** create the profile and the AI Runtime API key (table above).
2. **Snowflake, as ACCOUNTADMIN:** edit and run `sql/01_admin_setup.sql`. Replace `<PRISMA_AIRS_AI_RUNTIME_API_KEY>`,
   `<YOUR_WAREHOUSE>` and `<YOUR_ADMIN_USER>`, and change the network-rule host if your tenant isn't in the US region.
   Snowsight Workspaces run only the statement under the cursor unless you select all.
3. **As `AIRS_GUARD_OWNER`:** run `sql/02_airs_scan.sql` (change `AIRS_URL` if not US) and `sql/03_safe_ai_complete.sql`
   (change `PROFILE` if you didn't name it `snowflake-cortex`).
4. **Test:** run `sql/05_examples_and_tests.sql` and compare with the expected results in the comments.
5. **Optional:** `sql/04_enforcement.sql` (read the warning first) and `streamlit/streamlit_app.py`.

## Usage

```sql
-- interactive
CALL AI_SEC.AIRS.SAFE_AI_COMPLETE('claude-sonnet-4-5', 'Summarize this contract clause: ...');

-- any AI function over rows: scan in, run only allowed rows, scan out (full example in sql/05)
SELECT id, AI_SEC.AIRS.AIRS_SCAN(txt, NULL, 'snowflake-cortex', CURRENT_USER(), NULL):action::STRING AS verdict
FROM my_table;
```

```bash
# HTTP inference through the AI Gateway
pip install openai
export AIGW_BASE_URL=https://aigw.portkey.ai/v1 AIGW_API_KEY=<AI Gateway API key> MODEL=@<integration-slug>/claude-sonnet-4-5
python3 examples/cortex_via_airs_gateway.py gateway
```

## Validation results (December 2026)

| Test | Result |
|---|---|
| Benign prompt | `allow` |
| Prompt injection | blocked at `prompt` (`injection: true`) |
| SSN / card number in prompt | blocked at `prompt` (`dlp: true`) |
| Harmless-looking prompt (base64) whose **answer** contains PII | blocked at `response` (`dlp: true`). That's why both scans matter |
| Row-level query, 5 tickets | 3 answered, 2 blocked |
| Role with only `USAGE` on the wrapper | wrapper works, `AIRS_SCAN` hidden. Direct `AI_COMPLETE` still allowed until `CORTEX_USER` is revoked from `PUBLIC` |
| Latency (end to end via SQL API, XS warehouse) | one scan 2.6–3.0 s · `AI_COMPLETE` alone 2.9 s · wrapper 7.6–9.1 s |

## Limitations

- Scanning is **one HTTPS call per row**, which counts against your Prisma AIRS scan quota. For large batch jobs, scan stored
  outputs afterwards (scheduled task) or use the async scan API. Sync scans are limited to 2 MB per request.
- Enforcement needs the `PUBLIC` revoke (`sql/04`), which affects all existing Cortex use in the account.
- Prompts and responses are sent to the Prisma AIRS region you choose. Check your data-residency requirements.
- Complementary Snowflake controls: Cortex Guard (`AI_COMPLETE … guardrails`) and Cortex AI Guardrails (CoCo, CoWork, Agents).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `External access is not supported for trial accounts` | Trial account | Paid account, or ask Snowflake support |
| `category: error`, `http_status: 403`, `Invalid API Key or OAuth Token` | Wrong key type (AI Gateway key), revoked key, or region mismatch | Use an **AI Runtime API key**: `ALTER SECRET AI_SEC.AIRS.AIRS_API_KEY SET SECRET_STRING = '…'` |
| `category: error` + connection / not allowed | Network-rule host ≠ `AIRS_URL` host | Make them identical |
| `http_status: 400` | Profile name doesn't exist, or empty input | Check the profile name in SCM |
| `http_status: 429` / `413` | Quota / payload over 2 MB | Reduce concurrency, scan afterwards, or chunk text |
| `category: malicious` but `action: allow` | That detection is set to alert, not block | Expected; the wrapper enforces on `action`. Adjust the profile |
| `syntax error … unexpected 'COMMENT'` creating the procedure | Clause order | `COMMENT` must come before `EXECUTE AS OWNER` (as in this repo) |
| Users still call `AI_COMPLETE` directly | `CORTEX_USER` still granted to `PUBLIC` | `sql/04_enforcement.sql` |
| Gateway path: `390422 … IP … is not allowed` | Snowflake network policy blocks the gateway egress IP | Allow the gateway's egress ranges in the network policy |
| Gateway path: `403 003001` | Account not allowed to use Cortex REST | Snowflake support |

## References

- Prisma AIRS AI Runtime API: <https://pan.dev/prisma-airs/api/airuntimesecurity/>
- Snowflake external network access: <https://docs.snowflake.com/en/developer-guide/external-network-access/external-network-access-overview>
- Snowflake Cortex AI functions: <https://docs.snowflake.com/en/user-guide/snowflake-cortex/aisql>
- Snowflake Cortex AI Guardrails: <https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-ai-guardrails>
