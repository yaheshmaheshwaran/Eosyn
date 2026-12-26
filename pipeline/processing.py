"""Filtering, categorizing, de-duplicating and ranking news items."""
from __future__ import annotations

import hashlib
import math
import re
from datetime import datetime, timedelta, timezone
from urllib.parse import parse_qsl, urlencode, urlsplit, urlunsplit

TRUST_WEIGHT = {"primary": 3.5, "press": 2.0, "community": 1.0}

PRIMARY_MAX_AGE_HOURS = 168   # official blogs post rarely: keep a week
LEADER_MAX_AGE_HOURS = 168    # news about a leader stays a week
PER_SOURCE_CAP = 5            # max items from one source in one category
_DISCUSSION = re.compile(r"^(ask hn|tell hn|poll|launch hn)\b", re.IGNORECASE)

DEFAULT_MAX_AGE_HOURS = {"podcasts": 240}  # everything else: 72h
NEWS_MAX_AGE_HOURS = 72

# --- keyword rules ---------------------------------------------------------

_AI_CASE_SENSITIVE = re.compile(r"\b(AI|A\.I\.|AGI|LLMs?|GPUs?|ML)\b")
_AI_WORDS = re.compile(
    r"\b(artificial intelligence|machine learning|deep learning|neural net\w*|"
    r"generative|gen ?ai|chatgpt|gpt[-\w.]*|openai|anthropic|claude|gemini|deepmind|"
    r"llama|mistral|qwen|deepseek|kimi|grok|xai|perplexity|hugging ?face|copilot|"
    r"transformer|diffusion model|chatbot|agentic|ai agents?|foundation model|"
    r"multimodal|large language|language model|robotics?|humanoid|nvidia|"
    r"inference|fine-?tun\w+|reasoning model|open[- ]weights?)\b",
    re.IGNORECASE,
)

_STARTUP_RE = re.compile(
    r"\b(raises?|raised|funding|series [a-f]\b|seed round|pre-seed|valuation|valued at|"
    r"acquires?|acquired|acquisition|ipo|startup|start-up|unicorn|venture|backed|"
    r"investment|invests?|revenue|layoffs?)\b|\$\d+(\.\d+)?\s?(m|b|million|billion)\b",
    re.IGNORECASE,
)

_MODEL_RE = re.compile(
    r"\b(releases?|released|launch(es|ed)?|unveils?|unveiled|introduc(es|ed|ing)|"
    r"open[- ]sources?|debuts?|announces?|ships?)\b.{0,60}\b(models?|llms?)\b|"
    r"\b(gpt-\d[\w.]*|gemini \d[\w.]*|claude \w+ \d[\w.]*|llama \d[\w.]*|qwen ?\d[\w.]*|"
    r"deepseek[- ][vr]\d[\w.]*|kimi[- ]k\d[\w.]*|grok[- ]\d[\w.]*|mistral \w+ \d[\w.]*)\b",
    re.IGNORECASE,
)


def is_ai_related(text: str) -> bool:
    return bool(_AI_CASE_SENSITIVE.search(text) or _AI_WORDS.search(text))


def build_leader_re(leaders: list[dict]) -> list[tuple[str, re.Pattern]]:
    out = []
    for leader in leaders:
        alts = "|".join(re.escape(a) for a in leader["aliases"])
        out.append((leader["name"], re.compile(rf"\b({alts})\b")))
    return out


def find_leaders(text: str, leader_res) -> list[str]:
    return [name for name, pat in leader_res if pat.search(text)]


# --- logos -----------------------------------------------------------------

LOGO_URL = "https://www.google.com/s2/favicons?domain={domain}&sz=128"
_EXTRA_ORG_DOMAINS = {  # OpenRouter provider ids that differ from Hugging Face org names
    "anthropic": "anthropic.com", "x-ai": "x.ai", "qwen": "qwen.ai", "deepseek": "deepseek.com",
    "cohere": "cohere.com", "amazon": "amazon.com", "perplexity": "perplexity.ai", "meta": "meta.com",
    "nousresearch": "nousresearch.com", "inception": "inceptionlabs.ai", "z-ai": "z.ai", "minimax": "minimax.io",
}
_companies: list[tuple[str, str, re.Pattern]] = []
_org_domains: dict[str, str] = {}


