#!/usr/bin/env python3
"""Pictures 1 and 2 (English iPhone), chosen 6 Dec 2026: one wide scene with a phone in 3D perspective across the
join, the radar with its sweep on its screen, a "0 bars" fact with a no-bars icon, a glass "Not needed" card and
"A simple concept" in three bold words. compose5.py uses build() for English.

Run: python3 screenshots/proposal_3d.py
Writes previews/pano3d-en-1.png, pano3d-en-2.png and pano3d-en.png (both side by side).
"""
import os, sys
sys.argv = sys.argv[:1] + ["iphone"]
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import compose4 as c  # noqa: E402
from compose import airplane_mode  # noqa: E402
from compose2 import device  # noqa: E402
from PIL import Image, ImageDraw, ImageFilter, ImageFont  # noqa: E402
import i18n_pics as i18n  # noqa: E402

W, H = 1320, 2868
PW = 2 * W
INK, BLUE, SUB, GREEN = (14, 27, 61), (37, 99, 235), (70, 84, 112), (34, 170, 90)
RAW = os.path.join(HERE, "raw-i18n", "iphone", "en")
OUT = os.path.join(HERE, "previews")


def solve(a, b):
    n = len(b); m = [row[:] + [v] for row, v in zip(a, b)]
    for i in range(n):
        p = max(range(i, n), key=lambda r: abs(m[r][i])); m[i], m[p] = m[p], m[i]
        for r in range(n):
            if r != i:
                f = m[r][i] / m[i][i]
                m[r] = [x - f * y for x, y in zip(m[r], m[i])]
    return [m[i][n] / m[i][i] for i in range(n)]


def warp(im, quad, size):
    """Map im's corners (TL, TR, BR, BL) onto quad in an image of size."""
    w, h = im.size
    src = [(0, 0), (w, 0), (w, h), (0, h)]
    rows, rhs = [], []
    for (x, y), (u, v) in zip(quad, src):
        rows.append([x, y, 1, 0, 0, 0, -u * x, -u * y]); rhs.append(u)
        rows.append([0, 0, 0, x, y, 1, -v * x, -v * y]); rhs.append(v)
    k = solve(rows, rhs)
    big = im.resize((w * 2, h * 2), Image.LANCZOS)          # sample from a larger copy for clean edges
    k2 = [k[0] * 2, k[1] * 2, k[2] * 2, k[3] * 2, k[4] * 2, k[5] * 2, k[6], k[7]]
    return big.transform(size, Image.PERSPECTIVE, k2, Image.BICUBIC)


def phone3d(img, shot, quad, depth=(-26, 14), steps=22, shadow_dx=70):
    """A phone warped onto quad, with a metal side edge for thickness and a soft shadow on the background."""
    dev = device(airplane_mode(shot, "iphone"), "iphone", 1000)
    face = warp(dev, quad, img.size)
    a = face.getchannel("A")
    sh = Image.new("RGBA", img.size, (6, 22, 60, 0)); sh.putalpha(a.point(lambda v: 95 if v else 0))
    sh = sh.transform(img.size, Image.AFFINE, (1, 0, shadow_dx, 0, 1, -90)).filter(ImageFilter.GaussianBlur(60))
    img = Image.alpha_composite(img, sh)
    for i in range(steps, 0, -1):                          # the side of the phone: the outline repeated behind the face
        t = i / steps
        col = tuple(int(v) for v in (70 + 50 * (1 - t), 78 + 50 * (1 - t), 92 + 50 * (1 - t)))
        edge = Image.new("RGBA", img.size, col + (255,)); edge.putalpha(a)
        dx, dy = depth[0] * t, depth[1] * t
        img.alpha_composite(edge.transform(img.size, Image.AFFINE, (1, 0, -dx, 0, 1, -dy)))
    img.alpha_composite(face)
    return img


def anton(size):
    return ImageFont.truetype(c.ANTON, size)


