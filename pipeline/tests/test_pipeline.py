"""Offline tests for the Eosyn pipeline. Run: python -m unittest discover pipeline/tests"""
from __future__ import annotations

import json
import os
import sys
import tempfile
import unittest
from datetime import timedelta
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import articles as A  # noqa: E402
import build_news  # noqa: E402
import fetchers  # noqa: E402
import processing as P  # noqa: E402
import summarize as S  # noqa: E402

NOW = fetchers.now_utc()

RSS = b"""<?xml version="1.0"?><rss version="2.0"><channel><title>t</title>
<item><title>OpenAI launches GPT-7 reasoning model for students</title><link>https://example.com/gpt7?utm_source=x</link>
<pubDate>%s</pubDate><description>&lt;p&gt;OpenAI released GPT-7, a new model.&lt;/p&gt;</description></item>
<item><title>Best pizza in town</title><link>https://example.com/pizza</link><pubDate>%s</pubDate><description>Food</description></item>
</channel></rss>"""


def rfc822(dt):
    return dt.strftime("%a, %d %b %Y %H:%M:%S +0000").encode()


def raw(title, url, hours_ago=1, desc="", engagement=0.0):
    return {"title": title, "url": url, "published": NOW - timedelta(hours=hours_ago),
            "description": desc, "image": None, "engagement": engagement}


CONFIG = json.loads((Path(__file__).resolve().parents[1] / "sources.json").read_text())
LEADERS = P.build_leader_re(CONFIG["leaders"])
P.configure_logos(CONFIG)


