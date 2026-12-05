#!/usr/bin/env python3
"""Builds the generated pages of the Nearsend Chat website (website/chat/) from Markdown in docs/nearsend-chat/.

Output (deployed with the rest of website/chat/ to the Cloudflare Pages project "nearsend-chat"):
  website/chat/privacy/index.html        ->  https://chat.nearsend.app/privacy/   (from PRIVACY.md)
  website/chat/support/index.html        ->  https://chat.nearsend.app/support/   (from SUPPORT.md)
  website/chat/blog/index.html           ->  https://chat.nearsend.app/blog/      (list of articles)
  website/chat/blog/<slug>/index.html    ->  one page per docs/nearsend-chat/blog/<slug>.md
  website/chat/sitemap.xml
App Store Connect uses the privacy and support URLs. Every page shares website/chat/styles.css and copies the header
and footer of website/chat/index.html, so edit those there and run this script again.

Run from the repo root:  python3 scripts/build_chat_web_pages.py
Handles the Markdown these files use: #/##/### headings, paragraphs, "- " and "1. " lists, > quotes, **bold**, _em_,
`code`, [text](url) links, bare URLs and e-mail addresses. Blog files start with a "---" front-matter block.
"""
import datetime
import html
import json
import os
import re

BASE = "https://chat.nearsend.app"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, "docs", "nearsend-chat")
BLOG_SRC = os.path.join(DOCS, "blog")
SITE = os.path.join(ROOT, "website", "chat")
APP_STORE = "https://apps.apple.com/app/nearsend-chat/id6839386595"
PAGES = [("PRIVACY.md", "privacy", "Privacy policy · Nearsend Chat", "How Nearsend Chat handles data: no accounts, no servers of our own, no tracking."),
         ("SUPPORT.md", "support", "Support · Nearsend Chat", "Help with Nearsend Chat: getting started, common questions and how to reach us."),
         ("SECURITY.md", "security", "Security · Nearsend Chat", "How Nearsend Chat protects your messages: what stays on your phone, what is sent and who can read it.")]


def inline(text):
    t = html.escape(text, quote=False)
    t = re.sub(r"`([^`]+)`", r"<code>\1</code>", t)
    t = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", t)
    t = re.sub(r"(?<![\w/])_([^_]+)_(?!\w)", r"<em>\1</em>", t)
    t = re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)", r'<a href="\2">\1</a>', t)
    t = re.sub(r'(?<!["=>])(https?://[^\s<)]+)', r'<a href="\1">\1</a>', t)
    t = re.sub(r'(?<![\w:/"])([\w.+-]+@[\w-]+\.[\w.]+)\b', r'<a href="mailto:\1">\1</a>', t)
    return t


