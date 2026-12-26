"""Read the article behind a story, so summaries have more to work with than the feed's one-line blurb.

The full text is only used as input for the summary; it is never published in news.json.
Sites whose robots.txt says no are skipped, and any failure just means "no extra text".
"""
from __future__ import annotations

import re
import threading
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import urlsplit
from urllib.robotparser import RobotFileParser

import requests
import trafilatura

from fetchers import USER_AGENT

TIMEOUT = 15
MAX_PAGE_BYTES = 3_000_000
MAX_TEXT = 8000
_BOILERPLATE = re.compile(r"HF Jobs|managed compute|^(sign up|subscribe|advertisement)\b", re.IGNORECASE)


class _Robots:
    """robots.txt answers, loaded once per site."""

    def __init__(self):
        self._sites: dict[str, RobotFileParser] = {}
        self._lock = threading.Lock()

    def allows(self, url: str) -> bool:
        parts = urlsplit(url)
        site = f"{parts.scheme}://{parts.netloc}"
        with self._lock:
            rules = self._sites.get(site)
        if rules is None:
            rules = RobotFileParser()
            resp = requests.get(f"{site}/robots.txt", timeout=TIMEOUT, headers={"User-Agent": USER_AGENT})
            rules.parse(resp.text.splitlines() if resp.ok else [])
            with self._lock:
                self._sites[site] = rules
        return rules.can_fetch(USER_AGENT, url)


def clean_article(text: str | None) -> str:
    """Keep real sentences; drop headings, menus and other short lines."""
    lines = (re.sub(r"\s+", " ", line).strip(" -•") for line in (text or "").splitlines())
    keep = [l for l in lines if len(l) >= 50 and l[-1] in ".!?”\"’)" and not _BOILERPLATE.search(l)]
    return "\n".join(keep)[:MAX_TEXT]


def read_article(url: str, robots: _Robots) -> str:
    if not robots.allows(url):
        return ""
    with requests.get(url, timeout=TIMEOUT, headers={"User-Agent": USER_AGENT}, stream=True) as resp:
        resp.raise_for_status()
        if "html" not in resp.headers.get("Content-Type", ""):
            return ""
        page = bytearray()
        for chunk in resp.iter_content(65536):
            page += chunk
            if len(page) > MAX_PAGE_BYTES:
                break
    return clean_article(trafilatura.extract(bytes(page), include_comments=False, include_tables=False))


def add_article_text(items: list[dict], log=print) -> None:
    """Fill item['article'] in place. Podcasts and OpenRouter models are skipped:
    their feed already has all the useful text."""
    robots = _Robots()

    def read(item: dict) -> str:
        try:
            return read_article(item["url"], robots)
        except Exception as e:
            log(f"article not read ({type(e).__name__}): {item['url'][:90]}")
            return ""

    todo = [i for i in items if "podcasts" not in i.get("categories", ()) and i.get("source_id") != "openrouter"]
    with ThreadPoolExecutor(max_workers=8) as pool:
        for item, text in zip(todo, pool.map(read, todo)):
            item["article"] = text
    log(f"articles: read {sum(1 for i in todo if i['article'])} of {len(todo)}")
