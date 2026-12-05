#!/usr/bin/env python3
"""Rough mockups of three iPad layouts (landscape 2752x2064), pieced together from real app screens. Preview only."""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
H = os.path.dirname(os.path.abspath(__file__))
R = lambda k, n: Image.open(os.path.join(H, "raw", k, n)).convert("RGB")
OUT = os.path.join(H, "previews", "ipad-layout")
W, HT = 2752, 2064
SF = "/System/Library/Fonts/SFNS.ttf"
ANTON = os.path.join(H, "..", "NearsendChatiOS", "Sources", "Resources", "Anton-Regular.ttf")
def sf(n, w="Semibold"):
    f = ImageFont.truetype(SF, n)
    try: f.set_variation_by_name(w)
    except Exception: pass
    return f

chats, nearby, chat = R("iphone", "03_chats.png"), R("iphone", "01_nearby.png"), R("ipad", "02_chat.png")

def sky():
    col = chats.crop((6, 0, 7, chats.height)).resize((W, HT))
    return col

def status(img):
    d = ImageDraw.Draw(img)
    img.paste(sky().crop((0, 0, W, 56)), (0, 0))
    d.text((40, 14), "09:41  Sat 5 Dec", font=sf(30), fill="white")
    d.rounded_rectangle((W - 110, 18, W - 50, 44), 8, fill="white")

def fit(im, w, h, band):
    """Scale to width w, then add or remove rows at the empty band (y in scaled pixels) to reach height h."""
    k = w / im.width
    im = im.resize((w, round(im.height * k)), Image.LANCZOS)
    if im.height > h:
        cut = im.height - h
        top, bot = im.crop((0, 0, w, band)), im.crop((0, band + cut, w, im.height))
    else:
        cut = h - im.height
        top, bot = im.crop((0, 0, w, band)), im.crop((0, band, w, im.height))
    out = Image.new("RGB", (w, h))
    out.paste(top, (0, 0))
    if im.height < h:
        out.paste(im.crop((0, band, w, band + 1)).resize((w, cut)), (0, band))
        out.paste(bot, (0, band + cut))
    else:
        out.paste(bot, (0, band))
    return out

def hide_back(panel):
    # In a split view the open chat has no back button: paint the header colour over it, row by row.
    k = panel.width / chat.width
    x1, y1 = int(300 * k), int(330 * k)
    px = panel.load()
    for y in range(y1):
        c = px[x1 + 20, y]
        for x in range(0, x1): px[x, y] = c

def no_phone_bar(img, x, w, k):
    # The list comes from an iPhone screen: hide its status bar and Dynamic Island.
    img.paste(sky().crop((x, 0, x + w, int(170 * k))), (x, 0))

def lifted(part):
    # Only the cards and text, not the sky behind them (it would show as a rectangle).
    m = part.convert("L").point(lambda v: 255 if v > 200 else 0)
    m = m.filter(ImageFilter.MaxFilter(41)).filter(ImageFilter.MinFilter(41)).filter(ImageFilter.GaussianBlur(1.5))   # fill the pictures in the cards
    return m

def select_row(img, box):
    d = ImageDraw.Draw(img, "RGBA")
    d.rounded_rectangle(box, 30, outline=(40, 110, 230, 255), width=7)

def divider(img, x):
    ImageDraw.Draw(img, "RGBA").rectangle((x - 1, 0, x + 1, HT), fill=(255, 255, 255, 140))

def label(img, title):
    pass

# A: two columns, chats list next to the open chat; tabs stay at the bottom of the list.
def option_a():
    img = sky()
    left = chats.resize((950, round(chats.height * 950 / chats.width)), Image.LANCZOS).crop((0, 0, 950, HT))
    img.paste(left, (0, 0))
    k = 950 / chats.width
    no_phone_bar(img, 0, 950, k)
    select_row(img, (int(20 * 3 * k), int(334 * 3 * k), int(419 * 3 * k), int(410 * 3 * k)))
    right = fit(chat, W - 960, HT - 50, 1150)
    hide_back(right)
    img.paste(right, (960, 50)); divider(img, 955)
    status(img); return img

# B: a sidebar with the four sections, then the list, then the open chat.
def option_b():
    img = sky()
    side = Image.new("RGB", (560, HT), (232, 240, 252)); img.paste(side, (0, 0))
    d = ImageDraw.Draw(img)
    d.text((48, 110), "NEARSEND", font=ImageFont.truetype(ANTON, 84), fill=(23, 43, 90))
    icons = [(78, "Nearby"), (172, "Chats"), (266, "SOS"), (361, "You")]
    for i, (cx, name) in enumerate(icons):
        y = 290 + i * 130
        if name == "Chats": d.rounded_rectangle((28, y - 14, 532, y + 104), 26, fill=(205, 222, 250))
        ic = chats.crop((cx * 3 - 70, 2650, cx * 3 + 70, 2735)).resize((112, 68), Image.LANCZOS)
        img.paste(ic, (50, y + 8))
        d.text((190, y + 14), name, font=sf(50), fill=(23, 43, 90))
    lst = chats.crop((0, 0, chats.width, 2600))
    lst = fit(lst, 900, HT, 1300)
    img.paste(lst, (566, 0))
    k = 900 / chats.width
    no_phone_bar(img, 566, 900, k)
    select_row(img, (566 + int(20 * 3 * k), int(334 * 3 * k), 566 + int(419 * 3 * k), int(410 * 3 * k)))
    right = fit(chat, W - 1476, HT - 50, 1000)
    hide_back(right)
    img.paste(right, (1476, 50)); divider(img, 563); divider(img, 1471)
    status(img); return img

# C: the phone layout, but each screen spreads out: on Nearby the radar and the people sit side by side.
def option_c():
    img = sky()
    s = 0.86
    def part(box): 
        p = nearby.crop(box); return p.resize((round(p.width * s), round(p.height * s)), Image.LANCZOS)
    head, card, radar, people = part((0, 180, 700, 350)), part((0, 430, 1320, 790)), part((0, 800, 1320, 1785)), part((0, 1790, 1320, 2610))
    for part, xy in ((head, (60, 70)), (card, (60, 240)), (radar, (60, 240 + card.height + 10)), (people, (60 + card.width + 40, 240))):
        img.paste(part, xy, lifted(part))
    bar = chats.crop((60, 2610, 1260, 2820)); bar = bar.resize((round(bar.width * s), round(bar.height * s)), Image.LANCZOS)
    nbar = nearby.crop((60, 2610, 1260, 2820)).resize(bar.size, Image.LANCZOS)
    img.paste(nbar, ((W - nbar.width) // 2, HT - nbar.height - 30))
    status(img); return img

pics = [("A  Chat list beside the open chat", option_a()), ("B  Sidebar, chat list and open chat", option_b()),
        ("C  Phone layout, spread out (Nearby shown)", option_c())]
os.makedirs(OUT, exist_ok=True)
for i, (t, p) in enumerate(pics): p.save(os.path.join(OUT, "option_%s.png" % "abc"[i]))
tw = 1300; th = round(HT * tw / W)
sheet = Image.new("RGB", (tw, (th + 90) * 3), "white"); d = ImageDraw.Draw(sheet)
for i, (t, p) in enumerate(pics):
    y = i * (th + 90); d.text((10, y + 20), t, font=sf(44), fill=(20, 30, 60))
    sheet.paste(p.resize((tw, th), Image.LANCZOS), (0, y + 80))
sheet.save(os.path.join(OUT, "options.png")); print("ok")
