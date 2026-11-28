#!/usr/bin/env python3
"""App Store screenshots for Nearsend Chat: sky background, Anton headline, the app screen in a phone/tablet frame.

Status bar: the simulator can't show Airplane Mode, so captures are made with cellular hidden and Wi-Fi dimmed
(`simctl status_bar ... --cellularMode notSupported --wifiMode failed`), and this script paints the SF Symbol
"airplane" where the Wi-Fi icon was.

usage: compose.py <device: iphone|ipad> <raw.png> <out.png> <headline> <subline>
"""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = __file__.rsplit("/", 1)[0]
ANTON = HERE + "/../NearsendChatiOS/Sources/Resources/Anton-Regular.ttf"
SF = "/System/Library/Fonts/SFNS.ttf"
PLANE = HERE + "/plane.png"

SIZES = {"iphone": (1320, 2868), "ipad": (2064, 2752)}
SKY = [(0.0, (0x35, 0x6C, 0xB5)), (0.45, (0x6D, 0x9B, 0xD6)), (0.8, (0xA9, 0xC4, 0xE6)), (1.0, (0xEC, 0xD2, 0xB0))]


def sky(w, h):
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        for i in range(len(SKY) - 1):
            (a, ca), (b, cb) = SKY[i], SKY[i + 1]
            if a <= t <= b:
                k = (t - a) / (b - a)
                c = tuple(int(ca[j] + (cb[j] - ca[j]) * k) for j in range(3))
                break
        for x in range(w):
            px[x, y] = c
    return img


def airplane_mode(shot, device):
    """Replace the dimmed Wi-Fi icon with the airplane symbol, in the status bar's own text colour."""
    im = shot.convert("RGB")
    if device == "iphone":
        box, clock = (979, 72, 1042, 120), (150, 60, 340, 130)
    else:
        box, clock = find_ipad_wifi(im)
    x0, y0, x1, y1 = box
    # status bar text colour: the clock pixel furthest from the background
    bg_clock = im.getpixel((clock[0], clock[1]))
    ink = max((im.getpixel((x, y)) for x in range(clock[0], clock[2], 2) for y in range(clock[1], clock[3], 2)),
              key=lambda p: sum(abs(a - b) for a, b in zip(p, bg_clock)))
    ink = (255, 255, 255) if sum(ink) > 380 else (0, 0, 0)
    # paint over the Wi-Fi icon with the background just left of it, row by row (keeps any gradient)
    d = im.load()
    for y in range(y0, y1 + 1):
        c = d[x0 - 8, y]
        for x in range(x0, x1 + 1):
            d[x, y] = c
    plane = Image.open(PLANE).convert("RGBA")
    h = int((y1 - y0) * 0.95)
    plane = plane.resize((int(plane.width * h / plane.height), h), Image.LANCZOS)
    tint = Image.new("RGBA", plane.size, ink + (255,))
    tint.putalpha(plane.getchannel("A"))
    im.paste(tint, (x1 - plane.width + 2, y0 + (y1 - y0 - h) // 2 + 1), tint)
    return im


def find_ipad_wifi(im):
    """iPad: icons sit at the top right; the Wi-Fi glyph is the blob just left of the battery."""
    w = im.width
    bg = im.getpixel((w - 400, 20))
    cols = []
    for x in range(w - 260, w - 20):
        if any(sum(abs(a - b) for a, b in zip(im.getpixel((x, y)), bg)) > 60 for y in range(10, 60)):
            cols.append(x)
    # group columns into blobs; battery is the right-most, Wi-Fi the one before it
    blobs, start = [], cols[0]
    for a, b in zip(cols, cols[1:] + [10 ** 6]):
        if b - a > 6:
            blobs.append((start, a)); start = b
    wx0, wx1 = blobs[-2]
    ys = [y for y in range(5, 70) for x in range(wx0, wx1 + 1)
          if sum(abs(a - b) for a, b in zip(im.getpixel((x, y)), bg)) > 60]
    return (wx0 - 3, min(ys) - 3, wx1 + 3, max(ys) + 3), (40, 15, 220, 60)


def frame(shot, device, width):
    """The screen in a dark rounded frame, like the device itself."""
    s = shot.resize((width, int(shot.height * width / shot.width)), Image.LANCZOS)
    bezel = int(width * (0.035 if device == "iphone" else 0.025))
    r_screen = int(width * (0.125 if device == "iphone" else 0.045))
    W, H = s.width + 2 * bezel, s.height + 2 * bezel
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    body = Image.new("L", (W, H), 0)
    ImageDraw.Draw(body).rounded_rectangle((0, 0, W - 1, H - 1), r_screen + bezel, fill=255)
    out.paste(Image.new("RGBA", (W, H), (18, 22, 30, 255)), (0, 0), body)
    mask = Image.new("L", s.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, s.width - 1, s.height - 1), r_screen, fill=255)
    out.paste(s, (bezel, bezel), mask)
    return out


def wrap(draw, text, font, max_w):
    words, lines, line = text.split(), [], ""
    for w in words:
        t = (line + " " + w).strip()
        if draw.textlength(t, font=font) <= max_w:
            line = t
        else:
            lines.append(line); line = w
    lines.append(line)
    return lines


def main(device, raw, out, headline, subline):
    W, H = SIZES[device]
    canvas = sky(W, H).convert("RGBA")
    d = ImageDraw.Draw(canvas)
    margin = int(W * 0.07)
    hfont = ImageFont.truetype(ANTON, int(W * (0.105 if device == "iphone" else 0.075)))
    sfont = ImageFont.truetype(SF, int(W * (0.042 if device == "iphone" else 0.030)))
    y = int(H * 0.045)
    for line in wrap(d, headline.upper(), hfont, W - 2 * margin):
        lw = d.textlength(line, font=hfont)
        d.text(((W - lw) / 2 + 3, y + 4), line, font=hfont, fill=(20, 50, 100, 90))
        d.text(((W - lw) / 2, y), line, font=hfont, fill="white")
        y += int(hfont.size * 1.08)
    y += int(H * 0.018)
    for line in wrap(d, subline, sfont, W - 2 * margin):
        lw = d.textlength(line, font=sfont)
        d.text(((W - lw) / 2, y), line, font=sfont, fill=(255, 255, 255, 235))
        y += int(sfont.size * 1.3)
    top = y + int(H * 0.025)

    shot = airplane_mode(Image.open(raw), device)
    fw = int(W * (0.80 if device == "iphone" else 0.84))
    dev = frame(shot, device, fw - 2 * int(fw * (0.035 if device == "iphone" else 0.025)))
    max_h = H - top - int(H * 0.03)
    if dev.height > max_h:   # keep the whole device on the canvas
        k = max_h / dev.height
        dev = dev.resize((int(dev.width * k), max_h), Image.LANCZOS)
    x = (W - dev.width) // 2
    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((x + 10, top + 30, x + dev.width - 10, top + dev.height + 20),
                                             int(dev.width * 0.14), fill=(15, 40, 90, 110))
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(40)))
    canvas.paste(dev, (x, top), dev)
    canvas.convert("RGB").save(out, "PNG")
    print("wrote", out, canvas.size)


if __name__ == "__main__":
    main(*sys.argv[1:6])
