"""Fetchers: turn each trusted source into a list of raw items.

Every fetcher returns a list of dicts with these keys:
    title, url, published (aware datetime, UTC), description, image,
    engagement (float, optional popularity signal)
"""
from __future__ import annotations

import calendar
import html
import math
import re
import time
from datetime import datetime, timedelta, timezone

import feedparser
import requests

USER_AGENT = "EosynNewsBot/1.0 (+https://github.com/yaheshmaheshwaran/Eosyn)"
TIMEOUT = 20

_session = requests.Session()
_session.headers.update({"User-Agent": USER_AGENT})


def now_utc() -> datetime:
    return datetime.now(timezone.utc)


def _get(url: str, **kwargs) -> requests.Response:
    resp = _session.get(url, timeout=TIMEOUT, **kwargs)
    if resp.status_code == 429:  # rate limited: wait once, then retry
        try:
            wait = min(int(resp.headers.get("Retry-After", "10")), 30)
        except ValueError:
            wait = 10
        time.sleep(wait)
        resp = _session.get(url, timeout=TIMEOUT, **kwargs)
    resp.raise_for_status()
    return resp


_TAG_RE = re.compile(r"<[^>]+>")
_WS_RE = re.compile(r"\s+")


def clean_text(text: str | None, limit: int = 1200) -> str:
    if not text:
        return ""
    text = html.unescape(_TAG_RE.sub(" ", text))
    text = _WS_RE.sub(" ", text).strip()
    return text[:limit]


def _entry_time(entry) -> datetime | None:
    for key in ("published_parsed", "updated_parsed", "created_parsed"):
        value = entry.get(key)
        if value:
            return datetime.fromtimestamp(calendar.timegm(value), tz=timezone.utc)
    return None


def _entry_image(entry) -> str | None:
    for key in ("media_thumbnail", "media_content"):
        media = entry.get(key)
        if media and isinstance(media, list) and media[0].get("url"):
            return media[0]["url"]
    for enc in entry.get("enclosures", []) or []:
        if str(enc.get("type", "")).startswith("image") and enc.get("href"):
            return enc["href"]
    return None


def parse_feed_bytes(content: bytes) -> list[dict]:
    feed = feedparser.parse(content)
    items = []
    for entry in feed.entries:
        title = clean_text(entry.get("title"), 300)
        link = entry.get("link")
        if not title or not link:
            continue
        # Some feeds (e.g. Google's) put an image caption in <description> and the
        # real text in <content>; use whichever has more text.
        candidates = [entry.get("summary") or ""]
        candidates += [c.get("value", "") for c in entry.get("content", []) or []]
        desc = max(candidates, key=lambda t: len(clean_text(t, 2000)))
        items.append({
            "title": title,
            "url": link,
            "published": _entry_time(entry),
            "description": clean_text(desc),
            "image": _entry_image(entry),
            "engagement": 0.0,
        })
    return items


def fetch_rss(src: dict, ctx: dict) -> list[dict]:
    return parse_feed_bytes(_get(src["url"]).content)


def fetch_hn(src: dict, ctx: dict) -> list[dict]:
    since = int(time.time()) - 48 * 3600
    params = {
        "tags": "story",
        "numericFilters": f"created_at_i>{since},points>={src.get('min_points', 80)}",
        "hitsPerPage": 200,
    }
    data = _get("https://hn.algolia.com/api/v1/search_by_date", params=params).json()
    items = []
    for hit in data.get("hits", []):
        title = hit.get("title")
        if not title:
            continue
        hn_link = f"https://news.ycombinator.com/item?id={hit['objectID']}"
        items.append({
            "title": clean_text(title, 300),
            "url": hit.get("url") or hn_link,
            "published": datetime.fromtimestamp(hit["created_at_i"], tz=timezone.utc),
            "description": f"{hit.get('points', 0)} points, {hit.get('num_comments', 0)} comments on Hacker News. Discussion: {hn_link}",
            "image": None,
            "engagement": math.log10(hit.get("points", 0) + 1),
        })
    return items


def _parse_iso(value: str | None) -> datetime | None:
    if not value:
        return None
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None