def headline(img, x, y, size=176):
    d = ImageDraw.Draw(img)
    f = anton(size)
    d.text((x, y), "NO SIGNAL.", font=f, fill=INK)
    y2 = y + int(size * 1.13)
    word = "STILL "
    d.text((x, y2), word, font=f, fill=INK)
    x2 = x + d.textlength(word, font=f)
    hw = d.textlength("TOGETHER.", font=f)
    asc = f.getbbox("TOGETHER.")
    d.rounded_rectangle((x2 - 18, y2 + asc[1] - 22, x2 + hw + 18, y2 + asc[3] + 22), 22, fill=BLUE)   # the highlighted word
    d.text((x2, y2), "TOGETHER.", font=f, fill="white")
    d.text((x, y2 + int(size * 1.13) + 40), "Chat with friends nearby.", font=c.sf(54), fill=SUB)
    d.text((x, y2 + int(size * 1.13) + 110), "No signal or SIM needed.", font=c.sf(54), fill=SUB)


def no_signal(img, x, y):
    """White pill under the subline: empty signal bars with a red slash, and the words 'No signal'."""
    s = 3; h, dot = 120, 84
    f = c.sf(50, "Semibold"); t = "No signal"
    tw = int(ImageDraw.Draw(Image.new("RGB", (1, 1))).textlength(t, font=f))
    pw = 22 + dot + 26 + tw + 44
    pl = Image.new("RGBA", (pw * s, h * s), (0, 0, 0, 0)); d = ImageDraw.Draw(pl)
    d.rounded_rectangle((0, 0, pw * s - 1, h * s - 1), h * s // 2, fill=(255, 255, 255, 255))
    cx0, cy0 = 22 * s, (h - dot) // 2 * s
    d.ellipse((cx0, cy0, cx0 + dot * s, cy0 + dot * s), fill=(229, 57, 53))
    bw, gap, base = 9 * s, 5 * s, cy0 + 60 * s           # four bars, rising, drawn hollow-white
    bx = cx0 + 17 * s
    for i in range(4):
        top = base - (12 + i * 9) * s
        d.rounded_rectangle((bx, top, bx + bw, base), 2 * s, fill=(255, 255, 255, 110 if i else 255))
        bx += bw + gap
    d.line((cx0 + 18 * s, cy0 + 18 * s, cx0 + 66 * s, cy0 + 66 * s), fill="white", width=7 * s)
    pl = pl.resize((pw, h), Image.LANCZOS)
    ImageDraw.Draw(pl).text((22 + dot + 26, h / 2), t, font=f, fill=INK, anchor="lm")
    img2 = c.drop_shadow(img, pl, (x, y), 24, 70)
    img2.alpha_composite(pl, (x, y))
    return img2


def bars_icon(img, x, y, size=130):
    """No-bars icon in app blue: four signal bars, faded, with a slash across."""
    k = 4; S = size * k
    ic = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(ic)
    bw = S * 0.16; gap = S * 0.08; x0 = S * 0.06; base = S * 0.92
    for i in range(4):
        top = base - S * (0.28 + i * 0.2)
        d.rounded_rectangle((x0, top, x0 + bw, base), int(bw * 0.3), fill=BLUE + (70,))
        x0 += bw + gap
    d.line((S * 0.08, S * 0.08, S * 0.94, S * 0.94), fill=(244, 247, 253, 255), width=int(S * 0.15))   # gap around the slash
    d.line((S * 0.08, S * 0.08, S * 0.94, S * 0.94), fill=BLUE + (255,), width=int(S * 0.08))
    ic = ic.resize((size, size), Image.LANCZOS)
    img.alpha_composite(ic, (x, y))


def stat(img, x, y):
    """Bottom left of picture 1: one honest fact in place of a rating (the app has no ratings yet)."""
    d = ImageDraw.Draw(img)
    d.text((x, y), "0 BARS", font=anton(150), fill=BLUE)
    d.text((x, y + 190), "of signal needed.", font=c.sf(50, "Semibold"), fill=INK)
    d.text((x, y + 256), "Phone to phone", font=c.sf(42, "Regular"), fill=SUB)
    d.text((x, y + 310), "over Bluetooth.", font=c.sf(42, "Regular"), fill=SUB)


def tick(d, x, y, r=30):
    d.ellipse((x, y, x + 2 * r, y + 2 * r), fill=BLUE)
    d.line((x + r * 0.55, y + r * 1.02, x + r * 0.88, y + r * 1.36, x + r * 1.5, y + r * 0.66), fill="white", width=9, joint="curve")


def checklist(img, x, y, colw=380):
    d = ImageDraw.Draw(img)
    items = [("No signal", "No SIM"), ("No account", "No servers"), ("Encrypted", "Free")]
    f = c.sf(50, "Semibold")
    for r, row in enumerate(items):
        for k, t in enumerate(row):
            xx, yy = x + k * colw, y + r * 120
            tick(d, xx, yy)
            d.text((xx + 84, yy + 30), t, font=f, fill=INK, anchor="lm")


def concept(img, right, y):
    d = ImageDraw.Draw(img)
    fs = c.sf(54, "Medium")
    t = "A simple concept"
    d.text((right - d.textlength(t, font=fs), y), t, font=fs, fill=SUB)
    f = anton(170); yy = y + 90
    for word, hi in (("NEARBY.", False), ("OFFLINE.", True), ("PRIVATE.", False)):
        w = d.textlength(word, font=f); x = right - w
        if hi:
            bb = f.getbbox(word)
            d.rounded_rectangle((x - 20, yy + bb[1] - 22, right + 20, yy + bb[3] + 22), 24, fill=BLUE)
        d.text((x, yy), word, font=f, fill="white" if hi else INK)
        yy += 196


def glass_card(img, x, y, w, h, r):
    """A frosted glass card at (x, y) with a soft shadow; returns the image and the card, to draw on."""
    from compose5 import glass
    k = 3
    card = Image.new("RGBA", (w * k, h * k), (0, 0, 0, 0))
    ImageDraw.Draw(card).rounded_rectangle((0, 0, w * k - 1, h * k - 1), r * k, fill=(232, 241, 255, 255))
    card = card.resize((w, h), Image.LANCZOS)
    img = c.drop_shadow(img, card, (x, y), 34, 90)
    return img, glass(img, card, (x, y))


def check_dot(d, x, y, r=26, fill=BLUE, tick="white"):
    d.ellipse((x, y, x + 2 * r, y + 2 * r), fill=fill)
    d.line((x + r * 0.55, y + r * 1.02, x + r * 0.88, y + r * 1.36, x + r * 1.5, y + r * 0.66), fill=tick, width=8, joint="curve")


def features_pills(img, x, y):
    """A: frosted pills, two per row, the rows staggered."""
    rows = [("No signal", "No SIM"), ("No account", "No servers"), ("Encrypted", "Free")]
    f = c.sf(40, "Semibold"); h = 96
    meas = lambda t: 22 + 48 + 16 + int(ImageDraw.Draw(Image.new("RGB", (1, 1))).textlength(t, font=f)) + 30
    for r, row in enumerate(rows):
        total = sum(meas(t) for t in row) + 16
        xx = x if r % 2 == 0 else W + 1230 - total     # rows alternate: left edge, then right edge
        for t in row:
            w = meas(t)
            img, card = glass_card(img, xx, y + r * 124, w, h, h // 2)
            d = ImageDraw.Draw(card)
            check_dot(d, 22, (h - 48) // 2, 24)
            d.text((22 + 48 + 16, h / 2), t, font=f, fill=INK, anchor="lm")
            img.alpha_composite(card, (xx, y + r * 124))
            xx += w + 16
    return img


def features_bento(img, x, y):
    """B: one glass card, 'Not needed' with struck-through words, and a blue strip for what you get."""
    w, h = 690, 600
    img, card = glass_card(img, x, y, w, h, 56)
    d = ImageDraw.Draw(card)
    d.text((48, 52), "NOT NEEDED", font=c.sf(34, "Bold"), fill=SUB)
    f = c.sf(56, "Semibold")
    for i, t in enumerate(("Signal", "SIM card", "Account", "Servers")):
        cx, cy = 48 + (i % 2) * 310, 130 + (i // 2) * 120
        d.text((cx, cy), t, font=f, fill=(120, 132, 158))
        tw = d.textlength(t, font=f)
        d.line((cx - 4, cy + 36, cx + tw + 4, cy + 36), fill=BLUE, width=7)
    d.rounded_rectangle((32, 400, w - 32, h - 32), 36, fill=BLUE)
    fb = c.sf(50, "Semibold")
    check_dot(d, 66, 400 + (h - 432 - 56) // 2, 28, fill=(255, 255, 255), tick=BLUE)
    d.text((66 + 56 + 22, 400 + (h - 432) / 2), "Encrypted and free", font=fb, fill="white", anchor="lm")
    img.alpha_composite(card, (x, y))
    return img


def features_strike(img, right, y):
    """C: big words struck through in blue, right aligned: what Nearsend does without."""
    d = ImageDraw.Draw(img)
    d.text((right - d.textlength("Works without", font=c.sf(50, "Medium")), y), "Works without", font=c.sf(50, "Medium"), fill=SUB)
    f = anton(112); yy = y + 80
    for t in ("SIGNAL", "SIM", "ACCOUNTS", "SERVERS"):
        tw = d.textlength(t, font=f); x = right - tw
        d.text((x, yy), t, font=f, fill=(150, 162, 188))
        bb = f.getbbox(t); mid = yy + (bb[1] + bb[3]) // 2
        d.line((x - 10, mid, right + 10, mid), fill=BLUE, width=12)
        yy += 132
    return img


def build(style=None):
    """The whole two-picture scene; returns (picture 1, picture 2) as RGB."""
    style = style or os.environ.get("CHECK", "bento")   # glass card chosen 6 Dec 2026
    g = Image.new("RGB", (1, H))
    for yy in range(H):
        t = yy / H
        g.putpixel((0, yy), tuple(int(a + (b - a) * t) for a, b in zip((244, 247, 253), (222, 231, 250))))
    img = g.resize((PW, H)).convert("RGBA")
    glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((W - 900, 1000, W + 900, 2800), fill=(120, 170, 255, 90))
    img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(260)))

    nearby = Image.open(os.path.join(RAW, "01_nearby.png"))
    # one phone across the join: leaning back, the right edge further away
    img = phone3d(img, nearby, [(820, 780), (1830, 990), (1660, 3060), (560, 2860)])

    headline(img, 110, 190)
    bars_icon(img, 110, 2080)
    stat(img, 110, 2250)
    if style == "pills":
        img = features_pills(img, W + 540, 980)
    elif style == "bento":
        img = features_bento(img, W + 560, 900)
    elif style == "strike":
        img = features_strike(img, PW - 110, 840)
    else:
        checklist(img, W + 560, 1000, colw=360)
    concept(img, PW - 110, 1960)
    img = img.convert("RGB")
    return img.crop((0, 0, W, H)), img.crop((W, 0, PW, H))


class Scene:
    """Places text images on the wide picture; for Arabic every position is mirrored (the store reads right to left)."""
    def __init__(self, img, rtl):
        self.img, self.rtl = img, rtl

    def x(self, x, w):
        return PW - x - w if self.rtl else x

    def put(self, im, x, y):
        """im's line box top-left at (x, y) in reading order; returns the real left edge."""
        X = int(self.x(x, im.width - 16) - 8)
        self.img.alpha_composite(im, (X, int(y - 8)))
        return X

    def mark(self, im, X, y, pad=(18, 22), r=22):
        """A blue box behind the drawn part of a text image placed at left edge X (from put)."""
        l, t, rr, b = i18n.ink(im)
        ImageDraw.Draw(self.img).rounded_rectangle((X + l - pad[0], y - 8 + t - pad[1], X + rr + pad[0], y - 8 + b + pad[1]), r, fill=BLUE)


def scene_texts(lang):
    T = i18n.S3D[lang]
    jobs = [("h1", T["h1"], "display", 176, INK), ("h2b", T["h2b"], "display", 176, (255, 255, 255)),
            ("sub1", T["sub1"], "semibold", 54, SUB), ("sub2", T["sub2"], "semibold", 54, SUB),
            ("bars", T["bars"], "display", 150, BLUE), ("bars1", T["bars1"], "semibold", 50, INK),
            ("bars2", T["bars2"], "regular", 42, SUB), ("bars3", T["bars3"], "regular", 42, SUB),
            ("nn", T["nn"], "bold", 34, SUB), ("good", T["good"], "semibold", 50, (255, 255, 255)),
            ("ct", T["ct"], "medium", 54, SUB)]
    if T["h2a"]:
        jobs.append(("h2a", T["h2a"], "display", 176, INK))
    jobs += [(f"item{i}", t, "semibold", 56, (120, 132, 158)) for i, t in enumerate(T["items"])]
    jobs += [(f"w{i}", t, "display", 170, (255, 255, 255) if i == 1 else INK) for i, t in enumerate(T["words"])]
    return i18n.render(lang, jobs)


def scene_headline(sc, tx, x, y, maxw=W - 220):
    """Two headline lines, the end of the second on a blue box, and two sublines. Both lines shrink together to fit."""
    gap = int(tx["h2b"].height * 0.16) if "h2a" in tx else 0
    w1 = tx["h1"].width - 16
    w2 = (tx["h2a"].width - 16 + gap if "h2a" in tx else 0) + tx["h2b"].width - 16
    k = min(1, maxw / w1, maxw / w2)
    if k < 1:
        for key in ("h1", "h2a", "h2b"):
            if key in tx:
                im = tx[key]; tx[key] = im.resize((int(im.width * k), int(im.height * k)), Image.LANCZOS)
        gap = int(gap * k)
    line = int(176 * 1.13 * k)
    sc.put(tx["h1"], x, y)
    y2 = y + line
    xb = x
    if "h2a" in tx:
        sc.put(tx["h2a"], x, y2)
        xb = x + tx["h2a"].width - 16 + gap
    hb = tx["h2b"]
    Xb = sc.x(xb, hb.width - 16) - 8
    sc.mark(hb, Xb, y2)
    sc.img.alpha_composite(hb, (int(Xb), int(y2 - 8)))
    sub = lambda key: i18n.fit(tx[key], maxw + 16)
    sc.put(sub("sub1"), x, y2 + line + 40)
    sc.put(sub("sub2"), x, y2 + line + 110)


def scene_stat(sc, tx, x, y, maxw=430):
    sc.put(i18n.fit(tx["bars"], maxw + 16), x, y)
    sc.put(i18n.fit(tx["bars1"], maxw + 16), x, y + 190)
    sc.put(i18n.fit(tx["bars2"], maxw + 16), x, y + 256)
    sc.put(i18n.fit(tx["bars3"], maxw + 16), x, y + 310)


def scene_bento(sc, tx, x, y):
    """The glass 'Not needed' card, laid out right to left in Arabic."""
    w, h = 690, 600
    X = sc.x(x, w)
    img, card = glass_card(sc.img, X, y, w, h, 56)
    sc.img = img
    d = ImageDraw.Draw(card)
    cx = lambda left, width: w - left - width if sc.rtl else left
    nn = i18n.fit(tx["nn"], w - 96 + 16)
    card.alpha_composite(nn, (int(cx(48, nn.width - 16) - 8), 52 - 8))
    for i in range(4):
        it = i18n.fit(tx[f"item{i}"], 270 + 16)
        lx, ty = 48 + (i % 2) * 310, 130 + (i // 2) * 120
        px = int(cx(lx, it.width - 16) - 8)
        card.alpha_composite(it, (px, ty - 8))
        l, t, r, b = i18n.ink(it)
        mid = ty - 8 + (t + b) // 2 + 3
        d.line((px + l - 4, mid, px + r + 4, mid), fill=BLUE, width=7)
    d.rounded_rectangle((32, 400, w - 32, h - 32), 36, fill=BLUE)
    dot = 56; strip_mid = 400 + (h - 432) / 2
    dx = cx(66, dot)
    check_dot(d, dx, int(strip_mid - dot / 2), 28, fill=(255, 255, 255), tick=BLUE)
    good = i18n.fit(tx["good"], w - 32 - 66 - dot - 22 - 40 + 16)
    gl = cx(66 + dot + 22, good.width - 16) - 8
    card.alpha_composite(good, (int(gl), int(strip_mid - good.height / 2)))
    sc.img.alpha_composite(card, (X, y))


def scene_concept(sc, tx, right, y, maxw=760):
    """'A simple concept' and three words, right aligned (left aligned on the left picture in Arabic)."""
    ct = i18n.fit(tx["ct"], maxw + 16)
    sc.put(ct, right - (ct.width - 16), y)
    yy = y + 90
    for i in range(3):
        wd = i18n.fit(tx[f"w{i}"], maxw + 16)
        X = sc.put(wd, right - (wd.width - 16), yy) if i != 1 else None
        if i == 1:
            X = int(sc.x(right - (wd.width - 16), wd.width - 16) - 8)
            sc.mark(wd, X, yy, pad=(20, 22), r=24)
            sc.img.alpha_composite(wd, (X, int(yy - 8)))
        yy += 196


QUAD = [(820, 780), (1830, 990), (1660, 3060), (560, 2860)]


def build_lang(lang, raw_dir=None):
    """Pictures 1 and 2 in any language; returns (picture 1, picture 2) as RGB."""
    rtl = lang == "ar"
    g = Image.new("RGB", (1, H))
    for yy in range(H):
        t = yy / H
        g.putpixel((0, yy), tuple(int(a + (b - a) * t) for a, b in zip((244, 247, 253), (222, 231, 250))))
    img = g.resize((PW, H)).convert("RGBA")
    glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((W - 900, 1000, W + 900, 2800), fill=(120, 170, 255, 90))
    img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(260)))
    nearby = Image.open(os.path.join(raw_dir or os.path.join(HERE, "raw-i18n", "iphone", lang), "01_nearby.png"))
    if rtl:   # mirror the phone's place, not its screen: TL<-TR, TR<-TL, BR<-BL, BL<-BR
        m = [(PW - x, y) for x, y in QUAD]
        img = phone3d(img, nearby, [m[1], m[0], m[3], m[2]], depth=(26, 14), shadow_dx=-70)
    else:
        img = phone3d(img, nearby, QUAD)
    tx = scene_texts(lang)
    sc = Scene(img, rtl)
    scene_headline(sc, tx, 110, 190)
    bars_icon(sc.img, int(sc.x(110, 130)), 2080)
    scene_stat(sc, tx, 110, 2250)
    scene_bento(sc, tx, W + 560, 900)
    scene_concept(sc, tx, PW - 110, 1960)
    img = sc.img.convert("RGB")
    left, right = img.crop((0, 0, W, H)), img.crop((W, 0, PW, H))
    return (right, left) if rtl else (left, right)


def main():
    if len(sys.argv) > 2 or os.environ.get("LANGS"):
        langs = os.environ.get("LANGS", "").split() or sys.argv[2:]
        os.makedirs(OUT, exist_ok=True)
        for lang in langs:
            a, b = build_lang(lang)
            sheet = Image.new("RGB", (PW + 40, H), "white")
            sheet.paste(a, (0, 0)); sheet.paste(b, (W + 40, 0))
            sheet.resize(((PW + 40) // 3, H // 3), Image.LANCZOS).save(os.path.join(OUT, f"pano3d-{lang}.png"))
            print("wrote", lang)
        return
    a, b = build()
    os.makedirs(OUT, exist_ok=True)
    a.save(os.path.join(OUT, "pano3d-en-1.png")); b.save(os.path.join(OUT, "pano3d-en-2.png"))
    sheet = Image.new("RGB", (PW + 40, H), "white")
    sheet.paste(a, (0, 0)); sheet.paste(b, (W + 40, 0))
    sheet.resize(((PW + 40) // 3, H // 3), Image.LANCZOS).save(os.path.join(OUT, "pano3d-en.png"))
    print("ok")


if __name__ == "__main__":
    main()
