<p align="center">
  <img src="website/public/brand/quill-logo.svg" width="88" height="88" alt="Quill logo">
</p>

<h1 align="center">Quill 2.0</h1>

<p align="center">
  <strong>100% offline, system-wide voice typing for macOS — powered by Telegram TinyASR.</strong><br>
  Hold <kbd>fn</kbd>, speak naturally in 75 languages, and let Quill place clean, app-styled text wherever your cursor is.
</p>

<p align="center">
  macOS 14+ (Apple Silicon &amp; Intel) &nbsp;·&nbsp; 100% On-Device &nbsp;·&nbsp; Apache 2.0 &nbsp;·&nbsp; Zero Accounts
</p>

---

Place your cursor in any text field, hold <kbd>fn</kbd> (or a custom shortcut like <kbd>⌥ Option</kbd> + <kbd>Space</kbd>), speak, and release. Quill streams your speech live in a draggable floating Flow Bar, runs a full-context second pass locally, and inserts polished text straight at your cursor—with zero cloud calls, zero subscriptions, and zero audio ever leaving your Mac.

<p align="center">
  <img src="docs/images/quill-main-window.png" width="900" alt="Quill main app window showing dictation controls, language packs, and local insights">
</p>

## Powered exclusively by Telegram TinyASR

Quill 2.0 embeds [Telegram TinyASR](https://github.com/TelegramMessenger/tinyasr) (Apache 2.0) via a native Rust static library built for both Apple Silicon and Intel Macs:

- **Compact language packs:** Quantized INT4 Zipformer models weighing only **~30–38 MiB per language pack**. Download only the languages you use once, then dictate completely offline—even in airplane mode.
- **Instant on-device speed:** Up to **~155× faster than real time** on Apple Silicon Macs, running natively on macOS 14+ (Apple Silicon & Intel).
- **75 languages + 78-language auto-detection:** Built-in **TinyLID** automatically detects 78 languages, with offline recognition across 75 languages including **Hindi / Hinglish**, Marathi, Tamil, Telugu, Kannada, Malayalam, Bengali, Gujarati, Punjabi, English, Spanish, French, German, Mandarin Chinese, Japanese, Arabic, Russian, and more.
- **Built-in Silero VAD & TinyPar:** Instant voice activity detection, automatic paragraphing (**TinyPar**), and **dual-pass decoding** (low-latency live streaming preview + full-context second pass on release).

## Features

- **One gesture, everywhere:** Hold <kbd>fn</kbd> (or a custom shortcut like <kbd>⌥ Option</kbd> + <kbd>Space</kbd>) to speak and release to insert at your cursor; **double-tap <kbd>fn</kbd>** for hands-free paragraphs; press <kbd>Esc</kbd> anytime to cancel.
- **Live Streaming Flow Bar:** Draggable floating pill displaying live waveform bars, real-time streaming preview, and the active language indicator without stealing window focus.
- **Speak messily, write clearly:** Local filler-word removal, spoken self-correction backtracking (*“Friday, no wait, Thursday”* → *“Thursday”*), spoken punctuation, bulleted list formatting, and automatic paragraphing—100% on-device.
- **App-Aware Personas:** Automatically adapts tone and formatting to your active macOS app—**Casual** in Messages & WhatsApp, **Clean** in Slack, **Formal** in Mail, and **Developer** syntax in Cursor, Xcode, & Terminal (plus **Verbatim** mode whenever exact wording matters).
- **Personal Dictionary:** Teach teammates’ names, product acronyms, and technical jargon once—biasing Telegram TinyASR directly on-device so terms land spelled right on the first try.
- **Spoken Snippets:** Expand short spoken triggers such as *“my calendar link”* or *“staging URL”* into full links, templates, or signatures in any Mac app.
- **Local History & Insights + Private Mode:** Searchable on-device history with WPM, daily streaks, and time-saved insights—plus **one-click Private Mode** whenever you want zero transcript history saved.
- **Microphone flexibility:** Follow the macOS default input or lock to a preferred microphone, with seamless fallback if a device is unplugged.

## Getting started

### What you need

- A Mac running **macOS 14 or later** (Apple Silicon or Intel)
- Internet access **once** during onboarding to download your first ~30–38 MiB Telegram TinyASR language pack (after that, Quill runs 100% offline)
- Zero accounts, zero subscriptions, and zero external credentials required

### Set up Quill 2.0

1. Download the latest `Quill-macOS.dmg` from [GitHub Releases](https://github.com/skundu42/quill/releases/latest) and move `Quill.app` to your **Applications** folder.
2. Open Quill and follow onboarding to allow **Microphone** and **Accessibility** access.
3. Choose your preferred TinyASR language pack(s) (~33 MB each) and let them finish downloading.
4. Click inside any editable text field (Slack, Mail, Cursor, Messages, Notes, or a browser).
5. Hold <kbd>fn</kbd>, speak naturally, and release.

Quill stays accessible from the menu bar. Open the app window to manage downloaded language packs, App-Aware Personas, Personal Dictionary, Spoken Snippets, shortcuts, microphone input, Private Mode, and local insights.

## Everyday controls

| Action | Default behavior |
| --- | --- |
| Hold-to-speak dictation | Hold <kbd>fn</kbd> (customizable, e.g. <kbd>⌥ Option</kbd> + <kbd>Space</kbd>) |
| Finish and insert at cursor | Release the shortcut |
| Hands-free dictation | Double-tap <kbd>fn</kbd> to start; tap <kbd>fn</kbd> again to finish |
| Cancel dictation | Press <kbd>Esc</kbd> |
| Paste the latest transcript again | Press <kbd>⌃ Control</kbd> + <kbd>⌥ Option</kbd> + <kbd>V</kbd> |
| Toggle Private Mode | Click the menu bar icon → **Private Mode** |
| Manage languages, personas, dictionary & snippets | Open **Quill** from the menu bar |
| Check for updates | Choose **Quill → Check for Updates…** or use the sidebar button |

Global shortcuts are fully customizable in **Settings → Dictation**. If a custom canvas or remote desktop app does not expose a standard macOS insertion target, Quill automatically places the finished transcript on your clipboard so you never lose a dictation.

## Privacy and local data

- **100% on-device audio processing:** All audio capture, Silero VAD, TinyLID language detection, TinyASR decoding, TinyPar paragraphing, and cleanup run locally in memory on your Mac. **Zero bytes of audio ever leave your device.**
- **No audio recordings stored:** Microphone buffers exist only in RAM during an active session and are cleared immediately upon completion or cancellation.
- **Optional local history with Private Mode:** Transcript history, WPM metrics, and time-saved stats stay strictly on your Mac. Enable one-click **Private Mode** to disable saving transcript history completely, or clear local data anytime in Settings.
- **Minimal permissions:** Microphone access is used only while dictation is active; Accessibility access is used only to identify the active app for App-Aware Personas and insert text at your cursor.

## Development

See [Building Quill from Source](docs/BUILDING.md) for Rust + TinyASR build instructions (`./scripts/build-tinyasr.sh`), XcodeGen setup, testing, universal release signing, and GitHub publishing.

## License & attribution

Quill is licensed under the [Apache License 2.0](LICENSE).

Quill 2.0 is powered by **Telegram TinyASR** (quantized INT4 Zipformer ASR models, Silero VAD, TinyLID, and TinyPar), also open-source under the **Apache License 2.0**.