class TestRules(unittest.TestCase):
    def test_ai_filter(self):
        self.assertTrue(P.is_ai_related("Startup raises $20M to build AI tutors"))
        self.assertTrue(P.is_ai_related("Nvidia unveils new chips"))
        self.assertFalse(P.is_ai_related("Said the chair was comfortable"))  # 'ai' inside words
        self.assertFalse(P.is_ai_related("Best pizza in town"))

    def test_categorize(self):
        src = {"id": "tc", "name": "TechCrunch", "trust": "press", "categories": ["updates"]}
        it = P.normalize(raw("Elon Musk's xAI raises $10 billion in Series E", "https://a.com/1"), src, LEADERS, NOW)
        self.assertEqual(it["categories"], {"updates", "leaders", "startups"})
        self.assertEqual(it["leaders"], ["Elon Musk"])
        it = P.normalize(raw("Moonshot releases Kimi K3, an open-weights model", "https://a.com/2"), src, LEADERS, NOW)
        self.assertIn("models", it["categories"])

    def test_age_window(self):
        src = {"id": "x", "name": "X", "trust": "press", "categories": ["updates"]}
        self.assertIsNone(P.normalize(raw("AI news", "https://a.com/old", hours_ago=100), src, LEADERS, NOW))
        pod = {"id": "y", "name": "Y", "trust": "press", "categories": ["podcasts"]}
        self.assertIsNotNone(P.normalize(raw("Episode 1", "https://yt.com/1", hours_ago=100), pod, LEADERS, NOW))

    def test_dedupe_prefers_primary(self):
        press = {"id": "p", "name": "Press", "trust": "press", "categories": ["updates"]}
        prim = {"id": "o", "name": "OpenAI", "trust": "primary", "categories": ["updates"]}
        a = P.normalize(raw("OpenAI launches GPT-7 reasoning model today", "https://press.com/a"), press, LEADERS, NOW)
        b = P.normalize(raw("OpenAI launches GPT-7 reasoning model", "https://openai.com/gpt7"), prim, LEADERS, NOW)
        c = P.normalize(raw("Totally different story about Nvidia GPUs", "https://press.com/b"), press, LEADERS, NOW)
        out = P.dedupe([a, b, c])
        self.assertEqual(len(out), 2)
        top = [o for o in out if "openai.com" in o["url"]][0]
        self.assertEqual(top["also_covered_by"][0]["source"], "Press")

    def test_leaders_title_only_and_week_window(self):
        src = {"id": "v", "name": "Verge", "trust": "press", "categories": ["updates"]}
        it = P.normalize(raw("Our favorite gadgets of 2026", "https://v.com/1", desc="Elon Musk said things"), src, LEADERS, NOW)
        self.assertNotIn("leaders", it["categories"])
        it = P.normalize(raw("Sam Altman on the future of AI", "https://v.com/2", hours_ago=120), src, LEADERS, NOW)
        self.assertIn("leaders", it["categories"])

    def test_primary_kept_for_a_week(self):
        prim = {"id": "o", "name": "OpenAI", "trust": "primary", "categories": ["updates"]}
        self.assertIsNotNone(P.normalize(raw("Introducing a new tool", "https://openai.com/x", hours_ago=120), prim, LEADERS, NOW))

    def test_discussion_threads_dropped(self):
        hn = {"id": "hn", "name": "Hacker News", "trust": "community", "categories": ["updates"], "ai_filter": True}
        self.assertIsNone(P.normalize(raw("Ask HN: Future of AI?", "https://news.ycombinator.com/item?id=1"), hn, LEADERS, NOW))

    def test_trust_beats_popularity_and_source_cap(self):
        hn = {"id": "hn", "name": "Hacker News", "trust": "community", "categories": ["updates"]}
        prim = {"id": "o", "name": "OpenAI", "trust": "primary", "categories": ["updates"]}
        topics = ["robots", "chips", "tutors", "search", "coding", "music", "video", "health"]
        items = [P.normalize(raw(f"AI {w} essay sparks debate", f"https://blog{i}.com", engagement=3.2), hn, LEADERS, NOW)
                 for i, w in enumerate(topics)]
        items.append(P.normalize(raw("Introducing our new reasoning tool", "https://openai.com/t", hours_ago=24), prim, LEADERS, NOW))
        out = P.rank_and_cap(P.dedupe(items), ["updates"], NOW)
        self.assertEqual(out[0]["source"], "OpenAI")
        self.assertEqual(sum(1 for o in out if o["source"] == "Hacker News"), P.PER_SOURCE_CAP)

    def test_fresh_news_beats_old_official_post(self):
        press = {"id": "p", "name": "Press", "trust": "press", "categories": ["updates"]}
        prim = {"id": "o", "name": "OpenAI", "trust": "primary", "categories": ["updates"]}
        old = P.normalize(raw("Introducing our new reasoning tool", "https://openai.com/t", hours_ago=96), prim, LEADERS, NOW)
        fresh = P.normalize(raw("Startup ships AI tutor for schools", "https://press.com/t", hours_ago=3), press, LEADERS, NOW)
        self.assertGreater(P.score(fresh, NOW), P.score(old, NOW))

    def test_description_prefers_longer_content(self):
        feed = b"""<?xml version="1.0"?><rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/"><channel><title>t</title>
<item><title>Gemini news</title><link>https://g.com/1</link><description>Logo on a blue background</description>
<content:encoded>&lt;p&gt;Google today released a new Gemini model that is faster and better at code.&lt;/p&gt;</content:encoded></item></channel></rss>"""
        self.assertTrue(fetchers.parse_feed_bytes(feed)[0]["description"].startswith("Google today released"))

    def test_logo_from_company_in_headline(self):
        press = {"id": "tc", "name": "TechCrunch", "type": "rss", "trust": "press", "categories": ["updates"]}
        it = P.normalize(raw("Why Google's Gemini beats OpenAI on maths", "https://techcrunch.com/x"), press, LEADERS, NOW)
        self.assertEqual(it["company"], "Google")
        self.assertIn("domain=google.com", it["logo"])
        it = P.normalize(raw("Anthropic launches Claude 6 for students", "https://techcrunch.com/y"), press, LEADERS, NOW)
        self.assertIn("domain=anthropic.com", it["logo"])

    def test_logo_falls_back_to_source_and_orgs(self):
        press = {"id": "tc", "name": "TechCrunch", "type": "rss", "trust": "press", "categories": ["updates"]}
        it = P.normalize(raw("The quiet rise of AI tutors", "https://techcrunch.com/z"), press, LEADERS, NOW)
        self.assertIsNone(it["company"])
        self.assertIn("domain=techcrunch.com", it["logo"])
        hf = {"id": "hf", "name": "Hugging Face Trending", "type": "hf_trending", "trust": "community", "categories": ["models"]}
        it = P.normalize(raw("deepseek-ai/DeepSeek-V5 is trending", "https://huggingface.co/deepseek-ai/DeepSeek-V5"), hf, LEADERS, NOW)
        self.assertIn("domain=deepseek.com", it["logo"])
        yt = {"id": "yt", "name": "Lex Fridman", "type": "youtube", "trust": "press", "categories": ["podcasts"]}
        r = raw("Episode 500: the future of robots", "https://youtube.com/watch?v=1")
        r["image"] = "https://i.ytimg.com/vi/1/hqdefault.jpg"
        self.assertEqual(P.normalize(r, yt, LEADERS, NOW)["logo"], "https://i.ytimg.com/vi/1/hqdefault.jpg")

    def test_meta_word_is_case_sensitive(self):
        self.assertIsNone(P.find_company("A meta-analysis of tutoring studies"))
        self.assertEqual(P.find_company("Meta releases Llama 5")[0], "Meta")

    def test_canonical_url(self):
        self.assertEqual(P.canonical_url("http://www.x.com/a/?utm_source=1&id=2"), "https://x.com/a?id=2")

    def test_rss_parse(self):
        items = fetchers.parse_feed_bytes(RSS % (rfc822(NOW), rfc822(NOW)))
        self.assertEqual(len(items), 2)
        self.assertEqual(items[0]["description"], "OpenAI released GPT-7, a new model.")


