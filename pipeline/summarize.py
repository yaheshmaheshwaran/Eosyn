"""The short text shown for each story: a quote from its start, plus a little more for "Show more".

No AI and no API key here. Fuller summaries are written in the app, with the user's own key.
"""
from __future__ import annotations

# Bump this when the texts change: stories are then read again.
SUMMARY_VERSION = 4
DETAILS_LIMIT = 500  # quote only a little of the article


def excerpt(text: str, limit: int = 420) -> str:
    """The start of the text, cut at the end of a sentence where possible."""
    if len(text) <= limit:
        return text
    cut = text[:limit]
    end = max(cut.rfind(". "), cut.rfind("! "), cut.rfind("? "), cut.rfind(".\n"))
    return (cut[: end + 1] if end > 80 else cut.rstrip() + "…").strip()


def source_text(item: dict) -> str:
    """The feed's description followed by the article, without saying the same thing twice."""
    desc = (item.get("description") or "").strip()
    article = (item.get("article") or "").strip()
    if not article:
        return desc
    # Hacker News only gives points and comment counts, which say nothing about the story.
    if not desc or item.get("source_id") == "hackernews" or desc[:60] in article:
        return article
    return f"{desc}\n{article}"


def quote(item: dict) -> tuple[str, str]:
    """Summary and details: a short quote from the start of the story."""
    text = source_text(item)
    summary = excerpt(text)
    details = excerpt(text[len(summary):].strip(), DETAILS_LIMIT) if not summary.endswith("…") else ""
    return summary.replace("\n", " "), details.replace("\n", "\n\n")


def summarize(items: list[dict], previous: dict[str, dict], read_articles=None) -> dict:
    """Fill item['summary'] and item['details'] in place. Returns stats.

    Stories published before keep their text; read_articles(items) is called with only the others."""
    todo = []
    for it in items:
        prev = previous.get(it["id"]) or {}
        it["summary_by"], it["summary_version"] = "excerpt", SUMMARY_VERSION
        if prev.get("details") and prev.get("summary_version") == SUMMARY_VERSION:
            it["summary"], it["details"] = prev["summary"], prev["details"]
        else:
            todo.append(it)
    if read_articles and todo:
        read_articles(todo)
    for it in todo:
        it["summary"], it["details"] = quote(it)
    return {"reused": len(items) - len(todo), "excerpt": len(todo)}
