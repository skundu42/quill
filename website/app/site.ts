export const siteConfig = {
  name: "Quill",
  url: "https://www.quillvoice.xyz",
  googleAnalyticsId: "G-V3E9E92CHC",
  repositoryUrl: "https://github.com/skundu42/quill",
  authorName: "Sandipan Kundu",
  authorUrl: "https://x.com/SandipanKundu42",
  title: "Quill 2.0: 100% Offline Voice Typing for macOS",
  description:
    "Quill 2.0 is a free, open-source, 100% offline voice typing app for macOS powered by Telegram TinyASR. Hold fn to dictate in 75 languages with live streaming, app-aware personas, and zero cloud.",
  keywords: [
    "offline voice typing for Mac",
    "macOS dictation app",
    "Telegram TinyASR",
    "on-device speech to text Mac",
    "open-source voice typing",
    "system-wide dictation",
    "Hinglish voice typing Mac",
    "Apple Silicon dictation",
    "Wispr Flow alternative",
    "Quill macOS",
  ],
} as const;

export const latestDmgUrl = `${siteConfig.repositoryUrl}/releases/latest/download/Quill-macOS.dmg`;
