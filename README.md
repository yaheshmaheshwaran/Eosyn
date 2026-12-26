# Eosyn — Daily AI news on your desktop

Eosyn collects AI news from trusted sources and shows it in a desktop app and widget for macOS and Windows.

**Five toggles:** AI Updates · Industry Leaders · New Models · Startups & Business · Podcasts

## How it works

```
GitHub Actions (every 3 hours, free)
  pipeline/build_news.py
    fetch trusted sources  →  AI filter  →  categorize  →  de-duplicate  →  rank  →  short text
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

## 1. Test it on your Mac (optional, ~2 minutes)

```bash
cd "/Users/yaheshsmac/Documents/Daily news app"
python3 -m venv .venv
source .venv/bin/activate
pip install -r pipeline/requirements.txt
python -m unittest discover pipeline/tests
python pipeline/build_news.py --out site/news.json
```

The output lists every source as `[ok ]` or `[ERR]`. To see the news in your browser:

```bash
cd site && python3 -m http.server 8000
```

Then open http://localhost:8000. Press Ctrl+C in Terminal to stop the server.

## 2. GitHub setup

After the code is pushed to the **Eosyn** repo, on github.com:

1. **Settings → Pages → Build and deployment → Source: GitHub Actions**
2. **Actions → Update news → Run workflow** (the first run takes about 2–3 minutes)

Your news is then live at:
- Web preview: https://yaheshmaheshwaran.github.io/Eosyn/
- Data for the app: https://yaheshmaheshwaran.github.io/Eosyn/news.json

After that it updates by itself every 3 hours.

**Notes**
- Keep the repo **public**, so Actions and Pages stay free.
- GitHub pauses scheduled workflows in repos with no activity for 60 days. Any push, or one
  click on "Enable workflow" in the Actions tab, turns it back on.

## 3. Run the app (Flutter, macOS and Windows)

```bash
cd "/Users/yaheshsmac/Documents/Daily news app/app"
flutter pub get
flutter run -d macos
```

- **Toggles:** the five chips at the top. Your choice is remembered.
- **Widget mode:** the picture-in-picture button turns the app into a small window that sits in the top-right
  corner of the screen. Drag it by its header, pin it on top with 📌, and go back to the full app with ⤢.
- **Offline:** the last news download is saved and shown when you have no connection.
- **Settings (⚙):** how often to refresh, and the news feed address.

- **Your own AI key (Settings, ⌘,):** paste a key from Gemini, Groq, OpenAI, Claude, OpenRouter, Grok, DeepSeek or Mistral,
  or any OpenAI-compatible address (including Ollama on your computer). Opening a story with **Show more** then has your AI
  read the article and write a fuller summary. The key is stored in the Keychain, encrypted with the Mac's
  Secure Enclave (on Windows: encrypted for the signed-in user), and sent only to the service you choose.
  Share only **release** builds: debug and profile builds let other programs read the app's memory. It must be an API key with free quota or credit and access to a text model.

Tests: `flutter test test/app_test.dart test/ai_test.dart` (in `app/`).

## 4. Release the app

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