def configure_logos(config: dict) -> None:
    """Load the company list and org->domain map from sources.json."""
    _companies.clear()
    for c in config.get("companies", []):
        pattern = re.compile(r"\b(" + "|".join(c["aliases"]) + r")\b")
        _companies.append((c["name"], c["domain"], pattern))
    _org_domains.clear()
    _org_domains.update({k.lower(): v for k, v in _EXTRA_ORG_DOMAINS.items()})
    _org_domains.update({k.lower(): v for k, v in config.get("hf_orgs", {}).items()})


def find_company(title: str) -> tuple[str, str] | None:
    """The company named earliest in the headline, e.g. 'Google' in "Google's Gemini ..."."""
    best = None
    for name, domain, pat in _companies:
        m = pat.search(title)
        if m and (best is None or m.start() < best[0]):
            best = (m.start(), name, domain)
    return (best[1], best[2]) if best else None


def pick_logo(raw: dict, src: dict) -> tuple[str, str, str | None]:
    """Returns (logo_url, logo_name, company)."""
    company = find_company(raw["title"])
    if company:
        return LOGO_URL.format(domain=company[1]), company[0], company[0]
    host = urlsplit(raw["url"]).netloc.lower().removeprefix("www.")
    if src.get("type") in ("hf_trending", "openrouter"):
        parts = urlsplit(raw["url"]).path.strip("/").split("/")
        org = parts[0].lower() if parts and parts[0] else ""
        domain = _org_domains.get(org)
        if domain:
            return LOGO_URL.format(domain=domain), org, None
        return LOGO_URL.format(domain=host), src["name"], None
    if src.get("type") == "youtube" and raw.get("image"):
        return raw["image"], src["name"], None  # video thumbnail
    return LOGO_URL.format(domain=host or "news.google.com"), src["name"], None


# --- URL / id helpers ------------------------------------------------------

_TRACKING = re.compile(r"^(utm_|ref$|ref_|fbclid|gclid|mc_|cmpid|source$)")


def canonical_url(url: str) -> str:
    parts = urlsplit(url.strip())
    host = parts.netloc.lower().removeprefix("www.")
    query = urlencode([(k, v) for k, v in parse_qsl(parts.query) if not _TRACKING.match(k.lower())])
    path = parts.path.rstrip("/") or "/"
    return urlunsplit(("https", host, path, query, ""))


def item_id(url: str) -> str:
    return hashlib.sha1(canonical_url(url).encode()).hexdigest()[:16]


_STOP = set("""a an the and or of to in on for with at by from is are was were be been this that
it its as into about after over new how why what who will can says said just more than up out
your you we our their they his her not now""".split())
_WORD = re.compile(r"[a-z0-9][a-z0-9.\-]+")


def title_tokens(title: str) -> set[str]:
    return {w for w in _WORD.findall(title.lower()) if len(w) > 2 and w not in _STOP}


def similar(a: set[str], b: set[str]) -> bool:
    if len(a) < 4 or len(b) < 4:
        return False
    return len(a & b) / len(a | b) >= 0.65


# --- pipeline steps --------------------------------------------------------

def normalize(raw: dict, src: dict, leader_res, now: datetime) -> dict | None:
    """Apply source rules to one raw item. Returns None if it should be dropped."""
    text = f"{raw['title']} {raw.get('description', '')}"
    if "#shorts" in raw["title"].lower() or "/shorts/" in raw["url"]:
        return None  # YouTube Shorts are not podcasts
    if _DISCUSSION.match(raw["title"]):
        return None  # forum discussion threads are not news
    if src.get("ai_filter") and not is_ai_related(text):
        return None

    published = raw.get("published") or now
    cats = set(src.get("categories", []))
    max_age = src.get("max_age_hours")
    # Leaders are matched in the title only: a passing mention in the text is not "news from" them.
    leaders = find_leaders(raw["title"], leader_res)
    if max_age is None:
        max_age = max([DEFAULT_MAX_AGE_HOURS.get(c, NEWS_MAX_AGE_HOURS) for c in cats] or [NEWS_MAX_AGE_HOURS])
        if src.get("trust") == "primary":
            max_age = max(max_age, PRIMARY_MAX_AGE_HOURS)
        if leaders:
            max_age = max(max_age, LEADER_MAX_AGE_HOURS)
    if now - published > timedelta(hours=max_age):
        return None
    if published > now + timedelta(hours=1):
        published = now

    if "podcasts" not in cats:  # podcasts stay podcasts; news gets extra tags
        if leaders:
            cats.add("leaders")
        if _STARTUP_RE.search(raw["title"]) and is_ai_related(text):
            cats.add("startups")
        if _MODEL_RE.search(raw["title"]):
            cats.add("models")
    elif leaders:
        cats.add("leaders")  # e.g. a podcast interview with Jensen Huang

    logo, logo_name, company = pick_logo(raw, src)
    return {
        "id": item_id(raw["url"]),
        "logo": logo,
        "logo_name": logo_name,
        "company": company,
        "title": raw["title"],
        "url": raw["url"],
        "source": src["name"],
        "source_id": src["id"],
        "trust": src.get("trust", "press"),
        "published": published,
        "categories": cats,
        "leaders": leaders,
        "description": raw.get("description", ""),
        "image": raw.get("image"),
        "engagement": float(raw.get("engagement") or 0.0),
        "also_covered_by": [],
        "_tokens": title_tokens(raw["title"]),
    }


