# Developing Eosyn

[← Back to the README](../README.md)

## How it works

```
GitHub Actions (every 3 hours, free)
  pipeline/build_news.py
    fetch trusted sources  →  AI-topic filter  →  categorize  →  de-duplicate  →  rank  →  short text
                                                                                    │
                                                    site/news.json  →  GitHub Pages ┘
                                                                          │
                                         Eosyn app (Flutter, macOS + Windows) reads news.json
```

- **Sources** live in `pipeline/sources.json` (an allowlist). Add or remove sources there.
- **Summaries** in the feed are a short quote from the start of each article. Fuller AI summaries are written in the
  app with the user's own API key. This repo needs no API key and must not contain one.
- **Show more** opens a longer explanation under a story. For the longer text, the pipeline reads the article itself
  (where the site's robots.txt allows it); the full article text is never published.
- **Broken sources** are skipped, not fatal. Every run reports which sources worked in
  `news.json → sources_status`.

## Run the news pipeline

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r pipeline/requirements.txt
python -m unittest discover pipeline/tests
python pipeline/build_news.py --out site/news.json
```

The output lists every source as `[ok ]` or `[ERR]`. To see the news in your browser, run
`cd site && python3 -m http.server 8000` and open http://localhost:8000.

## Run the app

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50.3. On a Mac you also need Xcode and CocoaPods; on
Windows, Visual Studio with C++ desktop development.

```bash
cd app
flutter pub get
flutter run -d macos      # or: -d windows
flutter test test/app_test.dart test/ai_test.dart
```

Share only **release** builds: debug and profile builds let other programs read the app's memory, including the AI key.

## GitHub setup (for a fork)

1. **Settings → Pages → Build and deployment → Source: GitHub Actions**
2. **Actions → Update news → Run workflow**

The website (`site/index.html`), a simple news reader (`site/preview/`) and the news are then published together at `https://<your-name>.github.io/<repo>/`. The news updates every 3 hours. Website changes go live with the next
**Update news** run.

- Keep the repo **public**, so Actions and Pages stay free.
- GitHub pauses scheduled workflows in repos with no activity for 60 days. Any push, or one click on "Enable workflow" in
  the Actions tab, turns it back on.

## Release the app

1. **Try the builds:** on github.com, **Actions → Release app → Run workflow**. The Mac and Windows files appear
   at the bottom of the finished run.
2. **Publish:** set the version in `app/pubspec.yaml`, push, then push a tag with the same number:

   ```bash
   git tag v0.1.0
   git push origin v0.1.0
   ```

3. Open **Releases** on github.com, test the files in the new draft, and click **Publish release**.

The app has no paid developer signature, so the first time it is opened:
- **Mac:** open it once, then go to **System Settings → Privacy & Security → Open Anyway**.
- **Windows:** in the blue SmartScreen window, click **More info → Run anyway**.

## news.json format (version 1)

```json
{
  "version": 1,
  "generated_at": "2026-12-21T09:17:00Z",
  "categories": [{"id": "updates", "name": "AI Updates"}],
  "items": [{
    "id": "a1b2c3…", "title": "…", "url": "…", "source": "TechCrunch",
    "trust": "primary | press | community",
    "published": "2026-12-21T08:00:00Z",
    "categories": ["updates", "models"], "leaders": ["Sam Altman"],
    "summary": "…", "details": "longer text for Show more, or empty", "summary_by": "excerpt",
    "image": null, "score": 6.4,
    "also_covered_by": [{"source": "The Verge", "url": "…"}]
  }],
  "sources_status": [{"id": "openai", "ok": true, "fetched": 10, "kept": 4, "error": null}]
}
```
