# App Store header asset (5244x2950, the radar with headline 01) in the 12 languages: python3 screenshots/header.py
# Writes screenshots/header-1.0.3/header_<lang>.png. The background is cached in /tmp/nearsend-header-bg.png.
import csv, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hdrlib import *
import compose5 as c5   # FONTS and core_text (Core Text via draw_text.swift)
from PIL import Image, ImageDraw, ImageFont
HL = {"en": ("NO SIGNAL.", "STILL TOGETHER.")}
for r in csv.DictReader(open(R + "/screenshots/headlines.tsv", encoding="utf-8"), delimiter="\t"):
    if r["slide"] == "01": HL[r["lang"]] = (r["line1"], r["line2"])
DEST = R + "/screenshots/header-1.0.3"; os.makedirs(DEST, exist_ok=True)
BGP = "/tmp/nearsend-header-bg.png"
if not os.path.exists(BGP): option_text_bg().save(BGP)
bg = Image.open(BGP).convert("RGBA")
PAD = 44; MAXW = SW - 60; LINEH = 300   # each line's text height before fitting
def line_img(lang, text, color):
    if lang in c5.FONTS:
        font, fac, _ = c5.FONTS[lang]
        t = c5.core_text([("x", text, font, int(LINEH * 1.15), color)])["x"]
        return t.crop(t.getbbox())
    f = ImageFont.truetype(ANTON, int(LINEH * 1.33))
    t = Image.new("RGBA", (4000, 800), (0, 0, 0, 0)); ImageDraw.Draw(t).text((20, 20), text, font=f, fill=color)
    return t.crop(t.getbbox())
for lang, (l1, l2) in HL.items():
    a = line_img(lang, l1, NAVY); b = line_img(lang, l2, (255, 255, 255))
    # one scale for both lines: same text height, both fit the safe area (line 2 sits on a pill)
    sa = min(LINEH / a.height, MAXW / a.width); sb = min(LINEH / b.height, (MAXW - 2 * PAD) / b.width)
    s = min(sa, sb)
    a = a.resize((int(a.width * s), int(a.height * s)), Image.LANCZOS); b = b.resize((int(b.width * s), int(b.height * s)), Image.LANCZOS)
    img = bg.copy(); d = ImageDraw.Draw(img)
    gap = int(PAD * 0.9); ph = b.height + 2 * PAD
    total = a.height + gap + ph; y0 = CY - total // 2
    img.alpha_composite(a, (CX - a.width // 2, y0))
    py = y0 + a.height + gap; pw = b.width + 2 * PAD
    d.rounded_rectangle((CX - pw // 2, py, CX + pw // 2, py + ph), 50, fill=BLUE)
    img.alpha_composite(b, (CX - b.width // 2, py + PAD))
    img.convert("RGB").save(f"{DEST}/header_{lang}.png")
    print(lang, a.size, b.size, round(s, 3))