def dedupe(items: list[dict]) -> list[dict]:
    """Merge items that point to the same URL or have near-identical titles."""
    # Higher trust first so the representative is the most trustworthy copy.
    items = sorted(items, key=lambda i: (-TRUST_WEIGHT[i["trust"]], i["published"]))
    kept: list[dict] = []
    by_url: dict[str, dict] = {}
    for it in items:
        key = canonical_url(it["url"])
        match = by_url.get(key)
        if match is None:
            for k in kept:
                if similar(k["_tokens"], it["_tokens"]):
                    match = k
                    break
        if match is None:
            kept.append(it)
            by_url[key] = it
            continue
        if match["url"] != it["url"] or match["source"] != it["source"]:
            if it["source"] != match["source"] and all(c["source"] != it["source"] for c in match["also_covered_by"]):
                match["also_covered_by"].append({"source": it["source"], "url": it["url"]})
        match["categories"] |= it["categories"]
        match["leaders"] = sorted(set(match["leaders"]) | set(it["leaders"]))
        match["engagement"] = max(match["engagement"], it["engagement"])
        if not match["image"] and it["image"]:
            match["image"] = it["image"]
        if len(it["description"]) > len(match["description"]):
            match["description"] = it["description"]
        by_url[key] = match
    return kept


def score(item: dict, now: datetime) -> float:
    age_h = max((now - item["published"]).total_seconds() / 3600, 0)
    coverage = min(len(item["also_covered_by"]), 4) * 0.75
    recency = 3.0 * math.exp(-age_h / 36)  # a daily app: fresh news matters most
    popularity = min(item["engagement"], 3.0) * 0.25  # popularity helps, but never beats trust
    return round(TRUST_WEIGHT[item["trust"]] + coverage + popularity + recency, 3)


def rank_and_cap(items: list[dict], categories: list[str], now: datetime, per_category: int = 20) -> list[dict]:
    for it in items:
        it["score"] = score(it, now)
    items.sort(key=lambda i: -i["score"])
    chosen: dict[str, dict] = {}
    for cat in categories:
        count = 0
        per_source: dict[str, int] = {}
        for it in items:
            if cat in it["categories"]:
                if per_source.get(it["source"], 0) >= PER_SOURCE_CAP:
                    continue
                per_source[it["source"]] = per_source.get(it["source"], 0) + 1
                chosen[it["id"]] = it
                count += 1
                if count >= per_category:
                    break
    return sorted(chosen.values(), key=lambda i: -i["score"])


def to_public(item: dict, category_order: list[str]) -> dict:
    return {
        "id": item["id"],
        "title": item["title"],
        "url": item["url"],
        "source": item["source"],
        "trust": item["trust"],
        "published": item["published"].astimezone(timezone.utc).isoformat().replace("+00:00", "Z"),
        "categories": [c for c in category_order if c in item["categories"]],
        "leaders": item["leaders"],
        "summary": item.get("summary", ""),
        "details": item.get("details", ""),
        "summary_by": item.get("summary_by", "excerpt"),
        "summary_version": item.get("summary_version", 0),
        "logo": item["logo"],
        "logo_name": item["logo_name"],
        "company": item["company"],
        "image": item["image"],
        "score": item["score"],
        "also_covered_by": item["also_covered_by"][:5],
    }