class TestSummaries(unittest.TestCase):
    def items(self):
        return [{"id": f"id{i}", "title": f"T{i}", "source": "S", "description": f"Desc {i}. More."} for i in range(3)]

    def test_no_key_uses_excerpt(self):
        with mock.patch.dict(os.environ, {"GEMINI_API_KEY": "", "GROQ_API_KEY": ""}):
            items = self.items()
            stats = S.summarize(items, {}, log=lambda *_: None)
        self.assertEqual(stats["excerpt"], 3)
        self.assertEqual(items[0]["summary"], "Desc 0. More.")

    def test_no_key_quotes_only_the_start_of_the_article(self):
        items = self.items()
        items[0]["article"] = "\n".join(f"Sentence number {n} of a long article about AI models." for n in range(200))
        with mock.patch.dict(os.environ, {"GEMINI_API_KEY": "", "GROQ_API_KEY": ""}):
            S.summarize(items, {}, log=lambda *_: None)
        self.assertTrue(items[0]["summary"].startswith("Desc 0. More. Sentence number 0"))
        self.assertTrue(items[0]["details"].startswith("Sentence number"))
        self.assertNotIn(items[0]["details"][:30], items[0]["summary"])
        self.assertLess(len(items[0]["summary"] + items[0]["details"]), 1000)
        self.assertEqual(items[1]["details"], "")

    def test_source_text_skips_points_and_repeats(self):
        art = "OpenAI released a model today and it is available to everyone."
        self.assertEqual(S.source_text({"source_id": "hackernews", "description": "90 points", "article": art}), art)
        self.assertEqual(S.source_text({"description": art, "article": art + " More."}), art + " More.")

    def test_only_new_stories_are_read(self):
        items, seen = self.items(), []
        prev = {"id0": {"summary": "s", "details": "d", "summary_by": "gemini", "summary_version": S.SUMMARY_VERSION}}
        with mock.patch.dict(os.environ, {"GEMINI_API_KEY": "", "GROQ_API_KEY": ""}):
            S.summarize(items, prev, log=lambda *_: None, read_articles=lambda t: seen.extend(i["id"] for i in t))
        self.assertEqual(seen, ["id1", "id2"])
        self.assertEqual(items[0]["details"], "d")

    def test_clean_article_drops_headings_and_menus(self):
        body = "The company released a new model on Tuesday, and it is free for students."
        self.assertEqual(A.clean_article(f"Menu\nA heading without a full stop that is quite long indeed\n{body}"), body)

    def test_unreadable_article_is_not_fatal(self):
        items = [{"id": "x", "url": "https://example.com/a", "categories": {"updates"}}]
        with mock.patch.object(A.requests, "get", side_effect=A.requests.ConnectionError):
            A.add_article_text(items, log=lambda *_: None)
        self.assertEqual(items[0]["article"], "")

    def test_reuse_and_gemini(self):
        items = self.items()
        prev = {"id0": {"summary": "old", "summary_by": "gemini", "summary_version": S.SUMMARY_VERSION}}
        fake = {"summaries": [{"id": "id1", "summary": "AI one", "details": "First.\n\nSecond."}, {"id": "id2", "summary": "AI two"}]}
        with mock.patch.dict(os.environ, {"GEMINI_API_KEY": "k", "GROQ_API_KEY": ""}), \
             mock.patch.object(S, "_gemini", return_value=S._parse(json.dumps(fake))):
            stats = S.summarize(items, prev, log=lambda *_: None)
        self.assertEqual(stats, {"reused": 1, "gemini": 2, "groq": 0, "excerpt": 0})
        self.assertEqual(items[0]["summary"], "old")
        self.assertEqual(items[1]["summary_version"], S.SUMMARY_VERSION)
        self.assertEqual(items[1]["details"], "First.\n\nSecond.")
        self.assertEqual(items[2]["details"], "")

    def test_old_style_summary_is_rewritten(self):
        items = self.items()
        prev = {"id0": {"summary": "short old one", "summary_by": "gemini"}}  # no version = old style
        with mock.patch.dict(os.environ, {"GEMINI_API_KEY": "k", "GROQ_API_KEY": ""}), \
             mock.patch.object(S, "_gemini", return_value={i: {"summary": t, "details": ""} for i, t in (("id0", "new paragraph"), ("id1", "b"), ("id2", "c"))}):
            stats = S.summarize(items, prev, log=lambda *_: None)
        self.assertEqual(stats["reused"], 0)
        self.assertEqual(items[0]["summary"], "new paragraph")

    def test_fallback_to_groq(self):
        items = self.items()
        err = S.requests.HTTPError(response=mock.Mock(status_code=500))
        with mock.patch.dict(os.environ, {"GEMINI_API_KEY": "k", "GROQ_API_KEY": "g"}), \
             mock.patch.object(S, "_gemini", side_effect=err), \
             mock.patch.object(S, "_groq", return_value={f"id{n}": {"summary": f"g{n}", "details": ""} for n in range(3)}):
            stats = S.summarize(items, {}, log=lambda *_: None)
        self.assertEqual(stats["groq"], 3)


