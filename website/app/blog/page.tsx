import type { Metadata } from "next";
import Link from "next/link";

import { blogPosts } from "@/app/blog/posts";
import { createPageMetadata } from "@/app/seo";
import { MarketingPage } from "@/components/MarketingPage";

export const metadata: Metadata = createPageMetadata({
  title: "Offline Mac Voice Typing Guides",
  description:
    "Practical guides to 100% offline Mac voice typing with Telegram TinyASR, on-device privacy, App-Aware Personas, and open-source alternatives to Wispr Flow.",
  path: "/blog",
  keywords: [
    "offline Mac voice typing guides",
    "Telegram TinyASR Mac",
    "Mac dictation tips",
    "Wispr Flow alternative",
  ],
});

export default function BlogPage() {
  return (
    <MarketingPage>
      <header className="blog-header shell">
        <p className="eyebrow">Quill 2.0 · Blog</p>
        <h1>Guides &amp; release notes.</h1>
        <p>
          Deep dives into 100% offline macOS dictation, Telegram TinyASR, on-device privacy, and everyday writing workflows.
        </p>
      </header>

      <section className="blog-index shell" aria-label="Articles">
        {blogPosts.map((post, index) => (
          <article className={index === 0 ? "blog-card featured-post" : "blog-card"} key={post.slug}>
            <div className="post-meta">
              <span>{post.category}</span>
              <time dateTime={post.publishedISO}>{post.published}</time>
              <span>{post.readingTime}</span>
            </div>
            <h2>
              <Link href={`/blog/${post.slug}`}>{post.title}</Link>
            </h2>
            <p>{post.excerpt}</p>
            <Link className="read-link" href={`/blog/${post.slug}`}>
              Read guide <span aria-hidden="true">→</span>
            </Link>
          </article>
        ))}
      </section>
    </MarketingPage>
  );
}
