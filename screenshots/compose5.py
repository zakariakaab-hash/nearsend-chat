#!/usr/bin/env python3
"""App Store pictures for 1.0.3 in every app language: the "brand blue" style of compose4, with the headline and subline
translated (headlines.tsv) and app screens captured in that language (raw-i18n/<kind>/<lang>/).

Latin and Turkish headlines use the app's Anton font, as before. Anton has no Cyrillic, Arabic or Japanese/Chinese
letters, and Pillow here cannot shape Arabic, so those lines are drawn with Core Text (draw_text.swift).
For Arabic the app runs right to left, so the lifted part is taken from the mirrored place on the screen.

Run: python3 screenshots/compose5.py [iphone|ipad] [lang ...]   (no languages: all 12)
Writes final-1.0.3/<kind>/<lang>/NN_name.png and previews/store-1.0.3-<kind>-<lang>.png.
"""
import csv, json, os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFilter, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
KIND = sys.argv[1] if len(sys.argv) > 1 else "iphone"
sys.argv = sys.argv[:1] + [KIND] + sys.argv[2:]
import compose4 as c  # noqa: E402  (reads KIND from argv)
from compose import airplane_mode  # noqa: E402
from compose2 import device  # noqa: E402

LANGS = ["en", "sv", "es", "fr", "de", "pt", "it", "ar", "tr", "ru", "zh-Hans", "ja"]
W, H = c.W, c.H
NOTEXT = os.environ.get("NOTEXT") == "1"   # pictures without headlines, for the design canvas
OUT = os.path.join(HERE, ("final-1.0.3-notext" if NOTEXT else "final-1.0.3") + ("" if os.environ.get("STYLE", "light") == "light" else "-" + os.environ["STYLE"]), KIND)
RAW = os.path.join(HERE, "raw-i18n", KIND)

# Head font, head size factor, sub font. None means Pillow (Anton / SF), as compose4 draws English.
FONTS = {
    "ru": ("Impact", 0.92, None),
    "ar": ("GeezaPro-Bold", 0.78, "GeezaPro"),
    "ja": ("HiraginoSans-W8", 0.70, "HiraginoSans-W6"),
    "zh-Hans": ("HiraginoSansGB-W6", 0.72, "HiraginoSansGB-W3"),
}

# Which raw screen each slide uses, and the part to lift out, per device (x0, y0, x1, y1 on the raw screen).
SLIDES = {
    "iphone": [
        ("01_still_together", "01_nearby", (50, 440, 1270, 780)),
        ("02_no_internet", "02_chat_voice", (620, 880, 1290, 1055)),
        ("03_travel_further", "03_chats", (60, 1540, 1260, 1750)),
        ("04_group", "04_group", (40, 700, 850, 870)),
        ("05_adventures", "06_announcements", (60, 1840, 1260, 2160)),
        ("06_private", "07_privacy", (60, 450, 1260, 910)),
        ("07_more_than_text", "05_media", (40, 1245, 690, 1452)),
        ("08_ready", "04_sos", (60, 890, 1260, 1150)),
    ],
    "ipad": [
        # iPad shows the chat list and the open chat side by side; boxes measured on the 6 Dec 2026 captures.
        ("01_still_together", "01_nearby", (56, 232, 1006, 456)),
        ("02_no_internet", "02_chat_voice", (1240, 520, 2040, 650)),
        ("03_travel_further", "03_chats", (36, 956, 764, 1116)),
        ("04_group", "04_group", (900, 396, 1700, 548)),
        ("05_adventures", "01_nearby", (1056, 1196, 2010, 1380)),
        ("06_private", "07_privacy", (40, 244, 2024, 482)),
        ("07_more_than_text", "05_photo", (830, 776, 1318, 1084)),
        ("08_ready", "04_sos", (434, 488, 1634, 672)),
    ],
}
CROPS_FILE = os.path.join(HERE, "crops-1.0.3.json")   # measured crops override the table above, per kind and language