class TestEndToEnd(unittest.TestCase):
    def test_run(self):
        def fake_rss(src, ctx):
            return fetchers.parse_feed_bytes(RSS % (rfc822(NOW), rfc822(NOW)))

        def fake_hn(src, ctx):
            return [raw("Show HN: Open-source AI agent framework", "https://github.com/x/agent", engagement=2.3),
                    raw("Why I like gardening", "https://garden.com")]

        def fake_yt(src, ctx):
            ctx["channel_ids"][src["handle"]] = "UC" + "x" * 22
            return [raw(f"{src['name']}: Jensen Huang on the future of AI", f"https://youtube.com/watch?v={src['id']}", 30),
                    raw("Quick tip #shorts", "https://youtube.com/shorts/1")]

        def fake_empty(src, ctx):
            raise RuntimeError("offline")

        fakes = {"rss": fake_rss, "hn": fake_hn, "youtube": fake_yt, "hf_trending": fake_empty, "openrouter": fake_empty}
        with tempfile.TemporaryDirectory() as d, \
             mock.patch.dict(build_news.FETCHERS, fakes), \
             mock.patch.object(build_news, "add_article_text"), \
             mock.patch.dict(os.environ, {"GEMINI_API_KEY": "", "GROQ_API_KEY": ""}), \
             mock.patch("builtins.print"):
            out = build_news.run(f"{d}/news.json", str(Path(build_news.HERE) / "sources.json"), {}, 20)
            on_disk = json.loads(Path(f"{d}/news.json").read_text())
        self.assertEqual(on_disk["version"], 1)
        titles = [i["title"] for i in out["items"]]
        self.assertTrue(any("GPT-7" in t for t in titles))
        self.assertFalse(any("gardening" in t for t in titles))
        self.assertFalse(any("#shorts" in t for t in titles))
        gpt = [i for i in out["items"] if "GPT-7" in i["title"]][0]
        self.assertIn("models", gpt["categories"])
        pods = [i for i in out["items"] if "podcasts" in i["categories"]]
        self.assertTrue(pods and all("leaders" in p["categories"] for p in pods))
        bad = [s for s in out["sources_status"] if not s["ok"]]
        self.assertEqual({s["id"] for s in bad}, {"hf_trending", "openrouter"})


if __name__ == "__main__":
    unittest.main()
