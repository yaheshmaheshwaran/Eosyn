"""Free AI summaries: Gemini free tier first, Groq free tier as backup,
and the article's own description if both are unavailable.

API keys are read from environment variables (GitHub Secrets in CI):
    GEMINI_API_KEY, GROQ_API_KEY
Optional: GEMINI_MODEL, GROQ_MODEL, SUMMARY_BATCH_SIZE, SUMMARY_MAX_BATCHES
"""
from __future__ import annotations

import json
import os
import re
import time

import requests

GEMINI_MODEL = os.environ.get("GEMINI_MODEL", "gemini-flash-latest")
GROQ_MODEL = os.environ.get("GROQ_MODEL", "openai/gpt-oss-20b")
BATCH_SIZE = int(os.environ.get("SUMMARY_BATCH_SIZE", "10"))
MAX_BATCHES = int(os.environ.get("SUMMARY_MAX_BATCHES", "6"))
GEMINI_GAP_SECONDS = 13  # free tier allows only a few requests per minute
# Bump this when the summary style changes: older summaries are then written again.
SUMMARY_VERSION = 2

PROMPT = """You write news summaries for university students who follow AI.
For each item below, write ONE short paragraph of 3 or 4 sentences (60 to 90 words):
1. what happened, in plain English;
2. the key detail (a number, a name, what is new);
3. why it matters, for people learning about or working with AI.
Use only facts in the item's text. Never invent numbers, names, quotes or claims; if the text
is thin, write fewer sentences rather than guessing. No hype words, no emojis, no markdown.

Return JSON only, in exactly this shape:
{"summaries": [{"id": "<item id>", "summary": "<paragraph>"}]}

Items:
"""


def excerpt(item: dict, limit: int = 420) -> str:
    text = item.get("description") or ""
    if not text:
        return ""
    if len(text) <= limit:
        return text
    cut = text[:limit]
    end = max(cut.rfind(". "), cut.rfind("! "), cut.rfind("? "))
    return (cut[: end + 1] if end > 80 else cut.rstrip() + "…").strip()


def _payload(batch: list[dict]) -> str:
    rows = [{"id": it["id"], "title": it["title"], "source": it["source"],
             "text": (it.get("description") or "")[:900]} for it in batch]
    return PROMPT + json.dumps(rows, ensure_ascii=False)


def _parse(text: str) -> dict[str, str]:
    text = text.strip()
    text = re.sub(r"^```(?:json)?|```$", "", text).strip()
    data = json.loads(text)
    out = {}
    for row in data.get("summaries", []):
        if isinstance(row, dict) and row.get("id") and row.get("summary"):
            out[str(row["id"])] = str(row["summary"]).strip()
    return out


def _gemini(prompt: str, key: str) -> dict[str, str]:
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{GEMINI_MODEL}:generateContent"
    body = {
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {"responseMimeType": "application/json", "temperature": 0.2},
    }
    resp = requests.post(url, json=body, headers={"x-goog-api-key": key}, timeout=60)
    resp.raise_for_status()
    parts = resp.json()["candidates"][0]["content"]["parts"]
    return _parse("".join(p.get("text", "") for p in parts))


def _groq(prompt: str, key: str) -> dict[str, str]:
    resp = requests.post(
        "https://api.groq.com/openai/v1/chat/completions",
        json={
            "model": GROQ_MODEL,
            "messages": [{"role": "user", "content": prompt}],
            "temperature": 0.2,
            "response_format": {"type": "json_object"},
        },
        headers={"Authorization": f"Bearer {key}"},
        timeout=60,
    )
    resp.raise_for_status()
    return _parse(resp.json()["choices"][0]["message"]["content"])


def summarize(items: list[dict], previous: dict[str, dict], log=print) -> dict:
    """Fill item['summary'] / item['summary_by'] in place. Returns stats."""
    stats = {"reused": 0, "gemini": 0, "groq": 0, "excerpt": 0}
    todo = []
    for it in items:
        prev = previous.get(it["id"])
        if (prev and prev.get("summary_by") in ("gemini", "groq") and prev.get("summary")
                and prev.get("summary_version") == SUMMARY_VERSION):
            it["summary"], it["summary_by"] = prev["summary"], prev["summary_by"]
            it["summary_version"] = SUMMARY_VERSION
            stats["reused"] += 1
        else:
            todo.append(it)

    gemini_key = os.environ.get("GEMINI_API_KEY", "").strip()
    groq_key = os.environ.get("GROQ_API_KEY", "").strip()
    providers = [(n, f, k) for n, f, k in (("gemini", _gemini, gemini_key), ("groq", _groq, groq_key)) if k]
    if not providers:
        log("summaries: no API key set, using article excerpts")

    batches = [todo[i:i + BATCH_SIZE] for i in range(0, len(todo), BATCH_SIZE)]
    last_gemini_call = 0.0
    for n, batch in enumerate(batches):
        result: dict[str, str] = {}
        used = None
        if n < MAX_BATCHES:
            prompt = _payload(batch)
            for name, fn, key in providers:
                for attempt in range(2):
                    try:
                        if name == "gemini":
                            wait = GEMINI_GAP_SECONDS - (time.time() - last_gemini_call)
                            if wait > 0:
                                time.sleep(wait)
                            last_gemini_call = time.time()
                        result = fn(prompt, key)
                        used = name
                        break
                    except requests.HTTPError as e:
                        code = e.response.status_code if e.response is not None else "?"
                        log(f"summaries: {name} HTTP {code} on batch {n + 1}")
                        if code == 429 and attempt == 0:
                            time.sleep(30)
                            continue
                        break
                    except Exception as e:  # bad JSON, network error, etc.
                        log(f"summaries: {name} failed on batch {n + 1}: {e}")
                        break
                if used:
                    break
        for it in batch:
            if used and result.get(it["id"]):
                it["summary"], it["summary_by"] = result[it["id"]], used
                it["summary_version"] = SUMMARY_VERSION
                stats[used] += 1
            else:
                it["summary"], it["summary_by"] = excerpt(it), "excerpt"
                stats["excerpt"] += 1
    return stats