def slugify(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")


def convert(md):
    """Markdown to HTML. Returns (html, headings) where headings lists the ## sections as (id, text)."""
    out, para, items, quote, heads = [], [], [], [], []
    ordered = [False]

    def flush():
        if para: out.append("<p>" + inline(" ".join(para)) + "</p>"); para.clear()
        if items:
            tag = "ol" if ordered[0] else "ul"
            out.append(f"<{tag}>" + "".join("<li>" + inline(i) + "</li>" for i in items) + f"</{tag}>"); items.clear()
        if quote: out.append("<blockquote><p>" + inline(" ".join(quote)) + "</p></blockquote>"); quote.clear()

    for raw in md.splitlines():
        line = raw.rstrip()
        if not line.strip() or line.startswith("<!--"):
            flush(); continue
        if line.startswith("# "):
            flush(); out.append("<h1>" + inline(line[2:]) + "</h1>")
        elif line.startswith("## "):
            flush(); hid = slugify(line[3:]); heads.append((hid, line[3:]))
            out.append(f'<h2 id="{hid}">' + inline(line[3:]) + "</h2>")
        elif line.startswith("### "):
            flush(); out.append("<h3>" + inline(line[4:]) + "</h3>")
        elif line.startswith("- ") or re.match(r"\d+\. ", line):
            is_ol = not line.startswith("- ")
            if para or quote or (items and ordered[0] != is_ol): flush()
            ordered[0] = is_ol
            items.append(line[2:] if not is_ol else re.sub(r"^\d+\. ", "", line))
        elif line.startswith("> "):
            if para or items: flush()
            quote.append(line[2:])
        elif items and raw.startswith("  "):
            items[-1] += " " + line.strip()
        else:
            if items or quote: flush()
            para.append(line.strip())
    flush()
    return "\n".join(out), heads


def plain(md):
    """Markdown inline text to plain text (for JSON-LD answers)."""
    t = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", md)
    return re.sub(r"[*_`]", "", t).strip()


# Header and footer come from the home page, with in-page links made absolute.
INDEX = open(os.path.join(SITE, "index.html"), encoding="utf-8").read()
HEADER = re.sub(r'href="#', 'href="/#', re.search(r"<header class=\"site-header\">.*?</header>", INDEX, re.S).group(0))
HEADER = '<a class="skip" href="#main">Skip to content</a>\n' + HEADER
FOOTER = re.search(r"<footer class=\"site-footer\">.*?</footer>", INDEX, re.S).group(0)


def head(title, desc, path, og_type="website", image="/og.png?v=2", extra=""):
    img = image if image.startswith("http") else BASE + image
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)}</title>
<meta name="description" content="{html.escape(desc)}">
<link rel="canonical" href="{BASE}{path}">
<meta name="theme-color" media="(prefers-color-scheme: light)" content="#356CB5">
<meta name="theme-color" media="(prefers-color-scheme: dark)" content="#040B1F">
<meta name="color-scheme" content="light dark">
<link rel="icon" type="image/svg+xml" href="/icon-v2.svg">
<link rel="apple-touch-icon" href="/apple-touch-icon.png?v=2">
<meta property="og:type" content="{og_type}">
<meta property="og:site_name" content="Nearsend Chat">
<meta property="og:title" content="{html.escape(title)}">
<meta property="og:description" content="{html.escape(desc)}">
<meta property="og:url" content="{BASE}{path}">
<meta property="og:image" content="{img}">
<meta name="twitter:card" content="summary_large_image">
<link rel="preload" href="/fonts/Anton-Regular.ttf" as="font" type="font/ttf" crossorigin>
<link rel="stylesheet" href="/styles.css">
{extra}</head>
<body>
{HEADER}
"""


def ld(obj):
    return '<script type="application/ld+json">\n' + json.dumps(obj, ensure_ascii=False, separators=(",", ":")) + "\n</script>\n"


def write(path, text):
    dest = os.path.join(SITE, path.strip("/"), "index.html")
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    open(dest, "w", encoding="utf-8").write(text)
    print("wrote", os.path.relpath(dest, ROOT))


# Privacy and support pages.
for src, path, title, desc in PAGES:
    body, _ = convert(open(os.path.join(DOCS, src), encoding="utf-8").read())
    write(path, head(title, desc, f"/{path}/") + f"""<main id="main" class="wrap doc">
<div class="card">
{body}
</div>
</main>
{FOOTER}
</body>
</html>
""")


# Blog articles.
def read_post(fn):
    text = open(os.path.join(BLOG_SRC, fn), encoding="utf-8").read()
    m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    meta = dict(line.split(": ", 1) for line in m.group(1).splitlines() if ": " in line)
    meta["md"] = text[m.end():]
    meta["words"] = len(re.findall(r"\w+", meta["md"]))
    return meta


posts = sorted((read_post(f) for f in os.listdir(BLOG_SRC) if f.endswith(".md")), key=lambda p: (p["date"], p["title"]), reverse=True)


def nice_date(d):
    return datetime.date.fromisoformat(d).strftime("%-d %B %Y")


def card(p):
    return f"""<a class="post-card" href="/blog/{p['slug']}/">
  <img src="{p['image']}" width="960" height="717" loading="lazy" alt="{html.escape(p['image_alt'])}">
  <span class="post-meta">{nice_date(p['date'])} · {max(1, round(p['words'] / 220))} min read</span>
  <h3>{html.escape(p['title'])}</h3>
  <p>{html.escape(p['description'])}</p>
