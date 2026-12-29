import { SiteFooter, SiteHeader } from "@/components/SiteChrome";
import { VoiceDemo } from "@/components/VoiceDemo";
import { latestDmgUrl, siteConfig } from "@/app/site";

const indianLanguages = [
  "Hindi / Hinglish",
  "Marathi",
  "Tamil",
  "Telugu",
  "Kannada",
  "Malayalam",
  "Bengali",
  "Gujarati",
  "Punjabi",
  "Urdu",
  "Nepali",
] as const;

const globalLanguages = [
  "English",
  "Spanish",
  "French",
  "German",
  "Mandarin Chinese",
  "Japanese",
  "Korean",
  "Arabic",
  "Russian",
  "Portuguese",
  "Italian",
  "Dutch",
  "Turkish",
  "Polish",
  "Vietnamese",
  "Indonesian",
  "Thai",
  "+ 47 more offline",
] as const;

const featureCards = [
  {
    index: "01",
    eyebrow: "App-Aware Personas",
    title: "The right tone for every window.",
    description:
      "Quill reads your active macOS app context and adapts formatting automatically—Casual in Messages and WhatsApp, Clean in Slack, Formal in Mail, and Developer syntax in Cursor, Xcode, and Terminal.",
    meta: "Messages · Slack · Mail · Cursor · Xcode · Terminal",
  },
  {
    index: "02",
    eyebrow: "Personal Dictionary",
    title: "Teach names and jargon once.",
    description:
      "Add teammates, frameworks, acronyms, and local places. Your vocabulary biases Telegram TinyASR directly on-device so technical terms land spelled right on the first try.",
    meta: "On-device biasing · Zero cloud sync required",
  },
  {
    index: "03",
    eyebrow: "Spoken Snippets",
    title: "Expand short phrases anywhere.",
    description:
      "Say “my calendar link”, “staging URL”, or “standup template” and watch Quill expand full text blocks, links, or replies straight into your active cursor.",
    meta: "Custom voice macros · Works in every Mac app",
  },
  {
    index: "04",
    eyebrow: "Local History & Private Mode",
    title: "Insights when you want them. Silence when you don’t.",
    description:
      "Browse searchable on-device history with WPM, daily streak, and time-saved insights—or flip one-click Private Mode so zero transcript history is ever saved.",
    meta: "100% local SQLite · One-click Private Mode",
  },
] as const;

const structuredData = {
  "@context": "https://schema.org",
  "@graph": [
    {
      "@type": "WebSite",
      "@id": `${siteConfig.url}/#website`,
      url: siteConfig.url,
      name: siteConfig.name,
      description: siteConfig.description,
      inLanguage: "en-US",
    },
    {
      "@type": "SoftwareApplication",
      "@id": `${siteConfig.url}/#software`,
      name: "Quill 2.0",
      url: siteConfig.url,
      description: siteConfig.description,
      applicationCategory: "ProductivityApplication",
      applicationSubCategory: "Offline voice typing and dictation",
      operatingSystem: "macOS 14 or later (Apple Silicon and Intel)",
      isAccessibleForFree: true,
      downloadUrl: latestDmgUrl,
      codeRepository: siteConfig.repositoryUrl,
      license: "https://www.apache.org/licenses/LICENSE-2.0",
      author: {
        "@type": "Person",
        name: siteConfig.authorName,
        url: siteConfig.authorUrl,
      },
      offers: {
        "@type": "Offer",
        price: "0",
        priceCurrency: "USD",
      },
      featureList: [
        "100% offline speech recognition powered by Telegram TinyASR",
        "75 offline languages with TinyLID 78-language auto-detection",
        "Live Streaming Flow Bar with full-context second pass",
        "Hold fn or double-tap fn for hands-free dictation",
        "App-Aware Personas for Slack, Mail, Messages, and Developer tools",
        "On-device Personal Dictionary and Spoken Snippets",
        "Searchable local history with WPM insights and one-click Private Mode",
        "Free and open-source under Apache 2.0",
      ],
    },
  ],
};