# Picture style (STYLE=blue|light|bold|dark): background, headline line colours, subline colour, glow, phone size.
STYLE = os.environ.get("STYLE", "light")   # Clean light chosen 6 Dec 2026
STYLES = {
    "blue": dict(top=(47, 111, 224), bottom=(22, 66, 170), head=((255, 255, 255), (255, 255, 255)), sub=(232, 240, 255), glow=None, phone=None),
    "light": dict(top=(244, 247, 253), bottom=(226, 234, 250), head=((14, 27, 61), (37, 99, 235)), sub=(70, 84, 112), glow=None, phone=None),
    "bold": dict(top=(40, 104, 232), bottom=(18, 58, 168), head=((255, 255, 255), (255, 214, 64)), sub=(232, 240, 255), glow=(120, 180, 255, 120), phone=0.92),
    "dark": dict(top=(10, 14, 28), bottom=(4, 6, 14), head=((255, 255, 255), (96, 165, 250)), sub=(170, 182, 210), glow=(47, 111, 224, 150), phone=None),
}[STYLE]
c.TOP, c.BOTTOM = STYLES["top"], STYLES["bottom"]
if STYLES["phone"]:
    c.PHONE_W = STYLES["phone"]
HEADC, SUBC = STYLES["head"], STYLES["sub"]
# Reworked English headlines (chosen on the design canvas, 6 Dec 2026).
EN_NEW = {
    "01": (("NO SIGNAL.", "STILL TOGETHER."), "Chat with friends nearby. No signal or SIM needed"),
    "02": (("CHAT WITHOUT", "INTERNET"), "No SIM, no account, no sign-up"),
    "03": (("YOUR MESSAGE", "FINDS A WAY"), "Each phone with the app passes it along"),
    "04": (("NEVER LOSE", "YOUR CREW"), "Group chats, encrypted for each member"),
    "05": (("BUILT FOR", "THE OFF-GRID"), "Festivals, hikes, cruises and power cuts"),
    "06": (("PRIVATE", "BY DESIGN"), "End-to-end encrypted. No account, no servers"),
    "07": (("MORE THAN", "WORDS"), "Send photos and voice messages offline"),
    "08": (("GET IT BEFORE", "YOU NEED IT"), "SOS to phones nearby when the network is down"),
}


def with_glow(img, cx, cy, r):
    if not STYLES["glow"]:
        return img
    from PIL import ImageFilter
    g = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(g).ellipse((cx - r, cy - r, cx + r, cy + r), fill=STYLES["glow"])
    return Image.alpha_composite(img, g.filter(ImageFilter.GaussianBlur(r * 0.45)))


def texts():
    t = {"en": {k[:2]: (lines, sub) for k, _, lines, sub, _ in c.SLIDES}}
    with open(os.path.join(HERE, "headlines.tsv"), encoding="utf-8") as f:
        for r in csv.DictReader(f, delimiter="\t"):
            t.setdefault(r["lang"], {})[r["slide"]] = ((r["line1"], r["line2"]), r["sub"])
    t["en"] = dict(EN_NEW)
    return t


def core_text(jobs):
    """Draw text with Core Text; returns {key: RGBA image}."""
    if not jobs:
        return {}
    tmp = tempfile.mkdtemp()
    spec = []
    for i, (key, text, font, size, color) in enumerate(jobs):
        spec.append({"text": text, "font": font, "size": size, "color": list(color), "out": os.path.join(tmp, f"{i}.png")})
    path = os.path.join(tmp, "jobs.json")
    json.dump(spec, open(path, "w", encoding="utf-8"), ensure_ascii=False)
    subprocess.run(["swift", os.path.join(HERE, "draw_text.swift"), path], check=True, capture_output=True)
    return {key: Image.open(spec[i]["out"]).convert("RGBA") for i, (key, *_) in enumerate(jobs)}


def fit(im, maxw):
    if im.width <= maxw:
        return im
    return im.resize((maxw, int(im.height * maxw / im.width)), Image.LANCZOS)


