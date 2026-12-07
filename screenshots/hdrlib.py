import math, os, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter
R = "/Users/zakariakaab/Nearsend/nearsend-chat"
ANTON = R + "/NearsendChatiOS/Sources/Resources/Anton-Regular.ttf"
SF = "/System/Library/Fonts/SFNS.ttf"
EMO = "/System/Library/Fonts/Apple Color Emoji.ttc"
OUT = R + "/screenshots/previews"
W, H = 5244, 2950
SX, SY, SW, SH = 1921, 660, 1402, 962           # Apple's safe area for the universal asset
CX, CY = SX + SW // 2, SY + SH // 2
NAVY = (14, 27, 61); BLUE = (37, 99, 235); SOFT = (120, 160, 235)

def sky():
    g = Image.new("RGB", (1, H))
    for y in range(H):
        t = y / (H - 1)
        g.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip((243, 247, 253), (200, 214, 238))))
    img = g.resize((W, H)).convert("RGBA")
    m = Image.new("L", (W // 8, H // 8), 0)
    ImageDraw.Draw(m).ellipse(((CX - 1500) // 8, (CY - 1100) // 8, (CX + 1500) // 8, (CY + 1100) // 8), fill=150)
    m = m.filter(ImageFilter.GaussianBlur(40)).resize((W, H), Image.BILINEAR)
    img.paste(Image.new("RGBA", (W, H), (255, 255, 255, 255)), (0, 0), m)
    return img

def rings(img, cx, cy, n=7, step=260, a0=90):
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(lay)
    for i in range(1, n + 1):
        r = i * step; a = max(18, a0 - i * 9)
        d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(80, 120, 220, a), width=6)
    img.alpha_composite(lay)

def sweep(img, cx, cy, r=1100, start=200, span=55):
    q = 4; m = Image.new("L", (W // q, H // q), 0); d = ImageDraw.Draw(m)
    for k in range(span):
        d.pieslice(((cx - r) // q, (cy - r) // q, (cx + r) // q, (cy + r) // q), start + k, start + k + 1.2, fill=int(55 * (k / span) ** 2))
    m = m.filter(ImageFilter.GaussianBlur(3)).resize((W, H), Image.BILINEAR)
    img.paste(Image.new("RGBA", (W, H), (60, 110, 235, 255)), (0, 0), Image.eval(m, lambda v: v))

def emoji(ch, size):
    f = ImageFont.truetype(EMO, 160)
    t = Image.new("RGBA", (200, 200), (0, 0, 0, 0))
    ImageDraw.Draw(t).text((20, 10), ch, font=f, embedded_color=True)
    t = t.crop(t.getbbox())
    return t.resize((size, int(size * t.height / t.width)), Image.LANCZOS)

def shadow(img, box, rad, a=60, blur=40):
    x0, y0, x1, y1 = box; p = blur * 3
    m = Image.new("L", (x1 - x0 + 2 * p, y1 - y0 + 2 * p), 0)
    ImageDraw.Draw(m).rounded_rectangle((p, p, p + x1 - x0, p + y1 - y0), rad, fill=a)
    m = m.filter(ImageFilter.GaussianBlur(blur))
    img.paste(Image.new("RGBA", m.size, (20, 40, 90, 255)), (x0 - p, y0 - p), m)

def avatar(img, x, y, ch, col, r=150, ring=True):
    shadow(img, (x - r, y - r + 30, x + r, y + r + 30), r)
    d = ImageDraw.Draw(img)
    if ring: d.ellipse((x - r - 18, y - r - 18, x + r + 18, y + r + 18), fill=(255, 255, 255, 255))
    d.ellipse((x - r, y - r, x + r, y + r), fill=col + (255,))
    e = emoji(ch, int(r * 1.15)); img.alpha_composite(e, (x - e.width // 2, y - e.height // 2))
    gd = int(r * 0.26); gx, gy = x + int(r * 0.72), y + int(r * 0.72)
    d.ellipse((gx - gd - 10, gy - gd - 10, gx + gd + 10, gy + gd + 10), fill=(255, 255, 255, 255))
    d.ellipse((gx - gd, gy - gd, gx + gd, gy + gd), fill=(46, 160, 90, 255))

def dotted(img, a, b, col=BLUE, w=14, gap=46):
    d = ImageDraw.Draw(img); (x1, y1), (x2, y2) = a, b
    L = math.hypot(x2 - x1, y2 - y1); n = int(L // gap)
    for i in range(n + 1):
        t = i / max(n, 1); x = x1 + (x2 - x1) * t; y = y1 + (y2 - y1) * t
        d.ellipse((x - w, y - w, x + w, y + w), fill=col + (200,))

def bubble(img, x, y, text, size=96, mine=True):
    f = ImageFont.truetype(SF, size); f.set_variation_by_name("Semibold") if hasattr(f, "set_variation_by_name") else None
    d0 = ImageDraw.Draw(img); tw = d0.textlength(text, font=f)
    w, h = int(tw + 2 * 70), int(size * 1.9)
    shadow(img, (x, y + 30, x + w, y + h + 30), h // 2)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((x, y, x + w, y + h), h // 2, fill=(BLUE if mine else (255, 255, 255)) + (255,))
    d.text((x + 70, y + h // 2), text, font=f, fill=(255, 255, 255) if mine else NAVY, anchor="lm")
    return w, h

def headline(img, l1, l2, size=330):
    d = ImageDraw.Draw(img); pad = 40
    while True:
        f = ImageFont.truetype(ANTON, size); w1 = d.textlength(l1, font=f); w2 = d.textlength(l2, font=f)
        if max(w1, w2 + 2 * pad) <= SW - 40: break
        size -= 6
    pad = 40; y1 = CY - size - 10; y2 = CY + 40
    d.text((CX - w1 / 2, y1), l1, font=f, fill=NAVY)
    d.rounded_rectangle((CX - w2 / 2 - pad, y2 - 10, CX + w2 / 2 + pad, y2 + size * 1.33), 50, fill=BLUE)
    d.text((CX - w2 / 2, y2), l2, font=f, fill=(255, 255, 255))

PEOPLE = [("🦊", (240, 110, 60)), ("⚽", (60, 150, 80)), ("🦄", (130, 80, 200)), ("🐼", (90, 110, 140)),
          ("🎸", (230, 160, 40)), ("🌻", (240, 190, 60)), ("🐙", (220, 90, 130)), ("🚲", (60, 140, 200))]

def option_text_bg():
    img = sky(); rings(img, CX, CY, n=9, step=300, a0=70); sweep(img, CX, CY, r=1500, start=150)
    pos = [(560, 900), (1250, 2150), (900, 1600), (4100, 700), (4700, 1500), (3900, 2250), (200, 2300), (5050, 2500)]
    for (a, b) in [(0, 2), (2, 1), (1, 6), (3, 4), (4, 5), (5, 7)]: dotted(img, pos[a], pos[b], col=SOFT, w=10)
    for (x, y), (ch, col) in zip(pos, PEOPLE): avatar(img, x, y, ch, col, r=170)
    return img

def option_scene(talk=True):
    img = sky(); rings(img, CX, CY + 60, n=8, step=260); sweep(img, CX, CY + 60, r=1300)
    me = (CX, CY + 60)
    near = [(CX - 520, CY - 60), (CX + 520, CY + 40), (CX + 180, CY + 380)]
    far = [(CX - 1500, CY + 250), (CX + 1550, CY + 420), (CX - 2350, CY - 380), (CX + 2350, CY - 300)]
    for p in near: dotted(img, me, p)
    for a, b in [(near[0], far[0]), (far[0], far[2]), (near[1], far[1]), (far[1], far[3])]: dotted(img, a, b, col=SOFT, w=11)
    d = ImageDraw.Draw(img); r = 120
    d.ellipse((me[0] - r - 30, me[1] - r - 30, me[0] + r + 30, me[1] + r + 30), fill=(37, 99, 235, 70))
    d.ellipse((me[0] - r, me[1] - r, me[0] + r, me[1] + r), fill=(255, 255, 255, 255))
    d.ellipse((me[0] - r + 28, me[1] - r + 28, me[0] + r - 28, me[1] + r - 28), fill=BLUE + (255,))
    for p, (ch, col) in zip(near + far, PEOPLE): avatar(img, p[0], p[1], ch, col, r=150 if p in near else 125)
    if not talk: return img
    bubble(img, SX + 30, SY + 10, "Meet at the main stage?", 84, mine=True)
    w, h = bubble(img, 0, -1000, "On my way!", 80, mine=False)
    bubble(img, SX + SW - w - 30, SY + 200, "On my way!", 80, mine=False)
    return img

def preview(img, name):
    full = img.convert("RGB"); full.save(f"{OUT}/header-{name}.png", optimize=True)
    p = full.copy(); d = ImageDraw.Draw(p)
    d.rectangle((SX, SY, SX + SW, SY + SH), outline=(230, 40, 40), width=10)
    p.resize((W // 4, H // 4), Image.LANCZOS).save(f"{OUT}/header-{name}-safe.png")
    # how the 21:9 header and 3:2 search crops (centred on the safe area) would look
    for tag, ar in (("phone", 3 / 2),):
        ch = H; cw = int(ch * ar)
        x0 = max(0, min(W - cw, CX - cw // 2)); full.crop((x0, 0, x0 + cw, ch)).resize((cw // 4, ch // 4), Image.LANCZOS).save(f"{OUT}/header-{name}-3x2.png")

