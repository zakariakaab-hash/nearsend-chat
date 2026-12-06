#!/usr/bin/env python3
"""Preview three picture styles on one slide (picture 3), to choose a look before rebuilding all 8.
Run: python3 screenshots/styles_preview.py   Writes previews/styles-1.0.3.png
"""
import os, sys
sys.argv = sys.argv[:1] + ["iphone"]
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import compose4 as c  # noqa: E402
from PIL import Image, ImageDraw, ImageFilter  # noqa: E402
from compose import airplane_mode  # noqa: E402
from compose2 import device  # noqa: E402

W, H = c.W, c.H
RAW = os.path.join(HERE, "raw-i18n", "iphone", "en", "03_chats.png")
CROP = (60, 1540, 1260, 1750)
L1, L2, SUB = "YOUR MESSAGE", "FINDS A WAY", "Each phone with the app passes it along"


def grad(top, bottom):
    g = Image.new("RGB", (1, H))
    for y in range(H):
        t = y / H
        g.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)))
    return g.resize((W, H)).convert("RGBA")


def head(img, colors, sub_color, y=170, size=c.HEAD):
    d = ImageDraw.Draw(img)
    for line, col in zip((L1, L2), colors):
        f = c.ImageFont.truetype(c.ANTON, size)
        w = d.textlength(line, font=f)
        d.text(((W - w) / 2, y), line, font=f, fill=col)
        y += int(size * 1.13)
    fs = c.sf(c.SUBSIZE); w = d.textlength(SUB, font=fs)
    d.text(((W - w) / 2, y + 40), SUB, font=fs, fill=sub_color)
    return y


def glow(img, xy, r, color):
    g = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(g).ellipse((xy[0] - r, xy[1] - r, xy[0] + r, xy[1] + r), fill=color)
    return Image.alpha_composite(img, g.filter(ImageFilter.GaussianBlur(r * 0.45)))


def phone_and_card(img, raw, width, top, card_scale, angle=0):
    dev = device(airplane_mode(raw, "iphone"), "iphone", width)
    if angle:
        dev = dev.rotate(angle, resample=Image.BICUBIC, expand=True)
    x = (W - dev.width) // 2
    img = c.drop_shadow(img, dev, (x, top), 50, 120); img.alpha_composite(dev, (x, top))
    part = raw.convert("RGB").crop(CROP)
    part = c.rounded(part.resize((int(part.width * card_scale), int(part.height * card_scale)), Image.LANCZOS), int(44 * card_scale))
    px = (W - part.width) // 2; py = top + int(dev.height * 0.48)
    img = c.drop_shadow(img, part, (px, py), 34, 150); img.alpha_composite(part, (px, py))
    return img


def style_light(raw):
    """Clean light: soft background, dark type, one accent word (finance and productivity leaders)."""
    img = grad((244, 247, 253), (226, 234, 250))
    head(img, ((14, 27, 61), (37, 99, 235)), (70, 84, 112))
    return phone_and_card(img, raw, int(W * 0.80), 760, 1.12).convert("RGB")


def style_bleed(raw):
    """Bold colour, oversized phone running off the bottom, bright accent word (consumer and social leaders)."""
    img = grad((40, 104, 232), (18, 58, 168))
    img = glow(img, (W // 2, 1500), 700, (120, 180, 255, 120))
    head(img, ((255, 255, 255), (255, 214, 64)), (232, 240, 255))
    return phone_and_card(img, raw, int(W * 0.95), 700, 1.18, angle=-4).convert("RGB")


def style_dark(raw):
    """Dark premium: near-black, blue glow behind the phone (messaging and security leaders)."""
    img = grad((10, 14, 28), (4, 6, 14))
    img = glow(img, (W // 2, 1650), 620, (47, 111, 224, 150))
    head(img, ((255, 255, 255), (96, 165, 250)), (170, 182, 210))
    return phone_and_card(img, raw, int(W * 0.80), 760, 1.12).convert("RGB")


if __name__ == "__main__":
    raw = Image.open(RAW)
    pics = [style_light(raw), style_bleed(raw), style_dark(raw)]
    th = 1100; tw = int(W * th / H); gap = 60
    sheet = Image.new("RGB", (3 * tw + 2 * gap, th), "white")
    for i, p in enumerate(pics):
        sheet.paste(p.resize((tw, th), Image.LANCZOS), (i * (tw + gap), 0))
    sheet.save(os.path.join(HERE, "previews", "styles-1.0.3.png"))
    print("ok")
