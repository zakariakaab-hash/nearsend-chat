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


def dashed(d, x0, x1, y, col, dash=22, gap=14, w=7):
    x = x0
    while x < x1:
        d.line((x, y, min(x + dash, x1), y), fill=col, width=w); x += dash + gap
    d.polygon([(x1 + 4, y), (x1 - 22, y - 16), (x1 - 22, y + 16)], fill=col)


def hop_card(src):
    img = Image.open(src).convert("RGBA")
    cw, ch = 1140, 470
    cx, cy = (W - cw) // 2, 2355
    s = 3                                                   # draw large, then shrink, for crisp edges
    card = Image.new("RGBA", (cw * s, ch * s), (0, 0, 0, 0))
    ImageDraw.Draw(card).rounded_rectangle((0, 0, cw * s - 1, ch * s - 1), 64 * s, fill=(232, 241, 255, 255))
    card = card.resize((cw, ch), Image.LANCZOS)
    img = c.drop_shadow(img, card, (cx, cy), 34, 150)
    card = glass(img, card, (cx, cy))
    d = ImageDraw.Draw(card)
    title = c.sf(46, "Bold")
    d.text((cw / 2, 62), "Noor is out of your range", font=title, fill=INK, anchor="mm")
    a = 160
    xs = [150, cw // 2, cw - 150]
    ay = 205
    nodes = [avatar(a, BLUE, letter="A"), avatar(a, (46, 160, 90), inner="⚽"), avatar(a, (245, 176, 40), inner="🌻")]
    for x, n in zip(xs, nodes):
        card.alpha_composite(n, (x - a // 2, ay - a // 2))
    dashed(d, xs[0] + a // 2 + 24, xs[1] - a // 2 - 24, ay, BLUE)
    dashed(d, xs[1] + a // 2 + 24, xs[2] - a // 2 - 24, ay, BLUE)
    lab = c.sf(40, "Semibold"); small = c.sf(32, "Medium")
    for x, name, note in zip(xs, ["You", "Erik", "Noor"], ["sends", "passes it on", "receives"]):
        d.text((x, ay + a // 2 + 38), name, font=lab, fill=INK, anchor="mm")
        d.text((x, ay + a // 2 + 82), note, font=small, fill=SUB, anchor="mm")
    img.alpha_composite(card, (cx, cy))
    return img.convert("RGB")


def chip(text, size=40):
    f = c.sf(size, "Semibold")
    tw = ImageDraw.Draw(Image.new("RGB", (1, 1))).textlength(text, font=f)
    dot = 22; pad = 22; h = 72
    w = int(pad + dot + 12 + tw + pad)
    s = 3
    im = Image.new("RGBA", (w * s, h * s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, w * s - 1, h * s - 1), h * s // 2, fill=(255, 255, 255, 235), outline=(37, 99, 235, 60), width=2 * s)
    cx0 = pad * s; cyy = h * s // 2
    d.ellipse((cx0, cyy - dot * s // 2, cx0 + dot * s, cyy + dot * s // 2), fill=BLUE)
    d.line((cx0 + 6 * s, cyy, cx0 + 10 * s, cyy + 4 * s, cx0 + 16 * s, cyy - 4 * s), fill="white", width=3 * s, joint="curve")
    im = im.resize((w, h), Image.LANCZOS)
    ImageDraw.Draw(im).text((pad + dot + 12, h / 2), text, font=f, fill=INK, anchor="lm")
    return im


def badges(src, y=700):
    img = Image.open(src).convert("RGBA")
    rows = [["No phone number", "No ads", "No tracking", "Data not collected"]]
    gap = 14
    for r, row in enumerate(rows):
        cs = [chip(t, 31) for t in row]
        total = sum(x.width for x in cs) + gap * (len(cs) - 1)
        x = (W - total) // 2
        for ch_ in cs:
            img = c.drop_shadow(img, ch_, (x, y + r * 108), 14, 50)
            img.alpha_composite(ch_, (x, y + r * 108)); x += ch_.width + gap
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


def lifestyle(notext):
    c5.NOTEXT = notext
    c5.BG["06_announcements.png"] = trail_bg
    lines, sub = c5.texts()["en"]["05"]
    crop = next(cr for n, r, cr in c5.SLIDES["iphone"] if n == "05_adventures")
    return c5.render("en", os.path.join(HERE, "raw-i18n", "iphone", "en", "06_announcements.png"), lines, sub, crop, {})


if __name__ == "__main__":
    for base in ("final-1.0.3", "final-1.0.3-notext"):
        src = os.path.join(HERE, base, "iphone", "en")
        out = os.path.join(src + "-preview"); os.makedirs(out, exist_ok=True)
        hop_card(os.path.join(src, "03_travel_further.png")).save(os.path.join(out, "03_hops.png"))
        lifestyle(base.endswith("notext")).save(os.path.join(out, "05_trail.png"))
        if base == "final-1.0.3":                           # on the canvas the badges are live text, so only the finished picture gets them drawn in
            badges(os.path.join(src, "06_private.png")).save(os.path.join(out, "06_badges.png"))
    print("ok")