</a>"""


for p in posts:
    md = p["md"]
    # FAQ: every ### question under "## Frequently asked questions", answered by the paragraph(s) below it.
    faq = []
    if "## Frequently asked questions" in md:
        part = md.split("## Frequently asked questions", 1)[1]
        for q, a in re.findall(r"### (.+?)\n\n(.*?)(?=\n### |\Z)", part, re.S):
            faq.append({"@type": "Question", "name": q.strip(), "acceptedAnswer": {"@type": "Answer", "text": plain(" ".join(a.split()))}})
    body, heads = convert(md)
    h1 = re.search(r"<h1>.*?</h1>", body).group(0)
    body = body.replace(h1, "", 1)
    toc = "".join(f'<li><a href="#{i}">{html.escape(t)}</a></li>' for i, t in heads if t != "Frequently asked questions")
    url = f"/blog/{p['slug']}/"
    minutes = max(1, round(p["words"] / 220))
    schema = [
        {"@context": "https://schema.org", "@type": "BlogPosting", "headline": p["title"], "description": p["description"],
         "image": BASE + p["image"], "datePublished": p["date"], "dateModified": p.get("updated", p["date"]),
         "author": {"@type": "Organization", "name": "Nearsend Chat", "url": BASE + "/"},
         "publisher": {"@type": "Organization", "name": "Nearsend Chat", "logo": {"@type": "ImageObject", "url": BASE + "/apple-touch-icon.png"}},
         "mainEntityOfPage": BASE + url, "keywords": p.get("keywords", ""), "wordCount": p["words"], "inLanguage": "en"},
        {"@context": "https://schema.org", "@type": "BreadcrumbList", "itemListElement": [
            {"@type": "ListItem", "position": 1, "name": "Home", "item": BASE + "/"},
            {"@type": "ListItem", "position": 2, "name": "Blog", "item": BASE + "/blog/"},
            {"@type": "ListItem", "position": 3, "name": p["title"], "item": BASE + url}]},
    ]
    if faq:
        schema.append({"@context": "https://schema.org", "@type": "FAQPage", "mainEntity": faq})
    related = "\n".join(card(o) for o in [o for o in posts if o is not p][:3])
    page_title = p["title"] if len(p["title"]) > 48 else f"{p['title']} | Nearsend Chat"
    write(url, head(page_title, p["description"], url, "article", p["image"],
                    f'<meta property="article:published_time" content="{p["date"]}">\n' + "".join(ld(s) for s in schema)) + f"""<main id="main" class="wrap post">
<nav class="crumbs" aria-label="Breadcrumb"><a href="/">Home</a> <span aria-hidden="true">/</span> <a href="/blog/">Blog</a></nav>
<article>
  <header class="post-head">
    {h1}
    <p class="post-meta">By the Nearsend Chat team · <time datetime="{p['date']}">{nice_date(p['date'])}</time> · {minutes} min read</p>
  </header>
  <img class="post-hero" src="{p['image']}" width="960" height="717" alt="{html.escape(p['image_alt'])}">
  <div class="post-body card">
    <nav class="toc" aria-label="In this article"><strong>In this article</strong><ol>{toc}</ol></nav>
{body}
    <aside class="post-cta">
      <h2 class="display">Get Nearsend Chat</h2>
      <p>Free messaging over Bluetooth for iPhone. No account, no phone number, no internet needed.</p>
      <div class="actions"><a class="store" href="{APP_STORE}" aria-label="Download Nearsend Chat on the App Store"><small>Download on the</small><b>App Store</b></a><span class="store store-soon" aria-label="Google Play: coming soon"><small>Google Play</small><b>Coming soon</b></span></div>
    </aside>
  </div>
</article>
<section class="related" aria-labelledby="related-h">
  <h2 id="related-h" class="display">Keep reading</h2>
  <div class="post-grid">
{related}
  </div>
</section>
</main>
{FOOTER}
</body>
</html>
""")

# Blog index.
cards = "\n".join(card(p) for p in posts)
blog_ld = ld({"@context": "https://schema.org", "@type": "Blog", "name": "Nearsend Chat blog", "url": BASE + "/blog/",
              "blogPost": [{"@type": "BlogPosting", "headline": p["title"], "url": f"{BASE}/blog/{p['slug']}/", "datePublished": p["date"]} for p in posts]})
write("/blog/", head("Blog: messaging without internet | Nearsend Chat",
                     "Guides to staying in touch without signal: festivals, planes, power cuts and the outdoors, and how Bluetooth messaging works.",
                     "/blog/", extra=blog_ld) + f"""<main id="main" class="wrap blog">
<div class="section-head">
  <h1 class="display">Guides for when there's no signal.</h1>
  <p>Practical advice for festivals, flights, power cuts and the outdoors, and how messaging without internet actually works.</p>
</div>
<div class="post-grid">
{cards}
</div>
</main>
{FOOTER}
</body>
</html>
""")

# Sitemap.
today = datetime.date.today().isoformat()
urls = [("/", today), ("/blog/", today), ("/privacy/", today), ("/support/", today)] + [(f"/blog/{p['slug']}/", p.get("updated", p["date"])) for p in posts]
open(os.path.join(SITE, "sitemap.xml"), "w", encoding="utf-8").write(
    '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
    + "".join(f"  <url><loc>{BASE}{u}</loc><lastmod>{d}</lastmod></url>\n" for u, d in urls) + "</urlset>\n")
print("wrote website/chat/sitemap.xml")
