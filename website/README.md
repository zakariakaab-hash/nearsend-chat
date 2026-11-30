# Nearsend Chat website (chat.nearsend.app)

Plain HTML, CSS and a little JavaScript, no framework. `website/chat/` is the whole site. The Content Security Policy in
`_headers` allows only files from the site itself (`script-src 'self'`, `style-src 'self'`), so no inline scripts or styles.

## Pages and files

- `index.html`, `styles.css`: home page, written by hand. Sections: hero with the hopping-message strip, "Made for when the
  network isn't" (a scroll story of six places), how it works, the screens carousel, features, privacy, SOS, limits,
  download, and the footer (four link columns, like nearsend.app).
- `story.js`: the scroll story. Draws a mesh of phones over each scene and moves a message along it as you scroll; the
  sticky iPhone shows the matching app screen; plays the festival video only while it is on screen.
- `carousel.js`: the screens carousel, an endless cover-flow that moves every 3 seconds.
- `privacy/`, `support/`, `blog/` and `sitemap.xml`: built by `python3 scripts/build_chat_web_pages.py` from
  `docs/nearsend-chat/PRIVACY.md`, `SUPPORT.md` and `docs/nearsend-chat/blog/*.md`. Edit the Markdown, then rebuild. The
  script copies the header and footer from `index.html`, so change those there first.
- `images/N-name-v2.jpg`: app screens (598×1300, Airplane Mode status bar). `images/scene-*.jpg`: the six photos of the
  scroll story (Higgsfield, GPT Image 2.6; originals in `website/scenes-src/`, not in git). New images get new file names,
  because `/images/*` is cached for 7 days.
- `videos/scene-festival.mp4`: the festival scene video (Higgsfield, Seedance 2.5, 720p, 5 s, silent).
- `og.png`: share image, drawn by `swift scripts/draw_chat_site_og.swift`.
- `favicon.svg`, `icon-v2.svg`: the app icon. `fonts/Anton-Regular.ttf`: SIL Open Font License (`fonts/OFL.txt`).
- `_headers`: security and cache headers for Cloudflare Pages.

## Blog

Articles live in `docs/nearsend-chat/blog/<slug>.md`, with a front-matter block (slug, title, short, description, date,
image, image_alt, keywords). The builder adds the table of contents, article, breadcrumb and FAQ structured data (FAQ from
the `###` questions under "## Frequently asked questions"), related articles and the sitemap. Six articles so far.

## Deploy

```bash
PATH=/usr/local/bin:$PATH npx --yes wrangler@4.42.0 pages deploy website/chat --project-name nearsend-chat --branch main --commit-dirty=true
```

Search engines: Google Search Console (domain property nearsend.app) and Bing Webmaster Tools (site chat.nearsend.app,
verified by the `msvalidate.01` meta tag in `index.html`; keep it) both have `https://chat.nearsend.app/sitemap.xml`.
