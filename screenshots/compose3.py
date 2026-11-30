#!/usr/bin/env python3
"""Clean editorial App Store pictures for Nearsend Chat, in the spirit of Wispr Flow's: a light background, a large serif
headline (Apple's New York) with one word in blue italics, and the app on a flat, realistic iPhone/iPad.
A "hand" page puts the real app screen into a photo of a hand holding a phone with a green screen.

usage:
  compose3.py clean <iphone|ipad> <raw.png> <out.png> "<line 1>" "<line 2>" <italic word>
  compose3.py hand  <photo.png> <raw.png> <out.png> "<line 1>" "<line 2>" <italic word> [quote]
"""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from compose import airplane_mode, SIZES, SF  # noqa: E402
from compose2 import device, gradient  # noqa: E402

SERIF = "/System/Library/Fonts/NewYork.ttf"
SERIF_I = "/System/Library/Fonts/NewYorkItalic.ttf"
INK = (16, 32, 64)
BLUE = (47, 111, 224)


def serif(size, italic=False):
    f = ImageFont.truetype(SERIF_I if italic else SERIF, size)
    try:
        f.set_variation_by_name("Medium" if not italic else "Medium Italic")
    except Exception:
        pass
    return f


def headline(img, lines, accent, W, top, color=INK, accent_color=BLUE, size=None):
    """Centred two-line serif headline; the word `accent` is set in italics and colour, with a soft underline swoosh."""
    d = ImageDraw.Draw(img)
    size = size or int(W * 0.088)
    reg, ita = serif(size), serif(size, True)
    y = top
    for line in lines:
        words = line.split(" ")
        parts = [(w + (" " if i < len(words) - 1 else ""), w.strip(".,").lower() == accent.lower()) for i, w in enumerate(words)]
        width = sum(d.textlength(t, font=ita if a else reg) for t, a in parts)
        x = (W - width) / 2
        for t, a in parts:
            f = ita if a else reg
            d.text((x, y), t, font=f, fill=accent_color if a else color)
            if a:
                tw = d.textlength(t.strip(), font=f)
                d.arc((x + tw * 0.04, y + size * 1.12, x + tw * 0.96, y + size * 1.34), 200, 340, fill=accent_color, width=max(3, size // 26))
            x += d.textlength(t, font=f)
        y += int(size * 1.18)
    return y


def clean(kind, raw, out, l1, l2, accent):
    W, H = SIZES[kind]
    bg = gradient(W, H, [(0, (246, 249, 255)), (0.6, (236, 243, 253)), (1, (252, 244, 232))]).convert("RGBA")
    # one soft blue glow behind the device
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((W * 0.1, H * 0.38, W * 0.9, H * 0.95), fill=(120, 170, 255, 70))
    bg = Image.alpha_composite(bg, glow.filter(ImageFilter.GaussianBlur(W * 0.12)))
    y = headline(bg, [l1, l2], accent, W, int(H * 0.06), size=int(W * (0.088 if kind == "iphone" else 0.066)))
    shot = airplane_mode(Image.open(raw), kind)
    dev = device(shot, kind, int(W * (0.74 if kind == "iphone" else 0.76)))
    x, top = (W - dev.width) // 2, y + int(H * 0.04)
    sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    a = dev.getchannel("A").point(lambda v: 90 if v else 0)
    tint = Image.new("RGBA", dev.size, (30, 60, 120, 255)); tint.putalpha(a)
    sh.paste(tint, (x, top + int(W * 0.03)), tint)
    bg = Image.alpha_composite(bg, sh.filter(ImageFilter.GaussianBlur(W * 0.035)))
    bg.alpha_composite(dev, (x, top))                      # the device runs off the bottom edge, like Wispr's
    bg.convert("RGB").save(out, "PNG"); print("wrote", out)


def green_quad(photo):
    """Corners of the green screen (tl, tr, br, bl): straight lines fitted to its four edges, then intersected, so the
    rounded corners do not pull the corners inwards."""
    im = photo.convert("RGB"); w, h = im.size
    s = 2; small = im.resize((w // s, h // s)); px = small.load(); green = set()
    for yy in range(small.height):
        for xx in range(small.width):
            r, g, b = px[xx, yy]
            if g > 150 and g > r * 1.6 and g > b * 1.6:
                green.add((xx, yy))
    if not green:
        raise SystemExit("no green screen found")
    xs = [p[0] for p in green]; ys = [p[1] for p in green]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    rows, cols = {}, {}
    for x, y in green:
        r = rows.setdefault(y, [x, x]); r[0] = min(r[0], x); r[1] = max(r[1], x)
        c = cols.setdefault(x, [y, y]); c[0] = min(c[0], y); c[1] = max(c[1], y)
    mid_r = [y for y in rows if y0 + (y1 - y0) * 0.25 < y < y0 + (y1 - y0) * 0.75]
    mid_c = [x for x in cols if x0 + (x1 - x0) * 0.25 < x < x0 + (x1 - x0) * 0.75]
    def fit(pairs):                     # least squares v = a*u + b
        n = len(pairs); su = sum(u for u, _ in pairs); sv = sum(v for _, v in pairs)
        suu = sum(u * u for u, _ in pairs); suv = sum(u * v for u, v in pairs)
        a = (n * suv - su * sv) / (n * suu - su * su); return a, (sv - a * su) / n
    L = fit([(y, rows[y][0]) for y in mid_r]); R = fit([(y, rows[y][1]) for y in mid_r])   # x = a*y + b
    T = fit([(x, cols[x][0]) for x in mid_c]); B = fit([(x, cols[x][1]) for x in mid_c])   # y = a*x + b
    def cross(vert, horiz):             # x = a1*y + b1, y = a2*x + b2
        a1, b1 = vert; a2, b2 = horiz
        y = (a2 * b1 + b2) / (1 - a2 * a1); x = a1 * y + b1; return (x * s, y * s)
    pts = [(x * s, y * s) for x, y in green]
    return cross(L, T), cross(R, T), cross(R, B), cross(L, B), pts


def find_coeffs(dst, src):
    """Perspective coefficients for PIL (solves the 8x8 system by Gaussian elimination)."""
    A = []
    for (x, y), (X, Y) in zip(dst, src):
        A.append([x, y, 1, 0, 0, 0, -X * x, -X * y, X]); A.append([0, 0, 0, x, y, 1, -Y * x, -Y * y, Y])
    n = 8
    for i in range(n):
        p = max(range(i, n), key=lambda r: abs(A[r][i])); A[i], A[p] = A[p], A[i]
        for r in range(n):
            if r != i:
                f = A[r][i] / A[i][i]
                A[r] = [a - f * b for a, b in zip(A[r], A[i])]
    return [A[i][n] / A[i][i] for i in range(n)]


def hand(photo_path, raw, out, l1, l2, accent, quote=""):
    W, H = SIZES["iphone"]
    photo = Image.open(photo_path).convert("RGB")
    k = max(W / photo.width, H / photo.height)
    photo = photo.resize((int(photo.width * k), int(photo.height * k)), Image.LANCZOS)
    ox, oy = (photo.width - W) // 2, (photo.height - H) // 2
    photo = photo.crop((ox, oy, ox + W, oy + H))
    tl, tr, br, bl, pts = green_quad(photo)
    shot = airplane_mode(Image.open(raw), "iphone").convert("RGBA")
    sw, shh = shot.size
    rm = Image.new("L", shot.size, 0)                      # rounded corners like the phone's screen
    ImageDraw.Draw(rm).rounded_rectangle((0, 0, sw - 1, shh - 1), int(sw * 0.13), fill=255)
    shot.putalpha(rm)
    coeffs = find_coeffs([tl, tr, br, bl], [(0, 0), (sw, 0), (sw, shh), (0, shh)])
    warped = shot.transform((W, H), Image.PERSPECTIVE, coeffs, Image.BICUBIC)
    # mask: the green area, grown a little and softened, so the screen covers every green pixel
    mask = Image.new("L", (W, H), 0); md = ImageDraw.Draw(mask)
    md.polygon([tuple(map(int, tl)), tuple(map(int, tr)), tuple(map(int, br)), tuple(map(int, bl))], fill=255)
    gm = Image.new("L", (W, H), 0); gd = gm.load()
    for (x, y) in pts:
        for dx in range(2):
            for dy in range(2):
                if x + dx < W and y + dy < H: gd[int(x + dx), int(y + dy)] = 255
    from PIL import ImageChops
    mask = ImageChops.lighter(mask, gm).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(1.2))
    base = photo.convert("RGBA")
    base.paste(warped, (0, 0), ImageChops.multiply(mask, warped.getchannel("A")))
    # remove green spill on the edges: desaturate leftover green pixels
    px = base.load()
    for y in range(max(0, int(min(p[1] for p in pts)) - 12), min(H, int(max(p[1] for p in pts)) + 12)):
        for x in range(max(0, int(min(p[0] for p in pts)) - 12), min(W, int(max(p[0] for p in pts)) + 12)):
            r, g, b, a = px[x, y]
            if g > r + 30 and g > b + 30:
                m = (r + b) // 2; px[x, y] = (r, min(g, m + 10), b, a)
    # darken the top for the headline
    shade = gradient(1, H, [(0, (0, 0, 0)), (0.35, (0, 0, 0)), (0.55, (0, 0, 0)), (1, (0, 0, 0))]).convert("L")
    top = Image.new("RGBA", (W, H), (8, 16, 36, 0))
    alpha = Image.linear_gradient("L").resize((W, H)).point(lambda v: int(max(0, 170 - v * 0.95)))
    top.putalpha(alpha)
    base = Image.alpha_composite(base, top)
    d = ImageDraw.Draw(base)
    f = ImageFont.truetype(SF, int(W * 0.04))
    d.text((int(W * 0.07), int(H * 0.045)), "Nearsend Chat", font=f, fill=(255, 255, 255, 235))
    yq = headline(base, [l1, l2], accent, W, int(H * 0.085), color=(255, 255, 255), accent_color=(255, 214, 120), size=int(W * 0.092))
    if quote:                                              # under the headline, never over the phone
        fq = ImageFont.truetype(SF, int(W * 0.036))
        d.text(((W - d.textlength(quote, font=fq)) / 2, yq + int(H * 0.012)), quote, font=fq, fill=(255, 255, 255, 235))
    base.convert("RGB").save(out, "PNG"); print("wrote", out)


if __name__ == "__main__":
    if sys.argv[1] == "clean":
        clean(*sys.argv[2:8])
    else:
        hand(*sys.argv[2:9])