def tighten(part, rel=False):
    """Cut the lifted card to the card itself: drop the rows and columns that are mostly the app's blue background,
    so no blue shows around the rounded corners. rel: measure against the fullest row and column instead of the whole
    box, for a bubble that fills only part of a wide box (iPad, where translations change the bubble's width)."""
    rgb = part.convert("RGB"); w, h = rgb.size; src = rgb.load()
    g = Image.new("L", (w, h)); px = g.load()
    for y in range(0, h):
        for x in range(0, w, 2):
            r, gg, b = src[x, y]
            v = 0 if (b - r > 70 and b > 150) else 255     # the app's blue sky is background; cards, bubbles and photos are not
            px[x, y] = v
            if x + 1 < w:
                px[x + 1, y] = v
    rsum = [sum(px[x, y] for x in range(0, w, 4)) / 255 for y in range(h)]
    csum = [sum(px[x, y] for y in range(0, h, 4)) / 255 for x in range(w)]
    rlim, clim = (0.5 * max(rsum), 0.5 * max(csum)) if rel else (0.5 * (w / 4), 0.5 * (h / 4))
    rows = [y for y in range(h) if rsum[y] > rlim]
    cols = [x for x in range(w) if csum[x] > clim]
    if not rows or not cols:
        return part
    return part.crop((cols[0] + 2, rows[0] + 2, cols[-1] - 1, rows[-1] - 1))


def place(img, layer, xy, angle=0, frosted=False):
    if angle:
        layer = layer.rotate(angle, resample=Image.BICUBIC, expand=True)
    img = c.drop_shadow(img, layer, xy, 40, 120)
    if frosted:
        layer = glass(img, layer, xy)
    img.alpha_composite(layer, xy)
    return img


