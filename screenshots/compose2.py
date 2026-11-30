#!/usr/bin/env python3
"""Stylish App Store screenshots for Nearsend Chat: a realistic iPhone/iPad mockup (titanium edge, black bezel, side
buttons, glass sheen), a sky or night background with a network of phones, and an Anton headline with one highlighted
word. Reuses airplane_mode() from compose.py for the status bar.

usage: compose2.py <style: hero|tilt|night> <device: iphone|ipad> <raw.png> <out.png> <headline> <subline> [highlight] [callout] [bubble_y]
  highlight: the word(s) of the headline drawn in the accent colour (default: the last word)
  callout:   short text for the floating bubble in the "tilt" style
  bubble_y:  where the bubble sits, as a fraction of the device height (default 0.30)
"""
import math
import random
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from compose import airplane_mode, ANTON, SF, SIZES  # noqa: E402

ACCENT = (255, 222, 120)


def gradient(w, h, stops):
    col = Image.new("RGB", (1, h))
    px = col.load()
    for y in range(h):
        t = y / (h - 1)
        for (a, ca), (b, cb) in zip(stops, stops[1:]):
            if a <= t <= b:
                k = (t - a) / (b - a)
                px[0, y] = tuple(int(ca[i] + (cb[i] - ca[i]) * k) for i in range(3))
                break
    return col.resize((w, h))


