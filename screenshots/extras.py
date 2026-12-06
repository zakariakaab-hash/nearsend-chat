#!/usr/bin/env python3
"""Preview ideas that help the pictures stand out, drawn on top of the finished English iPhone pictures.
Run: python3 screenshots/extras.py
Writes final-1.0.3[-notext]/iphone/en-preview/03_hops.png and 06_badges.png.
  03_hops:   a glass card showing a message hop from phone to phone (You, Erik, Noor out of range).
  05_trail:  picture 5 on a mountain trail photo (backgrounds/trail.png, made with Higgsfield).
  06_badges: a row of trust badges under the subline (No phone number, No ads, No tracking, Data not collected).
"""
import os, sys
sys.argv = sys.argv[:1] + ["iphone"]
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import compose4 as c  # noqa: E402
from PIL import Image, ImageDraw, ImageFilter, ImageFont  # noqa: E402
import compose5 as c5  # noqa: E402
from compose5 import glass  # noqa: E402
import i18n_pics as i18n  # noqa: E402

W, H = 1320, 2868
EMOJI = "/System/Library/Fonts/Apple Color Emoji.ttc"
BLUE, INK, SUB = (37, 99, 235), (14, 27, 61), (70, 84, 112)


def emoji(ch, size):
    f = ImageFont.truetype(EMOJI, 160)
    im = Image.new("RGBA", (200, 200), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((100, 100), ch, font=f, embedded_color=True, anchor="mm")
    return im.crop(im.getbbox()).resize((size, size), Image.LANCZOS)


def avatar(size, fill, inner=None, letter=None):
    s = 4
    im = Image.new("RGBA", (size * s, size * s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((0, 0, size * s - 1, size * s - 1), fill=fill)
    d.ellipse((6 * s, 6 * s, size * s - 6 * s, size * s - 6 * s), outline=(255, 255, 255, 230), width=5 * s)
    im = im.resize((size, size), Image.LANCZOS)
    if inner:
        e = emoji(inner, int(size * 0.56)); im.alpha_composite(e, ((size - e.width) // 2, (size - e.height) // 2))
    if letter:
        dd = ImageDraw.Draw(im); f = c.sf(int(size * 0.42), "Bold")
        dd.text((size / 2, size / 2), letter, font=f, fill="white", anchor="mm")
    return im


def dashed(d, x0, x1, y, col, dash=22, gap=14, w=7, left=False):
    """A dashed arrow from x0 to x1 (pointing right), or from x1 to x0 when left."""
    x = x0
    while x < x1:
        d.line((x, y, min(x + dash, x1), y), fill=col, width=w); x += dash + gap
    if left:
        d.polygon([(x0 - 4, y), (x0 + 22, y - 16), (x0 + 22, y + 16)], fill=col)
    else:
        d.polygon([(x1 + 4, y), (x1 - 22, y - 16), (x1 - 22, y + 16)], fill=col)


def centred(card, im, cx, cy):
    card.alpha_composite(im, (int(cx - im.width / 2), int(cy - im.height / 2)))


def hop_card(src, lang="en"):
    img = Image.open(src).convert("RGBA")
    rtl = lang == "ar"
    title, names, notes = i18n.HOP[lang]
    jobs = [("title", title, "bold", 46, INK)]
    jobs += [(f"n{i}", t, "semibold", 40, INK) for i, t in enumerate(names)]
    jobs += [(f"o{i}", t, "medium", 32, SUB) for i, t in enumerate(notes)]
    tx = i18n.render(lang, jobs)
    cw, ch = 1140, 470
    cx, cy = (W - cw) // 2, 2355
    s = 3                                                   # draw large, then shrink, for crisp edges
    card = Image.new("RGBA", (cw * s, ch * s), (0, 0, 0, 0))
    ImageDraw.Draw(card).rounded_rectangle((0, 0, cw * s - 1, ch * s - 1), 64 * s, fill=(232, 241, 255, 255))
    card = card.resize((cw, ch), Image.LANCZOS)
    img = c.drop_shadow(img, card, (cx, cy), 34, 150)
    card = glass(img, card, (cx, cy))
    d = ImageDraw.Draw(card)
    centred(card, i18n.fit(tx["title"], cw - 100), cw / 2, 62)
    a = 160
    xs = [150, cw // 2, cw - 150]
    if rtl:
        xs = xs[::-1]                                       # You on the right, the message travels left
    ay = 205
    nodes = [avatar(a, BLUE, letter="A"),                  # A for Alex, the name in every picture
             avatar(a, (46, 160, 90), inner="⚽"), avatar(a, (245, 176, 40), inner="🌻")]
    for x, n in zip(xs, nodes):
        card.alpha_composite(n, (x - a // 2, ay - a // 2))
    lo, hi = sorted(xs[:2]), sorted(xs[1:])
    dashed(d, lo[0] + a // 2 + 24, lo[1] - a // 2 - 24, ay, BLUE, left=rtl)
    dashed(d, hi[0] + a // 2 + 24, hi[1] - a // 2 - 24, ay, BLUE, left=rtl)
    for i, x in enumerate(xs):
        centred(card, i18n.fit(tx[f"n{i}"], 340), x, ay + a // 2 + 38)
        centred(card, i18n.fit(tx[f"o{i}"], 340), x, ay + a // 2 + 82)
    img.alpha_composite(card, (cx, cy))
    return img.convert("RGB")


def chip(text_im, rtl=False):
    """A white pill with a blue tick and a text image (from i18n.render)."""
    tw, th = text_im.width - 16, text_im.height
    dot = 22; pad = 22; h = 72
    w = int(pad + dot + 12 + tw + pad)
    s = 3
    im = Image.new("RGBA", (w * s, h * s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, w * s - 1, h * s - 1), h * s // 2, fill=(255, 255, 255, 235), outline=(37, 99, 235, 60), width=2 * s)
    cx0 = (w - pad - dot if rtl else pad) * s; cyy = h * s // 2
    d.ellipse((cx0, cyy - dot * s // 2, cx0 + dot * s, cyy + dot * s // 2), fill=BLUE)
    d.line((cx0 + 6 * s, cyy, cx0 + 10 * s, cyy + 4 * s, cx0 + 16 * s, cyy - 4 * s), fill="white", width=3 * s, joint="curve")
    im = im.resize((w, h), Image.LANCZOS)
    tx = pad if rtl else pad + dot + 12
    im.alpha_composite(text_im, (tx - 8, int(h / 2 - th / 2)))
    return im


def badges(src, y=700, lang="en"):
    """One row of trust badges under the subline; two rows when they do not fit."""
    img = Image.open(src).convert("RGBA")
    rtl = lang == "ar"
    tx = i18n.render(lang, [(i, t, "semibold", 31, INK) for i, t in enumerate(i18n.BADGES[lang])])
    cs = [chip(tx[i], rtl) for i in range(4)]
    gap = 14
    rows = [cs] if sum(x.width for x in cs) + gap * 3 <= W - 80 else [cs[:2], cs[2:]]
    for r, row in enumerate(rows):
        if rtl:
            row = row[::-1]
        total = sum(x.width for x in row) + gap * (len(row) - 1)
        x = (W - total) // 2
        for ch_ in row:
            img = c.drop_shadow(img, ch_, (x, y + r * 92), 14, 50)
            img.alpha_composite(ch_, (x, y + r * 92)); x += ch_.width + gap
    return img.convert("RGB")


def trail_bg():
    """The trail photo filling the picture, softened, with a light veil at the top so the headline reads clearly."""
    ph = Image.open(os.path.join(HERE, "backgrounds", "trail.png")).convert("RGB")
    k = H / ph.height
    ph = ph.resize((int(ph.width * k), H), Image.LANCZOS)
    x = (ph.width - W) // 2
    ph = ph.crop((x, 0, x + W, H)).filter(ImageFilter.GaussianBlur(5))
    veil = Image.new("L", (1, H))
    for y in range(H):
        t = y / H
        veil.putpixel((0, y), int(225 * max(0.0, 1 - t / 0.36) ** 1.2 + 40))
    veil = veil.resize((W, H))
    ph = Image.composite(Image.new("RGB", (W, H), (244, 247, 253)), ph, veil)
    return ph.convert("RGBA")


def lifestyle(notext, lang="en", drawn=None, crop=None):
    c5.NOTEXT = notext
    c5.BG["06_announcements.png"] = trail_bg
    lines, sub = c5.texts()[lang]["05"]
    crop = crop or next(cr for n, r, cr in c5.SLIDES["iphone"] if n == "05_adventures")
    return c5.render(lang, os.path.join(HERE, "raw-i18n", "iphone", lang, "06_announcements.png"), lines, sub, crop, drawn or {})


if __name__ == "__main__":
    for base in ("final-1.0.3", "final-1.0.3-notext"):
        src = os.path.join(HERE, base, "iphone", "en")
        out = os.path.join(src + "-preview"); os.makedirs(out, exist_ok=True)
        hop_card(os.path.join(src, "03_travel_further.png")).save(os.path.join(out, "03_hops.png"))
        lifestyle(base.endswith("notext")).save(os.path.join(out, "05_trail.png"))
        if base == "final-1.0.3":                           # on the canvas the badges are live text, so only the finished picture gets them drawn in
            badges(os.path.join(src, "06_private.png")).save(os.path.join(out, "06_badges.png"))
    print("ok")
