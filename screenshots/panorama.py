#!/usr/bin/env python3
"""Preview: the first two App Store pictures as one wide scene, cut in two, so a tilted phone runs across the join.
Run: python3 screenshots/panorama.py [lang]   (English raws by default)
Writes previews/panorama-<option>-<lang>.png (both pictures side by side, with the store gap) and the two cut pictures.
"""
import os, sys
sys.argv = sys.argv[:1] + ["iphone"] + sys.argv[1:]
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import compose4 as c  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402
from compose import airplane_mode  # noqa: E402
from compose2 import device  # noqa: E402

LANG = sys.argv[2] if len(sys.argv) > 2 else "en"
RAW = os.path.join(HERE, "raw-i18n", "iphone", LANG)
W, H = c.W, c.H
PW = 2 * W
OUT = os.path.join(HERE, "previews")


def sky():
    g = Image.new("RGB", (2, H))
    for y in range(H):
        t = y / H
        col = tuple(int(a + (b - a) * t) for a, b in zip(c.TOP, c.BOTTOM))
        g.putpixel((0, y), col); g.putpixel((1, y), col)
    return g.resize((PW, H)).convert("RGBA")


def anton(d, text, size, maxw):
    f = ImageFont.truetype(c.ANTON, size)
    while d.textlength(text, font=f) > maxw:
        size -= 4; f = ImageFont.truetype(c.ANTON, size)
    return f


def text_block(img, lines, sub, x, y, align):
    d = ImageDraw.Draw(img)
    for line in lines:
        f = anton(d, line, c.HEAD, W - 200)
        w = d.textlength(line, font=f)
        d.text((x if align == "left" else x - w, y), line, font=f, fill="white")
        y += c.LINE
    fs = c.sf(c.SUBSIZE)
    w = d.textlength(sub, font=fs)
    d.text((x if align == "left" else x - w, y + 40), sub, font=fs, fill=(232, 240, 255))


def card(raw, crop, scale):
    part = raw.convert("RGB").crop(crop)
    part = part.resize((int(part.width * scale), int(part.height * scale)), Image.LANCZOS)
    return c.rounded(part, int(44 * scale))


def place(img, layer, xy, angle=0):
    if angle:
        layer = layer.rotate(angle, resample=Image.BICUBIC, expand=True)
    img = c.drop_shadow(img, layer, xy, 40, 120)
    img.alpha_composite(layer, xy)
    return img


def tilted(phone_raw, lift_left, lift_right):
    img = sky()
    dev = device(airplane_mode(phone_raw, "iphone"), "iphone", int(W * 0.74))
    dev = dev.rotate(-14, resample=Image.BICUBIC, expand=True)
    img = place(img, dev, (W - dev.width // 2 - 60, 620))
    l_raw, l_crop = lift_left
    r_raw, r_crop = lift_right
    img = place(img, card(l_raw, l_crop, 0.95), (90, 1250), angle=6)
    img = place(img, card(r_raw, r_crop, 1.45), (PW - 1080, 1050), angle=-6)
    text_block(img, ("NO SIGNAL.", "STILL TOGETHER."), "Message friends nearby over Bluetooth", 110, 190, "left")
    text_block(img, ("CHAT WITHOUT", "INTERNET"), "No signal, no SIM, no account", PW - 110, H - 600, "right")
    return img.convert("RGB")


def straight(phone_raw, lift_left, lift_right):
    img = sky()
    text_block(img, ("NO SIGNAL.", "STILL TOGETHER."), "Message friends nearby over Bluetooth", W // 2 + 420, 170, "right")
    text_block(img, ("CHAT WITHOUT", "INTERNET"), "No signal, no SIM, no account", W + W // 2 + 420, 170, "right")
    dev = device(airplane_mode(phone_raw, "iphone"), "iphone", int(W * 0.80))
    img = place(img, dev, (W - dev.width // 2, 760))
    l_raw, l_crop = lift_left
    r_raw, r_crop = lift_right
    img = place(img, card(l_raw, l_crop, 0.95), (80, 1500))
    img = place(img, card(r_raw, r_crop, 1.45), (PW - 1060, 1500))
    return img.convert("RGB")


def save(name, img):
    a, b = img.crop((0, 0, W, H)), img.crop((W, 0, PW, H))
    a.save(os.path.join(OUT, f"panorama-{name}-{LANG}-1.png")); b.save(os.path.join(OUT, f"panorama-{name}-{LANG}-2.png"))
    th = 1100; tw = int(W * th / H); gap = 40
    sheet = Image.new("RGB", (2 * tw + gap, th), "white")
    sheet.paste(a.resize((tw, th), Image.LANCZOS), (0, 0)); sheet.paste(b.resize((tw, th), Image.LANCZOS), (tw + gap, 0))
    sheet.save(os.path.join(OUT, f"panorama-{name}-{LANG}.png"))


if __name__ == "__main__":
    nearby = Image.open(os.path.join(RAW, "01_nearby.png"))
    chat = Image.open(os.path.join(RAW, "02_chat_voice.png"))
    left = (nearby, (50, 440, 1270, 780))
    right = (chat, (620, 880, 1290, 1055))
    save("A", tilted(chat, left, right))
    save("B", straight(chat, left, right))
    print("ok")
