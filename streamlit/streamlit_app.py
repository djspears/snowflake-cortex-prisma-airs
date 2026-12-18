"""Streamlit in Snowflake example: ask Cortex through the Prisma AIRS wrapper.

EXAMPLE CODE - see LICENSE. The app's owner role needs USAGE on
AI_SEC.AIRS.SAFE_AI_COMPLETE(STRING, STRING). No external access integration is
needed in the app: the procedure calls Prisma AIRS on the app's behalf.
"""
import json

import streamlit as st
from snowflake.snowpark.context import get_active_session

MODEL = "claude-sonnet-4-5"

session = get_active_session()
st.title("Ask Cortex (protected by Prisma AIRS)")
prompt = st.text_area("Your question")
if st.button("Ask") and prompt:
    res = session.call("AI_SEC.AIRS.SAFE_AI_COMPLETE", MODEL, prompt)
    res = json.loads(res) if isinstance(res, str) else res
    if res.get("status") == "ok":
        st.write(res["completion"])
    else:
        st.error(f"Blocked by Prisma AIRS ({res.get('stage')}: {res.get('category')})")
        st.json(res.get("detections", {}))