def fetch_hf_trending(src: dict, ctx: dict) -> list[dict]:
    params = {"sort": "trendingScore", "direction": "-1", "limit": src.get("limit", 25)}
    models = _get("https://huggingface.co/api/models", params=params).json()
    max_age = timedelta(days=src.get("max_model_age_days", 21))
    items = []
    for m in models:
        model_id = m.get("id") or m.get("modelId")
        if not model_id:
            continue
        created = _parse_iso(m.get("createdAt"))
        if created and now_utc() - created > max_age:
            continue  # old model that is merely popular, not new
        task = (m.get("pipeline_tag") or "").replace("-", " ")
        likes = m.get("likes", 0) or 0
        downloads = m.get("downloads", 0) or 0
        org = model_id.split("/")[0]
        items.append({
            "title": f"{model_id} is trending on Hugging Face" + (f" ({task})" if task else ""),
            "url": f"https://huggingface.co/{model_id}",
            # Trending models are shown as "current" so they are not dropped by the news window.
            "published": now_utc() if not created else max(created, now_utc() - timedelta(hours=24)),
            "description": f"New {task or 'AI'} model from {org} on Hugging Face with {likes} likes and {downloads} downloads.",
            "image": None,
            "engagement": math.log10(likes + 1),
        })
    return items


def fetch_openrouter(src: dict, ctx: dict) -> list[dict]:
    data = _get("https://openrouter.ai/api/v1/models").json().get("data", [])
    max_age = timedelta(hours=src.get("max_age_hours", 120))
    items, seen = [], set()
    for m in data:
        mid = m.get("id", "")
        base = mid.split(":")[0]  # collapse ':free' / ':beta' variants
        if not mid or base in seen:
            continue
        created = m.get("created")
        if not created:
            continue
        published = datetime.fromtimestamp(int(created), tz=timezone.utc)
        if now_utc() - published > max_age:
            continue
        seen.add(base)
        items.append({
            "title": f"New model available: {m.get('name') or base}",
            "url": f"https://openrouter.ai/{base}",
            "published": published,
            "description": clean_text(m.get("description")),
            "image": None,
            "engagement": 0.0,
        })
    return items


_CHANNEL_PATTERNS = [
    re.compile(r"feeds/videos\.xml\?channel_id=(UC[0-9A-Za-z_-]{22})"),
    re.compile(r'"externalId":"(UC[0-9A-Za-z_-]{22})"'),
    re.compile(r'<meta itemprop="identifier" content="(UC[0-9A-Za-z_-]{22})"'),
]


def resolve_channel_id(handle: str) -> str | None:
    resp = _get(f"https://www.youtube.com/{handle}",
                headers={"User-Agent": "Mozilla/5.0", "Cookie": "CONSENT=YES+1"})
    for pat in _CHANNEL_PATTERNS:
        m = pat.search(resp.text)
        if m:
            return m.group(1)
    return None


def fetch_youtube(src: dict, ctx: dict) -> list[dict]:
    cache: dict = ctx.setdefault("channel_ids", {})
    channel_id = src.get("channel_id") or cache.get(src["handle"])
    if not channel_id:
        channel_id = resolve_channel_id(src["handle"])
        if not channel_id:
            raise RuntimeError(f"could not resolve YouTube handle {src['handle']}")
    cache[src["handle"]] = channel_id

    content = None
    for attempt in range(3):  # the feed endpoint sometimes returns 404 briefly
        try:
            content = _get(f"https://www.youtube.com/feeds/videos.xml?channel_id={channel_id}").content
            break
        except requests.HTTPError:
            if attempt == 2:
                raise
            time.sleep(3)
    parsed = parse_feed_bytes(content)
    if not parsed:
        raise RuntimeError(f"YouTube feed for {src['handle']} ({channel_id}) returned no videos")
    items = []
    for it in parsed:
        if "#shorts" in it["title"].lower() or "/shorts/" in it["url"]:
            continue
        items.append(it)
    return items


FETCHERS = {
    "rss": fetch_rss,
    "hn": fetch_hn,
    "hf_trending": fetch_hf_trending,
    "openrouter": fetch_openrouter,
    "youtube": fetch_youtube,
}
