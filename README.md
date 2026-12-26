# Eosyn — Daily AI news on your desktop

Eosyn collects AI news from trusted sources, summarizes it for students with a free AI model,
and shows it in a desktop app and widget for macOS and Windows.

**Five toggles:** AI Updates · Industry Leaders · New Models · Startups & Business · Podcasts

## How it works

```
GitHub Actions (every 3 hours, free)
  pipeline/build_news.py
    fetch trusted sources  →  AI filter  →  categorize  →  de-duplicate  →  rank  →  summarize
                                                                                    │
                                                    site/news.json  →  GitHub Pages ┘
                                                                          │
                                         Eosyn app (Flutter, macOS + Windows) reads news.json
```

- **Sources** live in `pipeline/sources.json` (an allowlist). Add or remove sources there.
- **Summaries** use Gemini's free tier, with Groq's free tier as a backup. If neither is available,
  the start of the article is quoted instead. Each summary is written once and reused on later runs.
- **Show more** opens a longer explanation under a story. To write it, the pipeline reads the article itself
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

To test summaries locally too, run `export GEMINI_API_KEY=your-key` before `build_news.py`.
Never put the key in a file inside this folder.q

## 2. Get a free Gemini API key

1. Go to https://aistudio.google.com and sign in with a Google account.
2. Click **Get API key → Create API key**, then copy it.
3. Optional backup: create a free key at https://console.groq.com.

## 3. GitHub setup

After the code is pushed to the **Eosyn** repo, on github.com:

1. **Settings → Secrets and variables → Actions → New repository secret**
   - Name `GEMINI_API_KEY`, value: your key
   - Optional: `GROQ_API_KEY`
2. **Settings → Pages → Build and deployment → Source: GitHub Actions**
3. **Actions → Update news → Run workflow** (the first run takes about 2–3 minutes)

Your news is then live at:
- Web preview: https://yaheshmaheshwaran.github.io/Eosyn/
- Data for the app: https://yaheshmaheshwaran.github.io/Eosyn/news.json

After that it updates by itself every 3 hours.

**Notes**
- Keep the repo **public**, so Actions and Pages stay free.
- GitHub pauses scheduled workflows in repos with no activity for 60 days. Any push, or one
  click on "Enable workflow" in the Actions tab, turns it back on.

## 4. Run the app (Flutter, macOS and Windows)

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

Tests: `flutter test` (in `app/`).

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
    "summary": "…", "details": "longer text for Show more, or empty", "summary_by": "gemini | groq | excerpt",
    "image": null, "score": 6.4,
    "also_covered_by": [{"source": "The Verge", "url": "…"}]
  }],
  "sources_status": [{"id": "openai", "ok": true, "fetched": 10, "kept": 4, "error": null}]
}
```