export default function HomePage() {
  return (
    <>
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: JSON.stringify(structuredData).replace(/</g, "\\u003c") }}
      />
      <a className="skip-link" href="#main">
        Skip to content
      </a>

      <SiteHeader />

      <main id="main">
        <section className="hero shell" id="top">
          <div className="hero-copy">
            <p className="eyebrow hero-eyebrow">
              Quill 2.0 · Powered by Telegram TinyASR · 100% On-Device · Apache 2.0
            </p>
            <h1>
              Speak freely.
              <br />
              <span>Type offline.</span>
            </h1>
            <p className="hero-intro">
              Hold <kbd>fn</kbd>, speak naturally in 75 languages, and let Quill place clean, app-styled text wherever your cursor is. Zero cloud. Zero accounts. Zero subscriptions.
            </p>
          </div>

          <VoiceDemo />
        </section>

        <section className="workflow shell section" id="how-it-works">
          <div className="section-heading">
            <p className="eyebrow">One gesture, everywhere</p>
            <h2>Stay in the flow.</h2>
            <p>
              Quill feels like a native macOS capability, not another window to manage. Hold <kbd>fn</kbd> for quick replies, double-tap <kbd>fn</kbd> for hands-free paragraphs, or bind your own shortcut like <kbd>⌥ Space</kbd>.
            </p>
          </div>

          <div className="workflow-board">
            <div className="workflow-step">
              <span className="step-index">01 · Trigger</span>
              <div className="keycap-group" aria-hidden="true">
                <kbd>fn</kbd>
                <span className="keycap-sep">or</span>
                <kbd>⌥</kbd>
                <kbd>Space</kbd>
              </div>
              <h3>Hold or double-tap</h3>
              <p>Built-in Silero VAD catches your first syllable immediately. Press Esc anytime to cancel.</p>
            </div>
            <div className="flow-connector" aria-hidden="true">
              <span />
            </div>
            <div className="workflow-step is-signal">
              <span className="step-index">02 · Live Flow Bar</span>
              <div className="mini-wave" aria-hidden="true">
                {Array.from({ length: 7 }, (_, index) => (
                  <i key={index} />
                ))}
              </div>
              <h3>Speak naturally</h3>
              <p>A draggable floating pill shows live waveform, streaming text preview, and active language detection.</p>
            </div>
            <div className="flow-connector" aria-hidden="true">
              <span />
            </div>
            <div className="workflow-step">
              <span className="step-index">03 · Second pass</span>
              <div className="insert-preview" aria-hidden="true">
                Thursday at 3:00 PM.<b />
              </div>
              <h3>Release &amp; insert</h3>
              <p>TinyASR runs a full-context second pass locally, applies your app persona, and inserts at cursor.</p>
            </div>
          </div>
        </section>

        <section className="smart-section shell section" id="rewrite">
          <div className="section-heading compact">
            <p className="eyebrow">Local cleanup · Zero cloud</p>
            <h2>
              Speak messily.
              <br />
              Write clearly.
            </h2>
          </div>

          <div className="rewrite-demo">
            <div className="rewrite-row raw-row">
              <span className="rewrite-label">You say aloud</span>
              <p>
                “So, um, let’s ship the beta on Friday, no wait, Thursday morning. Bullet one, verify TinyASR packs. Bullet two, update release notes.”
              </p>
            </div>
            <div className="rewrite-arrow" aria-hidden="true">
              <span />
              <svg viewBox="0 0 18 18">
                <path d="M3 9h11M10 5l4 4-4 4" />
              </svg>
            </div>
            <div className="rewrite-row clean-row">
              <span className="rewrite-label">Quill types locally</span>
              <p>
                Let’s ship the beta on Thursday morning:
                <br />• Verify TinyASR packs
                <br />• Update release notes
              </p>
              <span className="text-cursor" aria-hidden="true" />
            </div>
          </div>

          <div className="capability-ticker" aria-label="On-device cleanup capabilities">
            <span>Removes filler words</span>
            <i />
            <span>Backtracks self-corrections</span>
            <i />
            <span>Spoken punctuation &amp; lists</span>
            <i />
            <span>TinyPar auto-paragraphing</span>
            <i />
            <span>Full-context 2nd pass</span>
          </div>
        </section>

        <section className="features-section shell section" id="features">
          <div className="section-heading">
            <p className="eyebrow">Crafted for daily writing</p>
            <h2>Adapts to your apps and vocabulary.</h2>
            <p>
              Every feature runs locally on your Mac with zero network hops—combining instant voice capture with thoughtful formatting, personal vocabulary, and optional insights.
            </p>
          </div>

          <div className="feature-grid">
            {featureCards.map((card) => (
              <article className="feature-card" key={card.index}>
                <div className="feature-card-top">
                  <span className="feature-index">{card.index}</span>
                  <span className="feature-eyebrow">{card.eyebrow}</span>
                </div>
                <h3>{card.title}</h3>
                <p>{card.description}</p>
                <span className="feature-meta">{card.meta}</span>
              </article>
            ))}
          </div>
        </section>

        <section className="languages-section shell section" id="languages">
          <div className="section-heading">
            <p className="eyebrow">Telegram TinyASR Engine</p>
            <h2>
              75 languages.
              <br />
              ~33 MB per pack.
            </h2>
            <p>
              Powered exclusively by Apache 2.0 quantized INT4 Zipformer models from Telegram TinyASR. Download only the languages you speak once—then dictate offline at 155× real-time speed on Apple Silicon.
            </p>
          </div>

          <div className="specs-strip" aria-label="Telegram TinyASR performance specifications">
            <div className="spec-tile is-accent">
              <strong>155×</strong>
              <span>faster than real time on Apple Silicon</span>
            </div>
            <div className="spec-tile">
              <strong>30–38 MiB</strong>
              <span>quantized INT4 Zipformer per language pack</span>
            </div>
            <div className="spec-tile">
              <strong>75 / 78</strong>
              <span>offline ASR languages &amp; TinyLID auto-detect</span>
            </div>
            <div className="spec-tile">
              <strong>Apache 2.0</strong>
              <span>open-source weights, Rust core, native Swift UI</span>
            </div>
          </div>

          <div className="engine-pipeline" aria-label="On-device TinyASR processing stages">
            <div className="pipeline-item">
              <strong>Silero VAD</strong>
              <span>Instant voice activity detection &amp; clean pauses</span>
            </div>
            <div className="pipeline-item">
              <strong>TinyLID</strong>
              <span>78-language automatic detection on-device</span>
            </div>
            <div className="pipeline-item">
              <strong>Dual-Pass Zipformer</strong>
              <span>Live streaming preview + full-context second pass</span>
            </div>
            <div className="pipeline-item">
              <strong>TinyPar</strong>
              <span>Automatic paragraph breaks for longer thoughts</span>
            </div>
          </div>

          <div className="language-showcase">
            <div className="language-group">
              <span className="language-group-label">Indian &amp; South Asian languages (including Hinglish)</span>
              <div className="language-pills">
                {indianLanguages.map((lang) => (
                  <span className="lang-pill is-highlight" key={lang}>
                    {lang}
                  </span>
                ))}
              </div>
            </div>
            <div className="language-group">
              <span className="language-group-label">Global languages</span>
              <div className="language-pills">
                {globalLanguages.map((lang) => (
                  <span className="lang-pill" key={lang}>
                    {lang}
                  </span>
                ))}
              </div>
            </div>
          </div>
        </section>

        <section className="privacy-section shell section" id="privacy">
          <div className="privacy-visual" aria-hidden="true">
            <div className="privacy-node mic-node">
              <svg viewBox="0 0 32 32">
                <rect x="11" y="4" width="10" height="17" rx="5" />
                <path d="M7 16a9 9 0 0 0 18 0M16 25v4M11 29h10" />
              </svg>
              <span>Mac Mic</span>
            </div>
            <div className="data-line">
              <i />
              <i />
              <i />
            </div>
            <div className="privacy-node memory-node">
              <span className="memory-glyph">INT4</span>
              <span>TinyASR Local</span>
            </div>
            <div className="data-line">
              <i />
              <i />
              <i />
            </div>
            <div className="privacy-node cursor-node">
              <svg viewBox="0 0 32 32">
                <path d="M7 8h18M7 16h12M7 24h8M23 15v10M21 15h4M21 25h4" />
              </svg>
              <span>At Cursor</span>
            </div>
          </div>

          <div className="privacy-copy">
            <p className="eyebrow">100% On-Device &amp; Offline</p>
            <h2>Your voice never leaves your Mac.</h2>
            <p>
              Every millisecond of speech recognition, language detection, punctuation, and cleanup runs natively on Apple Silicon or Intel Macs. Works in airplane mode, with zero accounts, zero telemetry, and one-click Private Mode if you prefer zero saved history.
            </p>
            <div className="privacy-facts">
              <div>
                <strong>0 B</strong>
                <span>audio sent to cloud</span>
              </div>
              <div>
                <strong>0</strong>
                <span>accounts or fees</span>
              </div>
              <div>
                <strong>macOS 14+</strong>
                <span>Apple Silicon &amp; Intel</span>
              </div>
            </div>
          </div>
        </section>

        <section className="open-source-section shell section" id="open-source">
          <div className="source-card">
            <div className="source-copy">
              <p className="eyebrow">Open source, end to end</p>
              <h2>
                Your voice.
                <br />
                Your models.
                <br />
                Your code.
              </h2>
              <p>
                Inspect every line from the Swift macOS app to the Rust Telegram TinyASR bridge. Both Quill and TinyASR are licensed under Apache 2.0 with zero proprietary backend.
              </p>
            </div>
            <div className="source-terminal" aria-label="Terminal build instructions">
              <div className="terminal-bar">
                <i />
                <i />
                <i />
                <span>Terminal · zsh</span>
              </div>
              <pre>
                <code>
                  <span className="prompt">$</span> git clone https://github.com/skundu42/quill.git{"\n"}
                  <span className="prompt">$</span> cd quill &amp;&amp; ./scripts/build-tinyasr.sh{"\n"}
                  <span className="prompt">$</span> xcodegen generate{"\n\n"}
                  <span className="success">✓</span> Quill 2.0 is ready to run locally (macOS 14+).
                </code>
              </pre>
            </div>
          </div>
        </section>

        <section className="final-cta shell section">
          <div>
            <p className="eyebrow">Less typing. Zero cloud.</p>
            <h2>
              Give your keyboard
              <br />a quiet day off.
            </h2>
          </div>
          <a
            className="download-button"
            href={latestDmgUrl}
            aria-label="Download the latest Quill 2.0 DMG from GitHub"
          >
            <span>
              <small>Free · Apache 2.0 · macOS 14+</small>Get Quill 2.0 for macOS
            </span>
            <span className="download-arrow" aria-hidden="true">
              ↓
            </span>
          </a>
        </section>
      </main>

      <SiteFooter />
    </>
  );
}