def background(style, W, H, seed):
    rnd = random.Random(seed)
    if style == "night":
        bg = gradient(W, H, [(0, (6, 14, 38)), (0.55, (14, 34, 82)), (1, (30, 66, 140))]).convert("RGBA")
    else:
        bg = gradient(W, H, [(0, (30, 78, 154)), (0.5, (79, 134, 208)), (0.85, (169, 200, 238)), (1, (240, 214, 186))]).convert("RGBA")
        clouds = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        cd = ImageDraw.Draw(clouds)
        for _ in range(9):
            cx, cy = rnd.uniform(-0.1, 1.1) * W, rnd.uniform(0.25, 1.0) * H
            rw, rh = rnd.uniform(0.25, 0.5) * W, rnd.uniform(0.04, 0.08) * H
            cd.ellipse((cx - rw, cy - rh, cx + rw, cy + rh), fill=(255, 255, 255, rnd.randint(40, 80)))
        bg = Image.alpha_composite(bg, clouds.filter(ImageFilter.GaussianBlur(W * 0.05)))
    # a network of phones: dots, faint links, one glowing route
    net = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    nd = ImageDraw.Draw(net)
    pts = [(rnd.uniform(0, W), rnd.uniform(0.05 * H, H)) for _ in range(60)]
    link = (190, 220, 255, 70 if style == "night" else 45)
    for i, a in enumerate(pts):
        for b in pts[i + 1:]:
            if math.dist(a, b) < W * 0.2 and rnd.random() < 0.5:
                nd.line((a, b), fill=link, width=max(2, W // 600))
    for x, y in pts:
        r = rnd.uniform(0.004, 0.008) * W
        nd.ellipse((x - r, y - r, x + r, y + r), fill=(220, 236, 255, 150 if style == "night" else 110))
    bg = Image.alpha_composite(bg, net)
    if style == "night":
        glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        route = [(0.08 * W, 0.95 * H), (0.3 * W, 0.78 * H), (0.55 * W, 0.86 * H), (0.78 * W, 0.7 * H), (0.95 * W, 0.78 * H)]
        gd.line(route, fill=(110, 178, 255, 255), width=W // 90, joint="curve")
        for p in route:
            r = W * 0.018
            gd.ellipse((p[0] - r, p[1] - r, p[0] + r, p[1] + r), fill=(76, 155, 255, 255))
        bg = Image.alpha_composite(bg, glow.filter(ImageFilter.GaussianBlur(W * 0.012)))
        bg = Image.alpha_composite(bg, glow)
    return bg


def metal(w, h):
    """Brushed titanium: a diagonal grey gradient."""
    L = w + h
    g = gradient(1, L, [(0, (233, 237, 242)), (0.22, (138, 147, 163)), (0.45, (215, 220, 228)), (0.7, (110, 119, 134)), (1, (201, 207, 216))])
    g = g.resize((L, L)).rotate(35, resample=Image.BICUBIC)
    return g.crop((h // 2, h // 2, h // 2 + w, h // 2 + h)).convert("RGBA")


def device(shot, kind, screen_w):
    s = shot.convert("RGB").resize((screen_w, int(shot.height * screen_w / shot.width)), Image.LANCZOS)
    phone = kind == "iphone"
    bez = int(screen_w * (0.028 if phone else 0.022))
    ring = max(4, int(screen_w * (0.011 if phone else 0.007)))
    r_scr = int(screen_w * (0.125 if phone else 0.045))
    btn = int(ring * 1.6) if phone else 0
    W, H = s.width + 2 * (bez + ring) + 2 * btn, s.height + 2 * (bez + ring)
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ox = btn
    bw, bh = W - 2 * btn, H
    # side buttons (iPhone): action + volume on the left, power on the right
    if phone:
        bd = Image.new("L", (W, H), 0)
        d = ImageDraw.Draw(bd)
        for top, ln in ((0.17, 0.045), (0.25, 0.08), (0.35, 0.08)):
            d.rounded_rectangle((0, int(H * top), btn + ring, int(H * (top + ln))), btn // 2, fill=255)
        d.rounded_rectangle((W - btn - ring, int(H * 0.27), W - 1, int(H * 0.40)), btn // 2, fill=255)
        mm = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        mm.paste(metal(W, H), (0, 0))
        out.paste(mm, (0, 0), bd)
    # titanium edge, black bezel, screen
    body = Image.new("L", (bw, bh), 0)
    ImageDraw.Draw(body).rounded_rectangle((0, 0, bw - 1, bh - 1), r_scr + bez + ring, fill=255)
    out.paste(metal(bw, bh), (ox, 0), body)
    inner = Image.new("L", (bw, bh), 0)
    ImageDraw.Draw(inner).rounded_rectangle((ring, ring, bw - 1 - ring, bh - 1 - ring), r_scr + bez, fill=255)
    out.paste(Image.new("RGBA", (bw, bh), (6, 8, 12, 255)), (ox, 0), inner)
    mask = Image.new("L", s.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, s.width - 1, s.height - 1), r_scr, fill=255)
    out.paste(s, (ox + ring + bez, ring + bez), mask)
    # glass sheen: a faint diagonal highlight across the screen
    sheen = Image.new("L", s.size, 0)
    sd = ImageDraw.Draw(sheen)
    sd.polygon([(0, 0), (int(s.width * 0.55), 0), (0, int(s.height * 0.42))], fill=26)
    sheen = sheen.filter(ImageFilter.GaussianBlur(s.width * 0.04))
    sheen = Image.composite(sheen, Image.new("L", s.size, 0), mask)
    white = Image.new("RGBA", s.size, (255, 255, 255, 0))
    white.putalpha(sheen)
    out.alpha_composite(white, (ox + ring + bez, ring + bez))
    return out


def shadowed(canvas, dev, x, y, blur, alpha=120):
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    a = dev.getchannel("A").point(lambda v: alpha if v > 0 else 0)
    tint = Image.new("RGBA", dev.size, (10, 30, 70, 255))
    tint.putalpha(a)
    sh.paste(tint, (x + int(blur * 0.3), y + int(blur * 0.8)), tint)
    canvas = Image.alpha_composite(canvas, sh.filter(ImageFilter.GaussianBlur(blur)))
    canvas.alpha_composite(dev, (x, y))
    return canvas


def wrap(d, text, font, max_w):
    words, lines, line = text.split(), [], ""
    for w in words:
        t = (line + " " + w).strip()
        if d.textlength(t, font=font) <= max_w:
            line = t
        else:
            lines.append(line); line = w
    lines.append(line)
    return lines


def headline(canvas, text, sub, highlight, W, H, kind, style):
    d = ImageDraw.Draw(canvas)
    margin = int(W * 0.07)
    hf = ImageFont.truetype(ANTON, int(W * (0.112 if kind == "iphone" else 0.078)))
    sf = ImageFont.truetype(SF, int(W * (0.040 if kind == "iphone" else 0.029)))
    hi = set((highlight or text.split()[-1]).upper().split())
    y = int(H * 0.05)
    for line in wrap(d, text.upper(), hf, W - 2 * margin):
        words = line.split()
        lw = d.textlength(line, font=hf)
        x = (W - lw) / 2
        for i, wd in enumerate(words):
            piece = wd + (" " if i < len(words) - 1 else "")
            col = ACCENT if wd.strip(".,!?") in hi else (255, 255, 255)
            d.text((x + 4, y + 5), wd, font=hf, fill=(10, 30, 70, 90))
            d.text((x, y), wd, font=hf, fill=col)
            x += d.textlength(piece, font=hf)
        y += int(hf.size * 1.06)
    y += int(H * 0.014)
    for line in wrap(d, sub, sf, W - 2 * margin):
        lw = d.textlength(line, font=sf)
        d.text(((W - lw) / 2, y), line, font=sf, fill=(255, 255, 255, 235 if style != "night" else 215))
        y += int(sf.size * 1.32)
    return y


def bubble(text, W):
    f = ImageFont.truetype(SF, int(W * 0.038))
    try:
        f.set_variation_by_name("Semibold")
    except Exception:
        pass
    tmp = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    tw = int(tmp.textlength(text, font=f))
    pad = int(W * 0.035)
    bw, bh = tw + 2 * pad, int(f.size * 2.2)
    b = Image.new("RGBA", (bw + 60, bh + 60), (0, 0, 0, 0))
    sh = Image.new("RGBA", b.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((30, 40, 30 + bw, 40 + bh), bh // 2, fill=(10, 30, 70, 110))
    b = Image.alpha_composite(b, sh.filter(ImageFilter.GaussianBlur(14)))
    bd = ImageDraw.Draw(b)
    bd.rounded_rectangle((30, 30, 30 + bw, 30 + bh), bh // 2, fill=(47, 111, 224, 255))
    bd.text((30 + pad, 30 + (bh - f.size) / 2 - f.size * 0.12), text, font=f, fill="white")
    return b


def main(style, kind, raw, out, text, sub, highlight="", callout="", bubble_y="0.30"):
    W, H = SIZES[kind]
    canvas = background(style, W, H, seed=hash(raw) % 1000)
    top = headline(canvas, text, sub, highlight, W, H, kind, style) + int(H * 0.03)
    shot = airplane_mode(Image.open(raw), kind)
    if style == "hero":
        sw = int(W * (0.80 if kind == "iphone" else 0.80))
        dev = device(shot, kind, sw)
        x = (W - dev.width) // 2
        canvas = shadowed(canvas, dev, x, top, int(W * 0.035))  # runs off the bottom edge on purpose
    elif style == "tilt":
        sw = int(W * (0.70 if kind == "iphone" else 0.74))
        dev = device(shot, kind, sw).rotate(-6, resample=Image.BICUBIC, expand=True)
        x = (W - dev.width) // 2 + int(W * 0.03)
        canvas = shadowed(canvas, dev, x, top, int(W * 0.04))
        if callout:
            b = bubble(callout, W)
            canvas.alpha_composite(b, (max(10, int(W * 0.05)), top + int(dev.height * float(bubble_y or 0.30))))
    else:  # night: straight device, fully visible, with a soft blue glow behind it
        sw = int(W * (0.72 if kind == "iphone" else 0.78))
        dev = device(shot, kind, sw)
        max_h = H - top - int(H * 0.025)
        if dev.height > max_h:
            k = max_h / dev.height
            dev = dev.resize((int(dev.width * k), max_h), Image.LANCZOS)
        x = (W - dev.width) // 2
        halo = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        ImageDraw.Draw(halo).rounded_rectangle((x, top, x + dev.width, top + dev.height), int(dev.width * 0.15), fill=(70, 150, 255, 120))
        canvas = Image.alpha_composite(canvas, halo.filter(ImageFilter.GaussianBlur(W * 0.06)))
        canvas.alpha_composite(dev, (x, top))
    canvas.convert("RGB").save(out, "PNG")
    print("wrote", out, canvas.size)


if __name__ == "__main__":
    main(*sys.argv[1:])
