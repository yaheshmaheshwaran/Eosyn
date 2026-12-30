<p align="center">
  <img src="docs/images/banner.svg" alt="Eosyn: daily AI news, without the noise" width="100%">
</p>

<p align="center">
  <a href="https://github.com/yaheshmaheshwaran/Eosyn/releases/latest"><img src="https://img.shields.io/badge/Download-macOS-1b1b1c?style=for-the-badge&logo=apple&logoColor=white" alt="Download for macOS"></a>
  <a href="https://github.com/yaheshmaheshwaran/Eosyn/releases/latest"><img src="https://img.shields.io/badge/Download-Windows-1b1b1c?style=for-the-badge" alt="Download for Windows"></a>
  <a href="https://yaheshmaheshwaran.github.io/Eosyn/"><img src="https://img.shields.io/badge/Visit-Website-8e8e93?style=for-the-badge" alt="Visit the website"></a>
</p>

<p align="center">
  <a href="#why-eosyn">Why Eosyn</a> ·
  <a href="#the-mac-widget">Mac widget</a> ·
  <a href="#get-started">Get started</a> ·
  <a href="#add-your-own-ai">Add your own AI</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#credits">Credits</a>
</p>

## Why Eosyn

AI changes every day, and keeping up means checking dozens of sites. Eosyn brings them together in one place.

| | |
|---|---|
| **30 sources, one app** | Company blogs, newsrooms and podcasts, from OpenAI and DeepMind to WIRED and Lex Fridman |
| **Only what you care about** | Switch five categories on or off |
| **Always fresh** | New stories are collected every 3 hours |
| **Short first, details on demand** | Read the summary, then click **Show more** |
| **Free and open source** | No account needed |

## The Mac widget

<p align="center">
  <img src="docs/images/widget.png" alt="Illustration of the Eosyn widget in four sizes on a Mac desktop, with example stories" width="100%">
</p>

See today's AI news without opening anything. Flip through stories and switch categories right on the widget, in four sizes.

**Add it:** right-click the desktop, choose **Edit Widgets** and search for **Eosyn** (macOS 14 or later).

## Get started

1. **[Download Eosyn](https://github.com/yaheshmaheshwaran/Eosyn/releases/latest)** for your computer.
2. **Open it.** The first time, your computer asks you to confirm:

   <details>
   <summary><b>On a Mac</b> (macOS 12 or later)</summary>

   Open the `.dmg` and drag Eosyn to **Applications**. Open it once, then go to
   **System Settings → Privacy & Security → Open Anyway**.
   </details>

   <details>
   <summary><b>On Windows</b></summary>

   Unzip the whole folder and open **eosyn.exe**. In the blue window, click **More info → Run anyway**.
   </details>

   This happens because Eosyn doesn't have a paid developer signature yet.
3. **Choose your categories** in the sidebar and start reading.

<details>
<summary><b>Keyboard shortcuts</b></summary>

| | Mac | Windows |
|---|---|---|
| Search | <kbd>⌘</kbd> <kbd>F</kbd> | <kbd>Ctrl</kbd> <kbd>F</kbd> |
| Refresh | <kbd>⌘</kbd> <kbd>R</kbd> | <kbd>Ctrl</kbd> <kbd>R</kbd> |
| Settings | <kbd>⌘</kbd> <kbd>,</kbd> | <kbd>Ctrl</kbd> <kbd>,</kbd> |

</details>

## Add your own AI

Optional: with your own API key, **Show more** gives you a fuller summary written by AI.

1. Open **Settings** and paste your key.
2. Click **Check and save**.

It works with Gemini, Groq, OpenAI, Claude, OpenRouter, Grok, DeepSeek, Mistral, and models on your own computer through
Ollama. Your key is encrypted on your computer and sent only to the service you choose.

## How it works

```mermaid
flowchart LR
    A[30 sources] --> B[Collect, filter and rank<br/>every 3 hours]
    B --> C[Eosyn app]
    B --> D[Website]
    C --> E[Mac widget]
    F[Your AI key<br/>optional] -.-> C
```

Built with Flutter, Swift and Python. Want to build or change it? See the **[developer guide](docs/DEVELOPMENT.md)**.

## Credits

<p align="center">
  Free and open source. Made by
  <b><a href="https://github.com/yaheshmaheshwaran">Yahesh M</a></b>
  and
  <b><a href="https://github.com/ritannyaa">Ritanya B</a></b>.
</p>

Released under the [MIT License](LICENSE). Stories belong to their original publishers, and every story links to its source.
