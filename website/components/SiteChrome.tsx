import Link from "next/link";

import { latestDmgUrl, siteConfig } from "@/app/site";
import { QuillLogo } from "@/components/QuillLogo";

const navigation = [
  { href: "/#how-it-works", label: "How it works" },
  { href: "/#features", label: "Features" },
  { href: "/#languages", label: "75 Languages" },
  { href: "/#privacy", label: "Privacy" },
  { href: "/blog", label: "Blog" },
];

export function SiteHeader() {
  return (
    <header className="site-header shell">
      <Link className="brand" href="/" aria-label="Quill home">
        <QuillLogo priority />
        <span>Quill</span>
      </Link>

      <nav className="desktop-nav" aria-label="Main navigation">
        {navigation.map((item) => (
          <Link href={item.href} key={item.href}>
            {item.label}
          </Link>
        ))}
        <a className="github-nav-link" href={siteConfig.repositoryUrl} aria-label="Quill on GitHub">
          GitHub <span aria-hidden="true">↗</span>
        </a>
      </nav>

      <div className="header-actions">
        <Link className="mobile-blog-link" href="/blog">
          Blog
        </Link>
        <a className="header-download" href={latestDmgUrl} aria-label="Download the latest Quill 2.0 DMG from GitHub">
          Download <span aria-hidden="true">↓</span>
        </a>
        <a className="header-cta" href={siteConfig.repositoryUrl} aria-label="Star Quill on GitHub">
          Star
          <span className="arrow-box" aria-hidden="true">★</span>
        </a>
      </div>
    </header>
  );
}

export function SiteFooter() {
  return (
    <footer className="site-footer shell">
      <Link className="brand footer-brand" href="/">
        <QuillLogo />
        <span>Quill</span>
      </Link>
      <p>100% offline, open-source voice typing for macOS — powered by Telegram TinyASR.</p>
      <div className="footer-links">
        <Link href="/#languages">Languages</Link>
        <Link href="/#privacy">Privacy</Link>
        <Link href="/blog">Blog</Link>
        <a href={siteConfig.repositoryUrl}>GitHub <span aria-hidden="true">↗</span></a>
        <a href={`${siteConfig.repositoryUrl}/blob/main/README.md`}>Docs</a>
      </div>
      <small>
        © 2026 Quill. Apache-2.0. <span aria-hidden="true">·</span> Built by{" "}
        <a href={siteConfig.authorUrl}>Sandipan Kundu</a>
      </small>
    </footer>
  );
}