def text_block(img, lang, lines, sub, drawn, x, y, align):
    """Headline and subline anchored at x (left or right edge)."""
    if NOTEXT:
        return
    d = ImageDraw.Draw(img)
    head_font, _, sub_font = FONTS.get(lang, (None, 1, None))
    maxw = W - 200
    def put(t, yy):
        img.alpha_composite(t, (x if align == "left" else x - t.width, yy))
    for n, line in enumerate(lines):
        if head_font:
            t = fit(drawn[(n, line)], maxw)
            put(t, y + (c.LINE - t.height) // 2 - 10)
        else:
            size = c.HEAD; fa = c.ImageFont.truetype(c.ANTON, size)
            while d.textlength(line, font=fa) > maxw:
                size -= 4; fa = c.ImageFont.truetype(c.ANTON, size)
            w = d.textlength(line, font=fa)
            d.text((x if align == "left" else x - w, y), line, font=fa, fill=HEADC[n])
        y += c.LINE
    if sub_font:
        put(fit(drawn[("sub", sub)], maxw), y + 40)
    else:
        fs = c.sf(c.SUBSIZE); w = d.textlength(sub, font=fs)
        if w > maxw:
            fs = c.sf(int(c.SUBSIZE * maxw / w)); w = d.textlength(sub, font=fs)
        d.text((x if align == "left" else x - w, y + 45), sub, font=fs, fill=SUBC)


AIRPLANE = {
    "en": "Airplane mode · No network", "sv": "Flygplansläge · Inget nätverk", "es": "Modo avión · Sin red",
    "fr": "Mode Avion · Aucun réseau", "de": "Flugmodus · Kein Netz", "pt": "Modo de Voo · Sem rede",
    "it": "Modalità aereo · Nessuna rete", "tr": "Uçak Modu · Ağ yok", "ru": "Авиарежим · Нет сети",
    "zh-Hans": "飞行模式 · 无网络", "ja": "機内モード · 圏外", "ar": "وضع الطيران · لا توجد شبكة",
}


def airplane_pill(lang):
    """White pill with an orange airplane badge, as iOS shows Airplane mode, and the words 'Airplane mode · No network'."""
    text = AIRPLANE.get(lang, AIRPLANE["en"])
    size = 46
    if lang in FONTS:
        t = core_text([("p", text, FONTS[lang][2] or "HelveticaNeue-Medium", size, (14, 27, 61))])["p"]
    else:
        f = c.sf(size); d0 = ImageDraw.Draw(Image.new("RGB", (1, 1)))
        w = int(d0.textlength(text, font=f)); t = Image.new("RGBA", (w, int(size * 1.4)), (0, 0, 0, 0))
        ImageDraw.Draw(t).text((0, 0), text, font=f, fill=(14, 27, 61))
    h, dot = 120, 84
    pw = 22 + dot + 26 + t.width + 44
    pl = Image.new("RGBA", (pw, h), (0, 0, 0, 0)); d = ImageDraw.Draw(pl)
    d.rounded_rectangle((0, 0, pw - 1, h - 1), radius=h // 2, fill=(255, 255, 255, 255))
    d.ellipse((22, (h - dot) // 2, 22 + dot, (h + dot) // 2), fill=(37, 99, 235))   # brand blue, to match the headline accent
    pg = Image.new("RGBA", (200, 200), (0, 0, 0, 0)); gd = ImageDraw.Draw(pg)   # a plane pointing up, then turned like the iOS icon
    gd.polygon([(100, 10), (112, 30), (112, 80), (185, 120), (185, 138), (112, 118), (112, 160), (135, 178), (135, 190),
                (100, 180), (65, 190), (65, 178), (88, 160), (88, 118), (15, 138), (15, 120), (88, 80), (88, 30)], fill="white")
    pg = pg.rotate(-45, resample=Image.BICUBIC).resize((56, 56), Image.LANCZOS)
    pl_x, pl_y = 22 + (dot - 56) // 2, (h - 56) // 2
    pl.alpha_composite(pg, (pl_x, pl_y))
    pl.alpha_composite(t, (22 + dot + 26, (h - t.height) // 2))
    if lang == "ar":
        pl = pl.transpose(Image.FLIP_LEFT_RIGHT)
        # keep the words readable: redraw them unmirrored on the flipped pill
        pl.alpha_composite(Image.new("RGBA", (t.width + 10, t.height), (255, 255, 255, 255)), (44 - 5, (h - t.height) // 2))
        pl.alpha_composite(t, (44, (h - t.height) // 2))
    return pl


def panorama(lang, tx, drawn):
    """Pictures 1 and 2 as one wide scene with a tilted phone across the join. Arabic is mirrored (store reads right to left)."""
    PW = 2 * W
    g = Image.new("RGB", (1, H))
    for yy in range(H):
        t = yy / H
        g.putpixel((0, yy), tuple(int(a + (b - a) * t) for a, b in zip(c.TOP, c.BOTTOM)))
    img = g.resize((PW, H)).convert("RGBA")
    img = with_glow(img, W, 1500, 900)
    rtl = lang == "ar"
    nearby = Image.open(os.path.join(RAW, lang, "01_nearby.png"))
    chat = Image.open(os.path.join(RAW, lang, "02_chat_voice.png"))
    def crop_of(raw, box):
        x0, y0, x1, y1 = box
        return (raw.width - x1, y0, raw.width - x0, y1) if rtl else box
    def card(raw, box, scale):
        part = tighten(raw.convert("RGB").crop(crop_of(raw, box)))
        part = part.resize((int(part.width * scale), int(part.height * scale)), Image.LANCZOS)
        return c.rounded(part, int(76 * scale))
    dev = device(airplane_mode(nearby, KIND), KIND, int(W * 0.74))
    dev = dev.rotate(14 if rtl else -14, resample=Image.BICUBIC, expand=True)
    img = place(img, dev, (W - dev.width // 2 + (60 if rtl else -60), 760))
    a = card(nearby, (50, 440, 1270, 780), 0.95)
    radar = card(nearby, (60, 815, 1260, 1768), 0.82)   # the radar with the 2 people in direct range, lifted out whole
    if rtl:
        img = place(img, radar, (PW - 70 - radar.width - 60, 1560), angle=-5, frosted=True)
    else:
        img = place(img, radar, (70, 1560), angle=5, frosted=True)
    if rtl:
        img = place(img, a, (PW - 90 - a.width - 60, 1060), angle=-6, frosted=True)
    else:
        img = place(img, a, (90, 1060), angle=6, frosted=True)
    (l1, s1), (l2, s2) = tx[lang]["01"], tx[lang]["02"]
    if rtl:
        text_block(img, lang, l1, s1, drawn, PW - 110, 190, "right")
        pl = airplane_pill(lang); img = place(img, pl, (PW - 110 - pl.width, 740))
        text_block(img, lang, l2, s2, drawn, 110, 190, "left")   # top of picture 2: clear of the phone
    else:
        text_block(img, lang, l1, s1, drawn, 110, 190, "left")
        if os.environ.get("OPENER", "pill") == "pill":
            img = place(img, airplane_pill(lang), (110, 740))
        else:   # zoomed status bar: the phone's own airplane icon, lifted out and enlarged
            sb = airplane_mode(nearby, KIND).convert("RGB").crop((955, 40, 1195, 150))
            sb = c.rounded(sb.resize((sb.width * 3, sb.height * 3), Image.LANCZOS), 90)
            img = place(img, sb, (W + 140, 360), angle=-8)
        text_block(img, lang, l2, s2, drawn, PW - 110, 190, "right")   # top of picture 2: clear of the phone
    left, right = img.crop((0, 0, W, H)).convert("RGB"), img.crop((W, 0, PW, H)).convert("RGB")
    return (right, left) if rtl else (left, right)


GLASS = (".png",)   # every lifted card is drawn as frosted glass (the photo on picture 7 stays a photo)


def glass(img, part, xy):
    """Frosted glass card: the scene behind it blurred and whitened, the card's content on top, a light rim."""
    w, h = part.size
    mask = part.getchannel("A")
    back = img.crop((xy[0], xy[1], xy[0] + w, xy[1] + h)).convert("RGB").filter(ImageFilter.GaussianBlur(26))
    back = Image.blend(back, Image.new("RGB", (w, h), (236, 244, 255)), 0.62)
    face = part.convert("RGB")
    # keep the card's text and controls, let its flat background turn into glass
    small = face.resize((max(1, w // 8), max(1, h // 8)))
    alpha = mask.resize(small.size)
    counts = {}
    for px_, a_ in zip(small.getdata(), alpha.getdata()):
        if a_ > 250:
            q = tuple(v // 6 * 6 for v in px_); counts[q] = counts.get(q, 0) + 1
    bg = max(counts, key=counts.get) if counts else face.getpixel((w // 2, h // 2))
    diff = ImageChops.difference(face, Image.new("RGB", (w, h), bg)).convert("L").point(lambda v: 255 if v > 22 else int(v * 9))
    out = Image.composite(face, Image.blend(back, face, 0.25), diff.filter(ImageFilter.GaussianBlur(1)))
    # bright top sheen and a thin white rim
    sheen = Image.new("L", (w, h), 0)
    sd = ImageDraw.Draw(sheen)
    for y in range(h // 2):
        sd.line((0, y, w, y), fill=int(70 * (1 - y / (h / 2))))
    out = Image.composite(Image.new("RGB", (w, h), (255, 255, 255)), out, sheen)
    res = out.convert("RGBA"); res.putalpha(mask)
    edge = ImageChops.subtract(mask, mask.filter(ImageFilter.MinFilter(7)))   # a thin white rim that follows the card's shape
    rim = Image.new("RGBA", (w, h), (255, 255, 255, 0)); rim.putalpha(edge.point(lambda v: int(v * 0.8)))
    res.alpha_composite(rim)
    return res


BG = {}   # raw file name -> function returning a background picture, set by extras.py for previews


def render(lang, raw_path, lines, sub, crop, drawn):
    img = BG[os.path.basename(raw_path)]() if os.path.basename(raw_path) in BG else with_glow(c.sky(), W // 2, 1600, 650)
    d = ImageDraw.Draw(img)
    y = 170
    head_font, _, sub_font = FONTS.get(lang, (None, 1, None))
    for n, line in enumerate(lines):
        if NOTEXT:
            pass
        elif head_font:
            t = fit(drawn[(n, line)], W - 120)
            img.alpha_composite(t, ((W - t.width) // 2, y + (c.LINE - t.height) // 2 - 10))
        else:
            fa = c.ImageFont.truetype(c.ANTON, c.HEAD)
            w = d.textlength(line, font=fa)
            if w > W - 120:
                fa = c.ImageFont.truetype(c.ANTON, int(c.HEAD * (W - 120) / w)); w = d.textlength(line, font=fa)
            d.text(((W - w) / 2, y), line, font=fa, fill=HEADC[n])
        y += c.LINE
    if NOTEXT:
        pass
    elif sub_font:
        t = fit(drawn[("sub", sub)], W - 100)
        img.alpha_composite(t, ((W - t.width) // 2, y + 40))
    else:
        fs = c.sf(c.SUBSIZE)
        w = d.textlength(sub, font=fs)
        if w > W - 100:
            fs = c.sf(int(c.SUBSIZE * (W - 100) / w)); w = d.textlength(sub, font=fs)
        d.text(((W - w) / 2, y + 45), sub, font=fs, fill=SUBC)

    raw = Image.open(raw_path)
    if lang == "ar":                                    # right to left: the same part sits mirrored
        x0, y0, x1, y1 = crop
        crop = (raw.width - x1, y0, raw.width - x0, y1)
    sent = KIND == "ipad" and raw_path.endswith("02_chat_voice.png")
    if sent:   # your own bubble is blue, which tighten() reads as sky: find it by its stronger blue, its width follows the language
        x0, y0, x1, y1 = crop
        rgb = raw.convert("RGB")
        hit = [x for x in range(x0, x1) if (lambda p: p[2] - p[0] > 170 and p[2] > 200)(rgb.getpixel((x, 568)))]
        if hit:
            mx = (hit[0] + hit[-1]) // 2
            vhit = [y for y in range(y0, y1) if (lambda p: p[2] - p[0] > 170 and p[2] > 200)(rgb.getpixel((mx, y)))]
            crop = (hit[0], vhit[0], hit[-1] + 1, vhit[-1] + 1)   # the bubble alone, its rounded ends kept by rounded()
    shot = airplane_mode(raw, KIND)
    sw = int(W * c.PHONE_W)
    dev = device(shot, KIND, sw)
    x, top = (W - dev.width) // 2, y + 330   # clear gap under the subline, the phone runs off the bottom
    img = c.drop_shadow(img, dev, (x, top), 40, 110)
    img.alpha_composite(dev, (x, top))
    k = sw / shot.width
    phone = KIND == "iphone"
    bez = int(sw * (0.028 if phone else 0.022)); ring = max(4, int(sw * (0.011 if phone else 0.007))); btn = int(ring * 1.6) if phone else 0
    sx, sy = x + btn + bez + ring, top + bez + ring
    cx0, cy0, cx1, cy1 = crop
    centre = (sx + (cx0 + cx1) / 2 * k, sy + (cy0 + cy1) / 2 * k)
    part = raw.convert("RGB").crop(crop)
    if not sent:
        part = tighten(part, rel=not phone)
    zoom = 1.3 if (phone and raw_path.endswith("04_group.png")) else (0.9 if (phone and raw_path.endswith("05_media.png")) else 1.0)   # lift the group message larger
    scale = min((1.38 if phone else 1.9) * k * zoom, (W - 120) / part.width)
    part = c.rounded(part.resize((int(part.width * scale), int(part.height * scale)), Image.LANCZOS), int(76 * scale / k))
    px = int(min(max(centre[0] - part.width / 2, 60), W - 60 - part.width))
    py = int(min(max(centre[1] - part.height / 2, top + 120), H - 140 - part.height))
    img = c.drop_shadow(img, part, (px, py), 30, 140)
    if raw_path.endswith(GLASS) and not raw_path.endswith("05_photo.png") and not sent:   # a photo stays a photo, your blue bubble stays blue
        part = glass(img, part, (px, py))
    img.alpha_composite(part, (px, py))
    if phone and raw_path.endswith("05_media.png"):   # also lift the photo, stacked under the voice card
        x0, y0, x1, y1 = (44, 1500, 772, 1965)
        if lang == "ar":
            x0, x1 = raw.width - x1, raw.width - x0
        photo = tighten(raw.convert("RGB").crop((x0, y0, x1, y1)))
        s2 = 1.15 * k                                     # a clean stack: same left edge as the voice card, even gap
        photo = c.rounded(photo.resize((int(photo.width * s2), int(photo.height * s2)), Image.LANCZOS), int(76 * s2 / k))
        qx = px if lang != "ar" else px + part.width - photo.width
        qy = min(py + part.height + 36, H - 120 - photo.height)
        img = c.drop_shadow(img, photo, (qx, qy), 34, 150)
        img.alpha_composite(photo, (qx, qy))
    return img.convert("RGB")


def main():
    langs = sys.argv[2:] or LANGS
    tx = texts()
    crops = json.load(open(CROPS_FILE)) if os.path.exists(CROPS_FILE) else {}
    jobs = []
    for lang in langs:
        if lang not in FONTS:
            continue
        hf, factor, sf_ = FONTS[lang]
        rlm = "\u200f" if lang == "ar" else ""   # right-to-left mark: a line that starts with "SOS" still reads right to left
        for lines, sub in tx[lang].values():
            for n, line in enumerate(lines):
                jobs.append(((lang, n, line), rlm + line, hf, c.HEAD * factor * 1.0, HEADC[n]))
            if sf_:
                jobs.append(((lang, "sub", sub), rlm + sub, sf_, c.SUBSIZE * 0.95, SUBC))
    drawn_all = core_text(jobs)
    for lang in langs:
        drawn = {k[1:]: v for k, v in drawn_all.items() if k[0] == lang}
        out = os.path.join(OUT, lang); os.makedirs(out, exist_ok=True)
        pics = []
        slides = SLIDES[KIND]
        if KIND == "iphone":
            import proposal_3d   # the 3D phone scene chosen 6 Dec 2026, text drawn into the picture, every language
            pair = proposal_3d.build_lang(lang, os.path.join(RAW, lang))
            for (name, _, _), im in zip(slides[:2], pair):
                im.save(os.path.join(out, name + ".png")); pics.append(im)
            slides = slides[2:]
        for name, raw, crop in slides:
            crop = tuple(crops.get(KIND, {}).get(lang, {}).get(name) or crops.get(KIND, {}).get("all", {}).get(name) or crop)
            lines, sub = tx[lang][name[:2]]
            im = render(lang, os.path.join(RAW, lang, raw + ".png"), lines, sub, crop, drawn)
            path = os.path.join(out, name + ".png"); im.save(path)
            if KIND == "iphone":   # extras chosen 6 Dec 2026 (extras.py): hop card, trail photo, trust badges
                import extras
                if name.startswith("03"):
                    im = extras.hop_card(path, lang)
                elif name.startswith("05"):
                    im = extras.lifestyle(NOTEXT, lang, drawn, crop)
                elif name.startswith("06") and not NOTEXT:   # on the canvas the badges are live text
                    im = extras.badges(path, lang=lang)
                im.save(path)
            pics.append(im)
        th = 900; tw = int(W * th / H)
        sheet = Image.new("RGB", (len(pics) * (tw + 20) - 20, th), "white")
        for i, p in enumerate(pics):
            sheet.paste(p.resize((tw, th), Image.LANCZOS), (i * (tw + 20), 0))
        if not NOTEXT:
            sheet.save(os.path.join(HERE, "previews", f"store-1.0.3-{KIND}-{lang}" + ("" if STYLE == "light" else f"-{STYLE}") + ".png"))
        print("wrote", KIND, lang)


if __name__ == "__main__":
    main()
