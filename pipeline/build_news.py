"""Build news.json for the Eosyn app.

Usage:
    python pipeline/build_news.py --out site/news.json

Environment (all optional):
    GEMINI_API_KEY / GROQ_API_KEY   free AI summaries (see summarize.py)
    PREVIOUS_NEWS_URL               last published news.json, to reuse summaries
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from concurrent.futures import ThreadPoolExecutor
from datetime import timezone
from pathlib import Path

import requests

sys.path.insert(0, str(Path(__file__).resolve().parent))

from articles import add_article_text  # noqa: E402
from fetchers import FETCHERS, now_utc  # noqa: E402
from processing import build_leader_re, configure_logos, dedupe, normalize, rank_and_cap, to_public  # noqa: E402
from summarize import summarize  # noqa: E402

HERE = Path(__file__).resolve().parent


def load_previous(url: str | None, path: str | None) -> dict:
    try:
        if path and Path(path).exists():
            return json.loads(Path(path).read_text())
        if url:
            resp = requests.get(url, timeout=20)
            if resp.ok:
                return resp.json()
    except Exception as e:
        print(f"previous news.json not loaded: {e}")
    return {}


def run(out_path: str, sources_path: str, previous: dict, per_category: int) -> dict:
    config = json.loads(Path(sources_path).read_text())
    category_order = [c["id"] for c in config["categories"]]
    leader_res = build_leader_re(config["leaders"])
    configure_logos(config)
    now = now_utc()
    ctx = {"channel_ids": dict(previous.get("meta", {}).get("channel_ids", {}))}

    def fetch(src):
        fn = FETCHERS.get(src["type"])
        if not fn:
            return src, [], f"unknown source type {src['type']}"
        try:
            return src, fn(src, ctx), None
        except Exception as e:
            return src, [], f"{type(e).__name__}: {e}"[:200]

    with ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(fetch, config["sources"]))

    status, normalized = [], []
    for src, raw_items, err in results:
        kept = [n for n in (normalize(r, src, leader_res, now) for r in raw_items) if n]
        normalized.extend(kept)
        status.append({"id": src["id"], "name": src["name"], "ok": err is None,
                       "fetched": len(raw_items), "kept": len(kept), "error": err})
        mark = "ok " if err is None else "ERR"
        print(f"[{mark}] {src['name']:<30} fetched {len(raw_items):>3}, kept {len(kept):>3}" + (f"  {err}" if err else ""))

    merged = dedupe(normalized)
    final = rank_and_cap(merged, category_order, now, per_category=per_category)
    print(f"items: {len(normalized)} kept -> {len(merged)} after dedupe -> {len(final)} published")

    prev_items = {i["id"]: i for i in previous.get("items", [])}
    stats = summarize(final, prev_items, read_articles=add_article_text)
    print(f"summaries: {stats}")

    out = {
        "version": 1,
        "generated_at": now.astimezone(timezone.utc).isoformat().replace("+00:00", "Z"),
        "categories": config["categories"],
        "items": [to_public(i, category_order) for i in final],
        "meta": {"channel_ids": ctx["channel_ids"], "summary_stats": stats},
        "sources_status": status,
    }
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    Path(out_path).write_text(json.dumps(out, ensure_ascii=False, indent=1))
    print(f"wrote {out_path}")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="site/news.json")
    ap.add_argument("--sources", default=str(HERE / "sources.json"))
    ap.add_argument("--previous", help="local previous news.json (default: PREVIOUS_NEWS_URL)")
    ap.add_argument("--per-category", type=int, default=20)
    args = ap.parse_args()
    previous = load_previous(os.environ.get("PREVIOUS_NEWS_URL"), args.previous or args.out)
    out = run(args.out, args.sources, previous, args.per_category)
    if not out["items"]:
        print("ERROR: no items produced", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
