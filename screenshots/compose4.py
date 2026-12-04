#!/usr/bin/env python3
"""App Store pictures for Nearsend 1.0.2, style A "brand blue" (chosen 4 Dec 2026), in the manner of the top apps:
one brand colour, a bold 2-line headline in the app's own Anton font, a short subline, a large phone running off the
bottom, and one real part of the screen lifted out and enlarged where it sits.

Only real app screens are used (raw/iphone). Run: python3 screenshots/compose4.py
Writes final-1.0.2/iphone/NN_name.png (1320x2868) and a contact sheet.
"""
import os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from compose import airplane_mode  # noqa: E402
from compose2 import device  # noqa: E402

RAW = os.path.join(HERE, "raw", "iphone")
OUT = os.path.join(HERE, "final-1.0.2", "iphone")
ANTON = os.path.join(HERE, "..", "NearsendChatiOS", "Sources", "Resources", "Anton-Regular.ttf")
SF = "/System/Library/Fonts/SFNS.ttf"
W, H = 1320, 2868
TOP, BOTTOM = (47, 111, 224), (22, 66, 170)       # Nearsend blue, as in the app
PHONE_W = 0.80                                     # phone screen width as a share of the picture

# name, raw screen, headline (2 lines), subline, the part to lift out (x0, y0, x1, y1 on the raw screen)
SLIDES = [
    ("01_still_together", "01_nearby.png", ("NO SIGNAL.", "STILL TOGETHER."), "Message friends nearby over Bluetooth", (50, 440, 1270, 780)),
    ("02_no_internet", "02_chat_voice.png", ("CHAT WITHOUT", "INTERNET"), "No signal, no SIM, no account", (620, 880, 1290, 1055)),
    ("03_travel_further", "03_chats.png", ("YOUR MESSAGES", "TRAVEL FURTHER"), "Other phones with the app pass them along", (60, 1540, 1260, 1750)),
    ("04_group", "04b_group.png", ("STAY CONNECTED", "WITH YOUR GROUP"), "Group chats, encrypted for each member", (40, 690, 920, 880)),
    ("05_adventures", "06_announcements.png", ("BUILT FOR YOUR", "ADVENTURES"), "Festivals, hikes, cruises and power cuts", (60, 1840, 1260, 2160)),
    ("06_private", "07b_privacy.png", ("PRIVATE", "CONVERSATIONS"), "End-to-end encrypted. No account, no servers", (60, 450, 1260, 910)),
    ("07_more_than_text", "05_photo.png", ("SHARE MORE", "THAN TEXT"), "Photos, voice messages and small files", (550, 1250, 1275, 1800)),
    ("08_ready", "04_sos.png", ("READY WHEN THE", "NETWORK ISN'T"), "Send an SOS to phones nearby", (60, 890, 1260, 1150)),
]


def sky():
    g = Image.new("RGB", (1, H))
    for y in range(H):
        t = y / H
        g.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
    return g.resize((W, H)).convert("RGBA")


def sf(size, weight="Semibold"):
    f = ImageFont.truetype(SF, size)
    try:
        f.set_variation_by_name(weight)
    except Exception:
        pass
    return f


def drop_shadow(img, layer, xy, blur, alpha):
    a = layer.getchannel("A").point(lambda v: alpha if v else 0)
    s = Image.new("RGBA", layer.size, (6, 22, 60, 255)); s.putalpha(a)
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0)); sh.paste(s, (xy[0], xy[1] + 28), s)
    return Image.alpha_composite(img, sh.filter(ImageFilter.GaussianBlur(blur)))


def rounded(im, r):
    m = Image.new("L", im.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, im.width - 1, im.height - 1), r, fill=255)
    out = im.convert("RGBA"); out.putalpha(m)
    return out


def render(raw, lines, sub, crop):
    img = sky()
    d = ImageDraw.Draw(img)
    fa = ImageFont.truetype(ANTON, 168)
    y = 170
    for line in lines:
        w = d.textlength(line, font=fa)
        if w > W - 120:                                   # long words: shrink to fit the margins
            fa2 = ImageFont.truetype(ANTON, int(168 * (W - 120) / w)); w = d.textlength(line, font=fa2)
            d.text(((W - w) / 2, y), line, font=fa2, fill="white")
        else:
            d.text(((W - w) / 2, y), line, font=fa, fill="white")
        y += 190
    fs = sf(54)
    w = d.textlength(sub, font=fs)
    d.text(((W - w) / 2, y + 45), sub, font=fs, fill=(232, 240, 255))

    shot = airplane_mode(Image.open(os.path.join(RAW, raw)), "iphone")
    sw = int(W * PHONE_W)
    dev = device(shot, "iphone", sw)
    x, top = (W - dev.width) // 2, y + 210
    img = drop_shadow(img, dev, (x, top), 40, 110)
    img.alpha_composite(dev, (x, top))

    # Where the part sits on the phone screen (same maths as compose2.device: bezel, ring, side buttons).
    k = sw / shot.width
    bez = int(sw * 0.028); ring = max(4, int(sw * 0.011)); btn = int(ring * 1.6)
    sx, sy = x + btn + bez + ring, top + bez + ring
    cx0, cy0, cx1, cy1 = crop
    centre = (sx + (cx0 + cx1) / 2 * k, sy + (cy0 + cy1) / 2 * k)
    part = Image.open(os.path.join(RAW, raw)).convert("RGB").crop(crop)
    scale = min(1.38 * k, (W - 120) / part.width)
    part = rounded(part.resize((int(part.width * scale), int(part.height * scale)), Image.LANCZOS), int(44 * scale / k))
    px = int(min(max(centre[0] - part.width / 2, 60), W - 60 - part.width))
    py = int(min(max(centre[1] - part.height / 2, top + 120), H - 140 - part.height))
    img = drop_shadow(img, part, (px, py), 30, 140)
    img.alpha_composite(part, (px, py))
    return img.convert("RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    pics = []
    for name, raw, lines, sub, crop in SLIDES:
        im = render(raw, lines, sub, crop)
        im.save(os.path.join(OUT, name + ".png")); pics.append(im); print("wrote", name)
    th = 1000; tw = int(W * th / H)
    sheet = Image.new("RGB", (len(pics) * (tw + 24) - 24, th), "white")
    for i, p in enumerate(pics):
        sheet.paste(p.resize((tw, th), Image.LANCZOS), (i * (tw + 24), 0))
    sheet.save(os.path.join(HERE, "previews", "store-1.0.2-brand-blue.png"))


if __name__ == "__main__":
    main()
