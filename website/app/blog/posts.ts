export type BlogSection = {
  heading: string;
  paragraphs: readonly string[];
  bullets?: readonly string[];
  comparison?: readonly {
    label: string;
    quill: string;
    flow: string;
  }[];
  links?: readonly {
    label: string;
    href: string;
  }[];
};

export type BlogPost = {
  slug: string;
  title: string;
  seoTitle: string;
  description: string;
  excerpt: string;
  category: string;
  published: string;
  publishedISO: string;
  readingTime: string;
  keywords: readonly string[];
  sections: readonly BlogSection[];
};

export const blogPosts: readonly BlogPost[] = [
  {
    slug: "quill-2-telegram-tinyasr-offline-dictation",
    title: "Introducing Quill 2.0: 100% offline Mac dictation powered by Telegram TinyASR",
    seoTitle: "Quill 2.0: Offline Mac Dictation Powered by Telegram TinyASR",
    description:
      "Quill 2.0 runs 100% offline on macOS 14+ using Apache 2.0 Telegram TinyASR models—~33 MB per language pack, 155× faster than real time on Apple Silicon, 75 languages, App-Aware Personas, Personal Dictionary, and zero cloud.",
    excerpt:
      "Quill 2.0 brings 75-language on-device speech recognition at 155× real-time speed on Apple Silicon, a Live Streaming Flow Bar, App-Aware Personas, Personal Dictionary, Snippets, and zero cloud.",
    category: "Release",
    published: "December 29, 2026",
    publishedISO: "2026-12-29",
    readingTime: "7 min read",
    keywords: [
      "Quill 2.0",
      "Telegram TinyASR",
      "offline Mac dictation",
      "Apple Silicon speech to text",
      "Hinglish voice typing Mac",
      "open source voice typing",
    ],
    sections: [
      {
        heading: "Why we built Quill 2.0 around Telegram TinyASR",
        paragraphs: [
          "Voice typing on macOS has always forced an awkward trade-off: send every spoken sentence to a remote server, or settle for heavy local models that drain your battery and stumble on multilingual speech. Quill 2.0 ends that compromise.",
          "Quill 2.0 is powered exclusively by Telegram TinyASR—an Apache 2.0 family of quantized INT4 Zipformer models weighing roughly 30 to 38 MiB per language pack. On Apple Silicon Macs, TinyASR decodes speech up to 155× faster than real time while running entirely in local memory on macOS 14+ (both Apple Silicon and Intel).",
          "There are no accounts to create, no subscriptions to manage, and zero audio ever leaves your Mac. Download only the language packs you need once, and Quill works everywhere—including on a plane.",
        ],
      },
      {
        heading: "75 languages, built-in Silero VAD, TinyLID, and dual-pass accuracy",
        paragraphs: [
          "Under the hood, Quill 2.0 pairs a native SwiftUI macOS client with a compiled Rust TinyASR engine. Built-in Silero VAD detects speech boundaries immediately, while TinyLID handles 78-language automatic detection so bilingual speakers can switch effortlessly—including Hindi and Hinglish, Marathi, Tamil, Telugu, Kannada, Malayalam, Bengali, Gujarati, Punjabi, Spanish, French, German, Mandarin Chinese, Japanese, Arabic, and Russian.",
          "While you speak, Quill runs a low-latency streaming first pass so words appear live in the draggable Flow Bar. The moment you release the key, TinyASR executes a full-context second pass alongside TinyPar automatic paragraphing, tightening punctuation, numbers, and phrasing before inserting text directly at your cursor.",
        ],
        bullets: [
          "~30–38 MiB quantized INT4 Zipformer language packs (Apache 2.0)",
          "~155× faster than real time on Apple Silicon; universal macOS 14+ support",
          "75 offline languages with TinyLID 78-language automatic detection",
          "Built-in Silero VAD, TinyPar automatic paragraphing, and dual-pass decoding",
        ],
      },
      {
        heading: "A faster, calmer dictation experience: hold fn, speak messily, write clearly",
        paragraphs: [
          "Quill 2.0 defaults to holding the fn key (or binding your own shortcut such as Option–Space) for quick turns, double-tapping fn for hands-free paragraphs, and pressing Esc to cancel instantly. While active, the Live Streaming Flow Bar floats near your work with a live waveform, streaming text preview, and active language badge.",
          "Real speech is messy, so Quill cleans it locally before insertion. Filler words drop out automatically, spoken self-corrections backtrack cleanly (“Friday, no wait, Thursday” becomes “Thursday”), and spoken punctuation or bullet lists format on the fly—all without a single remote call.",
        ],
      },
      {
        heading: "App-Aware Personas, Personal Dictionary, and Spoken Snippets",
        paragraphs: [
          "Writing a Slack update is different from writing a commit note in Cursor or an email in Mail. Quill 2.0 introduces App-Aware Personas that adapt tone and formatting automatically based on your active macOS app: Casual in Messages and WhatsApp, Clean in Slack, Formal in Mail, and Developer syntax in Cursor, Xcode, and Terminal.",
          "You can also teach Quill your teammates’ names, product terms, and technical acronyms in the Personal Dictionary—biasing TinyASR directly on-device—and set up Spoken Snippets so saying “my calendar link” or “staging URL” expands into full text anywhere you type.",
        ],
      },
      {
        heading: "Searchable local history—plus one-click Private Mode",
        paragraphs: [
          "Quill 2.0 includes an optional, searchable on-device history with WPM, daily streaks, and time-saved insights stored exclusively on your Mac. If you prefer zero retained transcripts, flip on one-click Private Mode from the menu bar or settings and Quill keeps nothing on disk.",
          "Both Quill and Telegram TinyASR are open source under the Apache 2.0 license. Download the universal DMG for macOS 14+, or build the Rust bridge and Swift app yourself from GitHub.",
        ],
        links: [
          { label: "Explore 75 languages & TinyASR specs", href: "/#languages" },
          { label: "Read the privacy architecture", href: "/#privacy" },
          { label: "Build Quill 2.0 on GitHub", href: "https://github.com/skundu42/quill" },
        ],
      },
    ],
  },
  {
    slug: "wispr-flow-alternative-for-mac",
    title: "Looking for a Wispr Flow alternative? Meet Quill 2.0 for Mac",
    seoTitle: "Open-Source Offline Wispr Flow Alternative for Mac",
    description:
      "Compare Quill 2.0 and Wispr Flow for Mac voice typing, including 100% offline Telegram TinyASR speed, pricing, privacy, app-aware personas, languages, and open-source access.",
    excerpt:
      "Quill 2.0 is a free, open-source, 100% offline Mac dictation app powered by Telegram TinyASR—with App-Aware Personas, Personal Dictionary, Snippets, and zero subscriptions.",
    category: "Comparison",
    published: "December 29, 2026",
    publishedISO: "2026-12-29",
    readingTime: "8 min read",
    keywords: [
      "Wispr Flow alternative",
      "open source Wispr Flow alternative",
      "offline voice typing for Mac",
      "Mac dictation app",
    ],
    sections: [
      {
        heading: "The short version",
        paragraphs: [
          "Quill 2.0 and Wispr Flow solve the same daily problem: speak naturally and put clean, well-formatted text into the app where your cursor already sits. The difference is where your voice runs, what it costs, and who owns the stack.",
          "Quill 2.0 is free, Apache 2.0 open source, and 100% offline on macOS 14+. Powered exclusively by Telegram TinyASR (~30–38 MiB per language pack, ~155× real-time on Apple Silicon), it brings a Live Streaming Flow Bar, App-Aware Personas, Personal Dictionary, Spoken Snippets, and optional local history with one-click Private Mode—without accounts, subscriptions, or remote audio processing.",
          "Wispr Flow is a commercial multi-platform product with apps for macOS, Windows, iOS, and Android, cloud-synced personalization, and enterprise administration. Choosing between them comes down to whether you want an offline, inspectable Mac tool or a cross-platform managed service.",
        ],
      },
      {
        heading: "Quill 2.0 vs. Wispr Flow at a glance",
        paragraphs: [
          "Here is how Quill 2.0 and Wispr Flow compare across architecture, privacy, features, and platforms.",
        ],
        comparison: [
          {
            label: "Product model",
            quill: "Free, open source, Apache 2.0 (Quill + Telegram TinyASR)",
            flow: "Commercial service with Free and Pro subscription plans",
          },
          {
            label: "Speech engine",
            quill: "100% on-device Telegram TinyASR (INT4 Zipformer, ~33 MB/pack, 155× RT)",
            flow: "Managed cloud transcription stack",
          },
          {
            label: "Accounts & pricing",
            quill: "Zero accounts, zero subscriptions, unlimited offline dictation",
            flow: "Wispr account; Free plan limits, paid Pro plan for unlimited usage",
          },
          {
            label: "Writing polish",
            quill: "Local filler removal, self-correction backtracking, App-Aware Personas, Dictionary & Snippets",
            flow: "Cloud-powered editing, tone adaptation, dictionary, and snippets",
          },
          {
            label: "Privacy & history",
            quill: "Zero audio leaves your Mac; optional local history + one-click Private Mode",
            flow: "Configurable cloud and local data controls with synced history",
          },
          {
            label: "Languages",
            quill: "75 offline languages (incl. Hinglish & Indian languages) + TinyLID 78-language detect",
            flow: "100+ languages",
          },
          {
            label: "Platforms",
            quill: "macOS 14+ (Apple Silicon & Intel)",
            flow: "macOS, Windows, iOS, and Android",
          },
        ],
      },
      {
        heading: "Where Quill 2.0 stands apart",
        paragraphs: [
          "Every millisecond of transcription in Quill 2.0 happens locally on your Mac. Download a compact ~33 MB language pack once and your voice never touches a server again—even on flights, corporate VPNs, or air-gapped networks.",
          "Because Telegram TinyASR decodes at up to 155× real-time on Apple Silicon, Quill pairs a real-time streaming preview in the floating Flow Bar with a full-context second pass on release. Local cleanup handles filler words, spoken self-corrections, punctuation, and App-Aware Personas for Slack, Mail, Messages, Cursor, Xcode, and Terminal.",
          "Both the macOS client and the TinyASR engine are Apache 2.0 open source, so you can audit every line of code, inspect permissions, or customize your own build.",
        ],
        links: [
          { label: "Explore 75 languages & TinyASR specs", href: "/#languages" },
          { label: "Read Quill’s privacy overview", href: "/#privacy" },
          { label: "Inspect Quill on GitHub", href: "https://github.com/skundu42/quill" },
        ],
      },
      {
        heading: "Where Wispr Flow offers more",
        paragraphs: [
          "Flow is the stronger fit if you need the exact same dictation product synchronized across macOS, Windows, iPhone, and Android, or if your organization requires centralized team administration and vendor-managed support.",
          "Flow’s commercial plans also include cross-device dictionary sync, broader language coverage above 100 languages, and team features. That convenience comes with a subscription and an account-backed cloud surface, which is a different trade-off than Quill’s offline-first architecture.",
        ],
        links: [
          { label: "Wispr Flow pricing", href: "https://wisprflow.ai/pricing" },
          { label: "Wispr Flow data controls", href: "https://wisprflow.ai/data-controls" },
        ],
      },
      {
        heading: "Choose Quill 2.0 if you want offline speed and full ownership",
        paragraphs: [
          "Quill 2.0 is built for developers, writers, bilingual speakers, and privacy-minded Mac users who want a Wispr Flow–caliber experience that lives 100% on their own hardware.",
        ],
        bullets: [
          "You want 100% offline speech recognition with zero audio leaving your Mac.",
          "You want free, Apache 2.0 open-source software with zero accounts or subscriptions.",
          "You dictate in English, Hinglish/Hindi, Indian languages, or any of 75 offline languages.",
          "You want App-Aware Personas, Personal Dictionary, Snippets, and one-click Private Mode.",
          "You work primarily on macOS 14+ (Apple Silicon or Intel).",
        ],
      },
      {
        heading: "Choose Flow if you want a cross-platform managed service",
        paragraphs: [
          "Flow makes more sense if cross-platform sync across Windows and mobile is essential to your workflow or if you need managed enterprise seat controls.",
        ],
        bullets: [
          "You need Windows, iOS, and Android apps alongside macOS.",
          "You rely on cloud-synced history and settings across devices.",
          "You need centralized team billing and enterprise administration.",
        ],
      },
      {
        heading: "Try Quill 2.0 in two minutes",
        paragraphs: [
          "Install the DMG, grant Microphone and Accessibility access, pick your TinyASR language pack (~33 MB), and hold fn in Slack, Mail, or Cursor. Compare how it feels on a messy reply, a self-corrected sentence, and domain jargon in your favorite editor.",
        ],
        links: [
          { label: "Set up Quill 2.0", href: "https://github.com/skundu42/quill/blob/main/README.md" },
          { label: "See how Quill works", href: "/#how-it-works" },
        ],
      },
    ],
  },
  {
    slug: "how-to-use-voice-typing-on-mac",
    title: "How to use offline voice typing on Mac without leaving your current app",
    seoTitle: "How to Use Offline Voice Typing on Mac",
    description:
      "Learn how to set up 100% offline voice typing on macOS 14+ with Quill 2.0 and Telegram TinyASR—hold fn, double-tap for hands-free, use App-Aware Personas, and fix permission issues.",
    excerpt:
      "A practical setup and workflow guide for turning speech into clean, app-styled text anywhere your cursor is on macOS—100% offline.",
    category: "Guide",
    published: "December 29, 2026",
    publishedISO: "2026-12-29",
    readingTime: "6 min read",
    keywords: [
      "how to use voice typing on Mac",
      "offline voice typing Mac",
      "Mac speech to text",
      "hold fn dictation Mac",
    ],
    sections: [
      {
        heading: "Start with the cursor, not a separate transcript window",
        paragraphs: [
          "The most useful Mac voice typing starts right where you are already writing. Click into an email, Slack thread, code comment, document, or browser input; press your dictation key; speak; and let finished text land at that exact cursor. Switching to a separate notes window adds copy-and-paste friction that kills momentum.",
          "Quill 2.0 stays quietly in your menu bar and surfaces a compact Live Streaming Flow Bar only while you speak, so your active app remains the center of your work.",
        ],
      },
      {
        heading: "Three quick steps to get started—zero accounts required",
        paragraphs: [
          "Move Quill.app to Applications, grant Microphone and Accessibility permissions during onboarding, and download your preferred Telegram TinyASR language pack (~30–38 MiB). Microphone permission captures your voice while dictating, and Accessibility permission lets Quill detect your active app persona and insert text cleanly at your cursor.",
          "There is no account signup, no subscription wall, and no cloud setup. Once your language pack downloads, Quill runs 100% offline.",
        ],
        bullets: [
          "macOS 14 or later (Apple Silicon or Intel)",
          "One-time ~33 MB Telegram TinyASR language pack download",
          "Microphone and Accessibility permissions",
        ],
      },
      {
        heading: "Master the fn gesture: hold, double-tap, or cancel",
        paragraphs: [
          "Click any text field, hold fn, and speak naturally while the floating Flow Bar shows your live waveform and streaming preview. Release fn when you finish a thought: TinyASR runs its full-context second pass locally and inserts the refined text directly at your cursor. Press Esc anytime to cancel.",
          "For longer paragraphs or brainstorming, double-tap fn to enter hands-free mode—speak freely without holding a key, then tap fn again when finished. Prefer another shortcut? Rebind dictation to any key combination such as Option–Space in Settings.",
        ],
      },
      {
        heading: "Let App-Aware Personas, Dictionary, and Snippets work for you",
        paragraphs: [
          "Quill automatically adapts its tone per application: Casual in Messages and WhatsApp, Clean in Slack, Formal in Mail, and Developer syntax in Cursor, Xcode, and Terminal. You can override or switch to Verbatim whenever exact spoken wording matters.",
          "Add colleague names, acronyms, and framework names to your Personal Dictionary to bias TinyASR directly on-device, and save Spoken Snippets for phrases you repeat every day—like “my calendar link” or email sign-offs.",
        ],
      },
      {
        heading: "Fix the two most common macOS permission issues",
        paragraphs: [
          "If the Flow Bar waveform does not move, confirm Microphone access in macOS System Settings and verify your selected input device in Quill. If text does not appear at the cursor after release, check Accessibility access for Quill.",
          "A handful of custom web canvases and remote desktop apps do not expose standard macOS insertion targets. When that happens, Quill preserves the finished transcript on your clipboard and lets you re-paste anytime with Control–Option–V.",
        ],
      },
    ],
  },
  {
    slug: "dictate-in-any-mac-app",
    title: "How to dictate in any Mac app and keep your writing flow",
    seoTitle: "How to Dictate in Any Mac App",
    description:
      "Use system-wide offline dictation across Slack, Cursor, Mail, Messages, Xcode, browsers, and Terminal with App-Aware Personas and the Live Streaming Flow Bar.",
    excerpt:
      "Why cursor-first dictation with App-Aware Personas feels faster than typing—plus how Quill adapts automatically across every Mac app.",
    category: "Workflow",
    published: "December 29, 2026",
    publishedISO: "2026-12-29",
    readingTime: "5 min read",
    keywords: [
      "dictate in any Mac app",
      "system-wide dictation Mac",
      "App-Aware Personas dictation",
      "voice typing in Cursor and Slack",
    ],
    sections: [
      {
        heading: "System-wide dictation is a focus and context problem",
        paragraphs: [
          "Recognizing speech is only half of great voice typing. The other half is keeping your eyes on the window you are working in, matching the tone that window expects, and landing the final text cleanly at your cursor.",
          "Quill 2.0 remembers your insertion target the instant you press fn. While you talk, the draggable Live Streaming Flow Bar displays real-time waveform activity, your streaming first-pass preview, and the active TinyLID language indicator—without stealing focus from your app.",
        ],
      },
      {
        heading: "App-Aware Personas adapt tone automatically",
        paragraphs: [
          "Nobody writes the same way in Messages, Mail, and Cursor. Quill detects your frontmost macOS app locally and applies the right persona automatically before insertion:",
        ],
        bullets: [
          "Casual in Messages and WhatsApp for natural, relaxed replies",
          "Clean in Slack for crisp team updates without filler clutter",
          "Formal in Mail with clear structure, greetings, and TinyPar paragraphing",
          "Developer syntax in Cursor, Xcode, and Terminal for code identifiers, symbols, and technical phrasing",
        ],
      },
      {
        heading: "Direct insertion with an automatic clipboard safety net",
        paragraphs: [
          "In standard macOS editors, browsers, and chat windows, Quill inserts text straight at your cursor without overwriting your clipboard. Because TinyASR runs locally at up to 155× real-time on Apple Silicon, the full-context second pass finishes in milliseconds after you release the key.",
          "In custom canvases or virtualized apps that block Accessibility insertion, Quill automatically places the transcript on your clipboard so your words are never lost—and Control–Option–V always pastes your latest dictation again.",
        ],
      },
      {
        heading: "Match your gesture to the length of the thought",
        paragraphs: [
          "Use hold-to-speak with fn (or Option–Space) for quick replies, search queries, and code prompts: releasing the key gives a clear physical boundary that finishes the turn. Double-tap fn to lock into hands-free mode when dictating multi-paragraph emails, design docs, or meeting notes.",
        ],
        bullets: [
          "Hold fn (or Option–Space) for quick replies and commands",
          "Double-tap fn for hands-free paragraphs with TinyPar auto-paragraphing",
          "Press Esc anytime to cancel immediately without inserting",
          "Press Control–Option–V to paste your latest transcript into another field",
        ],
      },
      {
        heading: "The best dictation tool is the one you stop thinking about",
        paragraphs: [
          "When dictation runs offline in milliseconds and adapts to the app already under your cursor, speaking stops feeling like a special mode and starts feeling like an extension of your keyboard.",
        ],
      },
    ],
  },
  {
    slug: "private-speech-to-text-on-mac",
    title: "Private speech to text on Mac: why 100% offline changes everything",
    seoTitle: "Private Offline Speech to Text on Mac",
    description:
      "How Quill 2.0 runs Telegram TinyASR 100% on-device on macOS 14+—zero network audio, zero accounts, local searchable history, and one-click Private Mode.",
    excerpt:
      "What true on-device privacy looks like when speech recognition, language detection, and text cleanup never leave your Mac.",
    category: "Privacy",
    published: "December 29, 2026",
    publishedISO: "2026-12-29",
    readingTime: "6 min read",
    keywords: [
      "private speech to text Mac",
      "offline dictation Mac",
      "on-device ASR macOS",
      "Telegram TinyASR privacy",
    ],
    sections: [
      {
        heading: "True privacy means zero audio ever leaves your Mac",
        paragraphs: [
          "Many dictation apps promise privacy while still uploading every spoken sentence to remote servers. Even with short retention windows, your voice still traverses the network and passes through third-party infrastructure.",
          "Quill 2.0 takes the simplest and strongest approach: nothing leaves your machine. Speech recognition, Silero VAD, TinyLID language detection, TinyPar paragraphing, filler cleanup, Personal Dictionary biasing, and Snippet expansion all execute locally on your Mac using Telegram TinyASR.",
        ],
      },
      {
        heading: "Works in airplane mode—verified by architecture",
        paragraphs: [
          "Once you download your chosen ~30–38 MiB INT4 Zipformer language packs, Quill needs zero internet connectivity to transcribe. Turn off Wi-Fi, connect to a strict enterprise VPN, or work on a flight—dictation behaves identically because no network request is ever made during speech capture.",
          "Microphone audio is processed in local memory buffers and discarded immediately after decoding. Quill never records or saves raw audio files to disk.",
        ],
      },
      {
        heading: "Local history when you want it, Private Mode when you don’t",
        paragraphs: [
          "Sometimes it is helpful to search a paragraph you dictated an hour ago or track your speaking speed and time saved. Quill 2.0 offers a searchable on-device history with WPM and streak insights stored strictly on your Mac—never synced to a cloud database.",
          "Prefer zero saved text? Toggle one-click Private Mode from the menu bar or settings. In Private Mode, Quill retains zero transcript history on disk while keeping full offline speed and accuracy.",
        ],
      },
      {
        heading: "Inspect every line under Apache 2.0",
        paragraphs: [
          "Privacy claims are strongest when anyone can verify them. Both Quill’s macOS application and Telegram TinyASR are open source under the Apache 2.0 license. You can audit the Swift code, inspect the Rust FFI bridge, verify entitlements, or compile the app yourself from source.",
        ],
        bullets: [
          "0 bytes of microphone audio sent over the network",
          "0 user accounts, 0 tracking profiles, 0 subscriptions",
          "Microphone access active only while dictating; Accessibility used only for cursor insertion and active-app persona detection",
          "Optional local history with one-click Private Mode and full local reset",
          "100% inspectable Apache 2.0 source code",
        ],
      },
    ],
  },
  {
    slug: "smart-vs-verbatim-dictation",
    title: "Smart vs. verbatim dictation: speak messily, write clearly—offline",
    seoTitle: "Smart vs. Verbatim Offline Dictation on Mac",
    description:
      "How Quill 2.0 cleans messy speech locally with filler removal, spoken self-corrections, punctuation, TinyPar paragraphing, App-Aware Personas, and Personal Dictionary.",
    excerpt:
      "How local cleanup turns natural, messy speech into crisp writing—and when to switch to Verbatim mode.",
    category: "Writing",
    published: "December 29, 2026",
    publishedISO: "2026-12-29",
    readingTime: "5 min read",
    keywords: [
      "smart dictation Mac",
      "verbatim transcription Mac",
      "remove filler words offline speech to text",
      "spoken self-correction dictation",
    ],
    sections: [
      {
        heading: "Natural speech and finished writing are different formats",
        paragraphs: [
          "When humans think aloud, we pause, say “um” or “like”, restart sentences, and correct ourselves mid-thought. That helps a listener follow along, but looks cluttered in an email or pull request.",
          "Quill 2.0 handles both drafting styles entirely on-device: Smart cleanup with App-Aware Personas for finished prose, and Verbatim mode when you want a faithful record of exact phrasing.",
        ],
      },
      {
        heading: "Speak messily, write clearly—entirely on-device",
        paragraphs: [
          "In Smart mode, Quill pairs Telegram TinyASR’s full-context second pass with fast local post-processing. Filler words disappear automatically, spoken self-corrections backtrack cleanly (“Let’s meet Friday, no wait, Thursday at 3” becomes “Let’s meet Thursday at 3:00 PM”), and spoken punctuation or bulleted lists format automatically.",
          "For longer passages, TinyPar inserts natural paragraph breaks so you can talk through a complete idea without manually hitting Return.",
        ],
        bullets: [
          "Removes conversational fillers (“um”, “uh”, “you know”)",
          "Backtracks spoken self-corrections (“actually”, “no wait”, “make that”)",
          "Formats spoken punctuation, bullet lists, dates, and numbers",
          "Adapts tone automatically via App-Aware Personas (Messages, Slack, Mail, Cursor/Xcode)",
        ],
      },
      {
        heading: "Use Verbatim mode when the exact wording matters",
        paragraphs: [
          "Switch to Verbatim mode when capturing direct quotations, interview notes, dialogue drafts, or bilingual speech where preserving every word matters more than editorial polish. Because TinyASR runs locally, switching modes is instantaneous.",
        ],
      },
      {
        heading: "Personal Dictionary and Snippets elevate both modes",
        paragraphs: [
          "Cleanup controls style; Personal Dictionary controls recognition accuracy. Adding names, project codenames, acronyms, and technical jargon biases Telegram TinyASR directly on-device so words like “TinyASR”, “SwiftUI”, or “Indiranagar” land accurately the first time.",
          "Pair that with Spoken Snippets to turn short triggers like “my calendar link” into full formatted URLs or templates across any Mac app.",
        ],
      },
      {
        heading: "Switch styles by task without changing your muscle memory",
        paragraphs: [
          "Keep your shortcut identical—hold fn for quick turns, double-tap fn for hands-free—and let App-Aware Personas handle everyday tone automatically while Verbatim stays one click away whenever you want raw fidelity.",
        ],
      },
    ],
  },
];

export function getBlogPost(slug: string) {
  return blogPosts.find((post) => post.slug === slug);
}
