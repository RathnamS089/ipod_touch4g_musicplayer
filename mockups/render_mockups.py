#!/usr/bin/env python3
"""Render mockups of the Music app's UI at the iPod touch 4G's native resolution.

Portrait screens are 640x960, landscape Cover Flow is 960x640 (2x Retina). Layout numbers are the same
points the Objective-C code uses (PLTheme, PLCells, PLNowPlayingViewController, PLEQViewController,
PLCoverFlowView), doubled. The Cover Flow screen projects each cover with the same pose and perspective
math as PLCoverFlowView.m. These are drawings, not device screenshots. Album art is generated.

Usage: python3 -I render_mockups.py OUTDIR
"""
import math
import random
import sys
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 2          # Retina scale
SS = 4         # supersampling for anti-aliased shapes
FONT_DIR = "/usr/share/fonts/opentype/inter"

def font(weight, size):
    name = {"regular": "Inter-Regular.otf", "medium": "Inter-Medium.otf", "bold": "Inter-Bold.otf",
            "semibold": "Inter-SemiBold.otf"}[weight]
    return ImageFont.truetype(os.path.join(FONT_DIR, name), int(round(size * S)))

ACCENT = (255, 69, 84)
TEXT = (15, 15, 15)
SECOND = (128, 128, 128)
TERTIARY = (163, 163, 163)
HAIR = (219, 219, 219)
FILL = (242, 242, 242)
WHITE = (255, 255, 255)

def P(v):
    return int(round(v * S))

def rgba(c, a=1.0):
    return (c[0], c[1], c[2], int(round(255 * a)))

# ---------------------------------------------------------------- shapes

def aa_layer(w, h, fn):
    """Draw with fn(draw, k) at SS x, return an RGBA image w x h px. k = px per point * SS."""
    big = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    fn(ImageDraw.Draw(big), S * SS)
    return big.resize((w, h), Image.LANCZOS)

def paste(base, layer, x, y):
    base.alpha_composite(layer, (int(round(x)), int(round(y))))

def rounded(base, x, y, w, h, r, color):
    lay = aa_layer(P(w), P(h), lambda d, k: d.rounded_rectangle([0, 0, w * k - 1, h * k - 1], radius=r * k, fill=color))
    paste(base, lay, P(x), P(y))

def circle(base, cx, cy, r, color):
    lay = aa_layer(P(2 * r) + 2, P(2 * r) + 2, lambda d, k: d.ellipse([k / S, k / S, k / S + 2 * r * k, k / S + 2 * r * k], fill=color))
    paste(base, lay, P(cx - r) - 1, P(cy - r) - 1)

def hline(base, x, y, w, color=HAIR):
    d = ImageDraw.Draw(base)
    d.line([(P(x), P(y)), (P(x + w) - 1, P(y))], fill=color, width=1)

def text_w(s, f):
    return f.getlength(s)

def ellipsize(s, f, maxw):
    if text_w(s, f) <= maxw:
        return s
    while s and text_w(s + "…", f) > maxw:
        s = s[:-1]
    return s.rstrip() + "…"

def text(base, s, x, y, h, f, color, align="left", w=None):
    """Draw s vertically centred in the box (x, y, w, h) in points, like a UILabel."""
    d = ImageDraw.Draw(base)
    if w is not None:
        s = ellipsize(s, f, P(w))
    asc, desc = f.getmetrics()
    tw = text_w(s, f)
    px = P(x)
    if align == "center":
        px = P(x) + (P(w) - tw) / 2
    elif align == "right":
        px = P(x) + P(w) - tw
    # Centre the cap-height/x-height band, the way UIKit lays out a single line.
    py = P(y) + (P(h) - (asc + desc)) / 2
    d.text((px, py), s, font=f, fill=color)
    return tw / S

# ---------------------------------------------------------------- icons (same geometry as PLTheme.m)

def cubic(p0, p1, p2, p3, n=24):
    pts = []
    for i in range(n + 1):
        t = i / n
        a = (1 - t) ** 3; b = 3 * (1 - t) ** 2 * t; c = 3 * (1 - t) * t * t; e = t ** 3
        pts.append((a * p0[0] + b * p1[0] + c * p2[0] + e * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + e * p3[1]))
    return pts

def icon(name, size, color):
    def fn(d, k):
        s = size * k
        lw = max(1.5, size * 0.075) * k
        def tri(x, y, w, h, rnd):
            i = rnd / 2
            pts = [(x + i, y + i), (x + w - i, y + h / 2), (x + i, y + h - i)]
            d.polygon(pts, fill=color)
            d.line(pts + [pts[0]], fill=color, width=int(rnd), joint="curve")
            for p in pts:
                d.ellipse([p[0] - rnd / 2, p[1] - rnd / 2, p[0] + rnd / 2, p[1] + rnd / 2], fill=color)
        def arrow(tip, ang, ln):
            for a in (ang + math.pi * 0.78, ang - math.pi * 0.78):
                d.line([tip, (tip[0] + math.cos(a) * ln, tip[1] + math.sin(a) * ln)], fill=color, width=int(lw))
                cap(tip[0] + math.cos(a) * ln, tip[1] + math.sin(a) * ln)
            cap(*tip)
        def cap(x, y, w=None):
            w = w or lw
            d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=color)
        def poly(pts, w=None):
            w = w or lw
            d.line(pts, fill=color, width=int(w), joint="curve")
            cap(*pts[0], w); cap(*pts[-1], w)
        if name == "play":
            tri(s * 0.24, s * 0.16, s * 0.62, s * 0.68, s * 0.08)
        elif name == "pause":
            w, h, y = s * 0.2, s * 0.64, s * 0.18
            d.rounded_rectangle([s * 0.24, y, s * 0.24 + w, y + h], radius=w * 0.25, fill=color)
            d.rounded_rectangle([s * 0.56, y, s * 0.56 + w, y + h], radius=w * 0.25, fill=color)
        elif name in ("next", "prev"):
            if name == "next":
                tri(s * 0.08, s * 0.24, s * 0.44, s * 0.52, s * 0.06)
                tri(s * 0.48, s * 0.24, s * 0.44, s * 0.52, s * 0.06)
            else:
                for x0 in (0.08, 0.48):
                    x = s - (s * x0) - s * 0.44
                    i = s * 0.03
                    pts = [(x + s * 0.44 - i, s * 0.24 + i), (x + i, s * 0.5), (x + s * 0.44 - i, s * 0.76 - i)]
                    d.polygon(pts, fill=color)
                    d.line(pts + [pts[0]], fill=color, width=int(s * 0.06), joint="curve")
        elif name == "shuffle":
            x0, x1, top, bot = s * 0.1, s * 0.84, s * 0.3, s * 0.7
            poly(cubic((x0, top), (s * 0.42, top), (s * 0.5, bot), (x1, bot)))
            poly(cubic((x0, bot), (s * 0.42, bot), (s * 0.5, top), (x1, top)))
            arrow((x1 + lw * 0.3, top), 0, s * 0.14)
            arrow((x1 + lw * 0.3, bot), 0, s * 0.14)
        elif name in ("repeat", "repeat1"):
            x0, x1, y0, y1, r = s * 0.14, s * 0.86, s * 0.28, s * 0.72, s * 0.14
            arc1 = [(x0 + r - r * math.cos(a), y0 + r - r * math.sin(a)) for a in [i * math.pi / 2 / 12 for i in range(13)]]
            poly([(x0, y1 - r)] + arc1 + [(x1 - s * 0.04, y0)])
            arrow((x1 - s * 0.02, y0), 0, s * 0.13)
            arc2 = [(x1 - r + r * math.cos(a), y1 - r + r * math.sin(a)) for a in [i * math.pi / 2 / 12 for i in range(13)]]
            poly([(x1, y0 + r)] + arc2 + [(x0 + s * 0.04, y1)])
            arrow((x0 + s * 0.02, y1), math.pi, s * 0.13)
            if name == "repeat1":
                f = ImageFont.truetype(os.path.join(FONT_DIR, "Inter-Bold.otf"), int(s * 0.3))
                d.text((s / 2, s / 2), "1", font=f, fill=color, anchor="mm")
        elif name == "chev_left":
            poly([(s * 0.62, s * 0.16), (s * 0.3, s * 0.5), (s * 0.62, s * 0.84)], s * 0.12)
        elif name == "chev_right":
            poly([(s * 0.38, s * 0.2), (s * 0.66, s * 0.5), (s * 0.38, s * 0.8)], s * 0.1)
        elif name == "chev_down":
            poly([(s * 0.18, s * 0.38), (s * 0.5, s * 0.6), (s * 0.82, s * 0.38)], s * 0.1)
        elif name in ("spk_lo", "spk_hi"):
            d.polygon([(s * 0.1, s * 0.38), (s * 0.26, s * 0.38), (s * 0.46, s * 0.2), (s * 0.46, s * 0.8),
                       (s * 0.26, s * 0.62), (s * 0.1, s * 0.62)], fill=color)
            for rr in ([0.16, 0.32] if name == "spk_hi" else [0.16]):
                d.arc([s * (0.5 - rr), s * (0.5 - rr), s * (0.5 + rr), s * (0.5 + rr)], -45, 45, fill=color, width=int(s * 0.07))
    return aa_layer(P(size), P(size), fn)

def put_icon(base, name, size, color, cx, cy):
    lay = icon(name, size, color)
    paste(base, lay, P(cx) - lay.width / 2, P(cy) - lay.height / 2)

# ---------------------------------------------------------------- generated album art

ALBUMS = [
    ("Night Drive", "The Lanterns", "Synthwave", "2019"),
    ("Paper Moons", "Juniper Fields", "Folk", "2021"),
    ("Salt & Static", "Harbor Lights", "Indie Rock", "2018"),
    ("Low Tide", "Mira Sol", "Dream Pop", "2022"),
    ("Glass Houses", "The Northern Wires", "Alternative", "2017"),
    ("Ember", "Kaito Ren", "Electronic", "2020"),
    ("Field Recordings", "Ana Okoro", "Ambient", "2016"),
    ("Blue Hour", "The Lanterns", "Synthwave", "2023"),
    ("Static Bloom", "Vera Lux", "Pop", "2021"),
    ("Northbound", "Harbor Lights", "Indie Rock", "2015"),
    ("Monsoon Letters", "Ira Menon", "Jazz", "2020"),
]

def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

def vgrad(w, h, top, bottom):
    im = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(im)
    for y in range(h):
        d.line([(0, y), (w, y)], fill=lerp(top, bottom, y / max(1, h - 1)))
    return im

def cover_art(i, n=600):
    rnd = random.Random(i * 7919)
    title, artist = ALBUMS[i][0], ALBUMS[i][1]
    if i == 0:      # Night Drive: sunset over a road
        im = vgrad(n, n, (22, 18, 58), (210, 60, 120))
        d = ImageDraw.Draw(im)
        sun = Image.new("L", (n, n), 0)
        ImageDraw.Draw(sun).ellipse([n * 0.26, n * 0.16, n * 0.74, n * 0.64], fill=255)
        stripes = Image.new("L", (n, n), 255)
        sd = ImageDraw.Draw(stripes)
        for k in range(7):
            y = n * 0.44 + k * k * 2.2 + k * 8
            sd.rectangle([0, y, n, y + 3 + k * 1.4], fill=0)
        sun = Image.composite(sun, Image.new("L", (n, n), 0), stripes)
        im.paste(vgrad(n, n, (255, 214, 102), (255, 84, 120)), (0, 0), sun)
        d.polygon([(0, n), (n, n), (n, n * 0.64), (0, n * 0.64)], fill=(14, 10, 34))
        for k in range(14):
            t = k / 13
            y = n * 0.64 + (n * 0.36) * t ** 1.8
            d.line([(0, y), (n, y)], fill=(236, 72, 153), width=2)
        for k in range(-8, 9):
            d.line([(n / 2 + k * 18, n * 0.64), (n / 2 + k * 140, n)], fill=(236, 72, 153), width=2)
        f = ImageFont.truetype(os.path.join(FONT_DIR, "Inter-Bold.otf"), int(n * 0.07))
        d.text((n * 0.06, n * 0.05), "NIGHT DRIVE", font=f, fill=(255, 236, 250))
    elif i == 1:    # Paper Moons
        im = Image.new("RGB", (n, n), (240, 232, 214))
        d = ImageDraw.Draw(im, "RGBA")
        for k, c in enumerate([(214, 160, 120, 170), (150, 170, 160, 170), (230, 200, 150, 170), (190, 130, 110, 150)]):
            r = n * (0.18 + 0.04 * k)
            cx, cy = n * (0.3 + 0.14 * k), n * (0.42 + 0.08 * math.sin(k * 1.7))
            d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=c)
        f = ImageFont.truetype(os.path.join(FONT_DIR, "Inter-Medium.otf"), int(n * 0.055))
        d.text((n * 0.07, n * 0.86), "Juniper Fields — Paper Moons", font=f, fill=(90, 70, 55))
    elif i == 2:    # Salt & Static
        im = vgrad(n, n, (12, 70, 90), (20, 140, 150))
        d = ImageDraw.Draw(im, "RGBA")
        for y in range(0, n, 6):
            a = rnd.randint(10, 70)
            d.rectangle([0, y, n, y + 2], fill=(255, 255, 255, a))
        d.rectangle([n * 0.1, n * 0.62, n * 0.9, n * 0.7], fill=(255, 255, 255, 220))
        f = ImageFont.truetype(os.path.join(FONT_DIR, "Inter-Bold.otf"), int(n * 0.06))
        d.text((n * 0.12, n * 0.625), "SALT & STATIC", font=f, fill=(12, 70, 90))
    elif i == 3:    # Low Tide
        im = vgrad(n, n, (250, 226, 190), (120, 190, 210))
        d = ImageDraw.Draw(im, "RGBA")
        for k in range(10):
            y0 = n * (0.45 + k * 0.055)
            pts = [(x, y0 + math.sin(x / n * 6.28 * 2 + k) * n * 0.012) for x in range(0, n + 1, 6)]
            d.line(pts, fill=(255, 255, 255, 150), width=3)
        d.ellipse([n * 0.62, n * 0.12, n * 0.82, n * 0.32], fill=(255, 246, 230, 230))
    elif i == 4:    # Glass Houses
        im = Image.new("RGB", (n, n), (16, 54, 44))
        d = ImageDraw.Draw(im, "RGBA")
        for r in range(5):
            for c in range(5):
                a = rnd.randint(30, 120)
                x, y = n * 0.1 + c * n * 0.165, n * 0.1 + r * n * 0.165
                d.rectangle([x, y, x + n * 0.14, y + n * 0.14], fill=(170, 230, 200, a))
        f = ImageFont.truetype(os.path.join(FONT_DIR, "Inter-Medium.otf"), int(n * 0.05))
        d.text((n * 0.1, n * 0.92), "THE NORTHERN WIRES", font=f, fill=(190, 235, 215))
    elif i == 5:    # Ember
        im = Image.new("RGB", (n, n), (8, 6, 6))
        glow = Image.new("L", (n, n), 0)
        ImageDraw.Draw(glow).ellipse([n * 0.3, n * 0.3, n * 0.7, n * 0.7], fill=255)
        glow = glow.filter(ImageFilter.GaussianBlur(n * 0.12))
        im.paste((255, 120, 30), (0, 0), glow)
        d = ImageDraw.Draw(im)
        d.ellipse([n * 0.44, n * 0.44, n * 0.56, n * 0.56], fill=(255, 220, 150))
        f = ImageFont.truetype(os.path.join(FONT_DIR, "Inter-Light.otf"), int(n * 0.08))
        d.text((n / 2, n * 0.86), "e m b e r", font=f, fill=(255, 200, 150), anchor="mm")
    elif i == 6:    # Field Recordings
        im = Image.new("RGB", (n, n), (98, 108, 70))
        d = ImageDraw.Draw(im, "RGBA")
        for k in range(26):
            x = rnd.uniform(0.05, 0.95) * n
            h = rnd.uniform(0.25, 0.7) * n
            pts = cubic((x, n), (x + rnd.uniform(-40, 40), n - h * 0.4), (x + rnd.uniform(-60, 60), n - h * 0.8), (x + rnd.uniform(-80, 80), n - h))
            d.line(pts, fill=(230, 225, 190, 140), width=2)
            ex, ey = pts[-1]
            d.ellipse([ex - 5, ey - 5, ex + 5, ey + 5], fill=(240, 220, 160, 200))
    elif i == 7:    # Blue Hour
        im = vgrad(n, n, (40, 40, 110), (150, 120, 200))
        d = ImageDraw.Draw(im)
        for k, c in enumerate([(70, 60, 130), (50, 44, 100), (30, 28, 70)]):
            base_y = n * (0.6 + 0.12 * k)
            pts = [(x, base_y - math.sin(x / n * 3.1 + k * 1.3) * n * 0.08) for x in range(0, n + 1, 8)]
            d.polygon(pts + [(n, n), (0, n)], fill=c)
        d.ellipse([n * 0.68, n * 0.2, n * 0.76, n * 0.28], fill=(250, 240, 255))
    elif i == 8:    # Static Bloom
        im = Image.new("RGB", (n, n), (252, 210, 60))
        d = ImageDraw.Draw(im, "RGBA")
        for k in range(8):
            a = k * math.pi / 4
            cx, cy = n / 2 + math.cos(a) * n * 0.16, n / 2 + math.sin(a) * n * 0.16
            d.ellipse([cx - n * 0.14, cy - n * 0.14, cx + n * 0.14, cy + n * 0.14], fill=(230, 40, 130, 150))
        d.ellipse([n * 0.42, n * 0.42, n * 0.58, n * 0.58], fill=(255, 245, 220))
    elif i == 9:    # Northbound
        im = Image.new("RGB", (n, n), (244, 244, 240))
        d = ImageDraw.Draw(im)
        for k in range(-10, 20):
            x = k * n * 0.09
            d.polygon([(x, n), (x + n * 0.03, n), (x + n * 0.53, 0), (x + n * 0.5, 0)], fill=(25, 25, 25))
        d.rectangle([n * 0.08, n * 0.08, n * 0.62, n * 0.2], fill=(244, 244, 240))
        f = ImageFont.truetype(os.path.join(FONT_DIR, "Inter-Bold.otf"), int(n * 0.07))
        d.text((n * 0.1, n * 0.095), "NORTHBOUND", font=f, fill=(25, 25, 25))
    else:           # Monsoon Letters
        im = vgrad(n, n, (60, 80, 90), (30, 40, 50))
        d = ImageDraw.Draw(im, "RGBA")
        for k in range(160):
            x, y = rnd.uniform(0, n), rnd.uniform(0, n)
            d.line([(x, y), (x - 6, y + 26)], fill=(200, 220, 235, 90), width=2)
        f = ImageFont.truetype(os.path.join(FONT_DIR, "Inter-Medium.otf"), int(n * 0.065))
        d.text((n * 0.08, n * 0.82), "Monsoon Letters", font=f, fill=(235, 225, 200))
    return im.convert("RGBA")

ART = {}
def art(i):
    if i not in ART:
        ART[i] = cover_art(i)
    return ART[i]

def corner_radius(side):
    return min(8, max(3, round(side * 0.03)))

def rounded_art(i, side):
    """PLArtRounded: aspect-fill, rounded corners, faint inner keyline."""
    px = P(side)
    big = art(i).resize((px * SS, px * SS), Image.LANCZOS)
    mask = Image.new("L", big.size, 0)
    r = corner_radius(side) * S * SS
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, big.width - 1, big.height - 1], radius=r, fill=255)
    big.putalpha(mask)
    ImageDraw.Draw(big).rounded_rectangle([SS / 2, SS / 2, big.width - 1 - SS / 2, big.height - 1 - SS / 2],
                                          radius=r, outline=(0, 0, 0, 20), width=SS)
    return big.resize((px, px), Image.LANCZOS)

def circle_art(i, side):
    px = P(side)
    big = art(i).resize((px * SS, px * SS), Image.LANCZOS)
    mask = Image.new("L", big.size, 0)
    ImageDraw.Draw(mask).ellipse([0, 0, big.width - 1, big.height - 1], fill=255)
    big.putalpha(mask)
    return big.resize((px, px), Image.LANCZOS)

def shadow(base, x, y, w, h, r, radius, opacity, dy):
    """A soft drop shadow like layer.shadowPath + shadowRadius."""
    pad = int(radius * S * 3)
    lay = Image.new("RGBA", (P(w) + 2 * pad, P(h) + 2 * pad), (0, 0, 0, 0))
    ImageDraw.Draw(lay).rounded_rectangle([pad, pad, pad + P(w), pad + P(h)], radius=P(r), fill=(0, 0, 0, int(255 * opacity)))
    lay = lay.filter(ImageFilter.GaussianBlur(radius * S / 2))
    paste(base, lay, P(x) - pad, P(y + dy) - pad)

# ---------------------------------------------------------------- chrome

def status_bar(base, dark=False):
    bg = (0, 0, 0) if dark else (247, 247, 247)
    fg = WHITE if dark else (30, 30, 30)
    d = ImageDraw.Draw(base)
    d.rectangle([0, 0, base.width, P(20)], fill=bg)
    text(base, "iPod", 6, 0, 20, font("semibold", 12), fg)
    # wifi
    lay = aa_layer(P(16), P(12), lambda dd, k: [dd.arc([8 * k - r * k, 11 * k - r * k, 8 * k + r * k, 11 * k + r * k], 225, 315, fill=fg, width=int(1.6 * k)) for r in (3, 6.5, 10)])
    paste(base, lay, P(37), P(4))
    text(base, "9:41 AM", 0, 0, 20, font("semibold", 12), fg, "center", 320 if base.width == 640 else 480)
    bx = base.width / S - 30
    rounded(base, bx, 6, 22, 9.5, 2.5, fg)
    rounded(base, bx + 1.2, 7.2, 19.6, 7.1, 1.6, bg)
    rounded(base, bx + 2.2, 8.2, 13.5, 5.1, 1, fg)
    rounded(base, bx + 22.5, 9, 1.8, 3.5, 0.8, fg)

def nav_bar(base, title=None, back=None, title_alpha=1.0):
    d = ImageDraw.Draw(base)
    d.rectangle([0, P(20), P(320), P(64)], fill=WHITE)
    hline(base, 0, 64, 320, (210, 210, 210))
    if back:
        put_icon(base, "chev_left", 22, ACCENT, 8 + 11 - 2, 42)
        text(base, back, 26, 20, 44, font("regular", 17), ACCENT)
    if title and title_alpha > 0:
        text(base, title, 60, 20, 44, font("medium", 17), rgba(TEXT, title_alpha), "center", 200)

def mini_player(base, i, title, artist, playing=True, frac=0.38):
    y = 422
    d = ImageDraw.Draw(base)
    d.rectangle([0, P(y), P(320), P(480)], fill=(249, 249, 249))
    hline(base, 0, y, 320, HAIR)
    d.rectangle([0, P(y), P(320 * frac), P(y + 2) - 1], fill=ACCENT)
    shadow(base, 12, y + 8, 42, 42, corner_radius(42), 3, 0.15, 1)
    paste(base, rounded_art(i, 42), P(12), P(y + 8))
    text(base, title, 66, y + 11, 19, font("regular", 15), TEXT, w=320 - 66 - 100)
    text(base, artist, 66, y + 30, 17, font("regular", 13), SECOND, w=320 - 66 - 100)
    put_icon(base, "pause" if playing else "play", 24, TEXT, 320 - 96 + 22, y + 7 + 22)
    put_icon(base, "next", 24, TEXT, 320 - 52 + 22, y + 7 + 22)

def bars(base, x, y, w, h, color, heights=(0.55, 0.95, 0.4, 0.75)):
    bw, gap = 3, 2
    total = 4 * bw + 3 * gap
    x0 = x + (w - total) / 2
    for i, hh in enumerate(heights):
        bh = h * 0.8 * hh
        rounded(base, x0 + i * (bw + gap), y + h * 0.9 - bh, bw, bh, 0.75, color)

def large_title(base, s, y):
    text(base, s, 16, y + 6, 40, font("bold", 33), TEXT)

def chevron_right(base, cx, cy):
    put_icon(base, "chev_right", 14, TERTIARY, cx, cy)

# ---------------------------------------------------------------- screens

def screen_library(out):
    im = Image.new("RGBA", (640, 960), WHITE + (255,))
    status_bar(im)
    nav_bar(im, "Library", title_alpha=0)
    large_title(im, "Library", 64)
    y = 118
    for k, name in enumerate(["Playlists", "Artists", "Albums", "Songs", "Music Videos"]):
        text(im, name, 16, y, 48, font("regular", 20), ACCENT)
        chevron_right(im, 320 - 16 - 7, y + 24)
        hline(im, 16, y + 48 - 0.5, 304)
        y += 48
    text(im, "Recently Played", 16, y + 24, 26, font("bold", 22), TEXT)
    y += 58
    side = (320 - 32 - 12) // 2
    for row, pair in enumerate([(0, 3), (5, 1)]):
        for col, a in enumerate(pair):
            x = 16 + col * (side + 12)
            paste(im, rounded_art(a, side), P(x), P(y))
            text(im, ALBUMS[a][0], x, y + side + 7, 17, font("medium", 13), TEXT, w=side)
            text(im, ALBUMS[a][1], x, y + side + 24, 17, font("regular", 13), SECOND, w=side)
        y += side + 46 + 14
    mini_player(im, 0, "Headlights", "The Lanterns")
    im.convert("RGB").save(os.path.join(out, "1-library.png"))

TRACKS = [("Neon Overpass", "4:12"), ("Glovebox", "3:38"), ("Headlights", "4:47"), ("Exit 23", "3:05"),
          ("Static on the Radio", "5:21"), ("Rearview", "3:54"), ("Motel Pool", "4:30"), ("Last Toll Booth", "6:02")]

def screen_album(out):
    im = Image.new("RGBA", (640, 960), WHITE + (255,))
    status_bar(im)
    title, artist, genre, year = ALBUMS[0]
    y0 = 64
    a = 136
    shadow(im, 16, y0 + 10, a, a, corner_radius(a), 8, 0.18, 4)
    paste(im, rounded_art(0, a), P(16), P(y0 + 10))
    x = 16 + a + 14
    text(im, title, x, y0 + 12, 23, font("medium", 19), TEXT, w=320 - x - 16)
    text(im, artist, x, y0 + 12 + 23 + 2, 21, font("regular", 17), ACCENT, w=320 - x - 16)
    text(im, f"{genre} · {year}", x, y0 + 12 + 23 + 2 + 21 + 3, 17, font("regular", 13), SECOND)
    by = y0 + 10 + a + 16
    bw = (320 - 32 - 12) / 2
    for k, (label, ic) in enumerate([("Play", "play"), ("Shuffle", "shuffle")]):
        bx = 16 + k * (bw + 12)
        rounded(im, bx, by, bw, 42, 8, FILL)
        f = font("medium", 16)
        tw = text_w(label, f) / S
        total = 16 + 6 + tw
        ix = bx + (bw - total) / 2
        put_icon(im, ic, 16, ACCENT, ix + 8, by + 21)
        text(im, label, ix + 22, by, 42, f, ACCENT)
    y = by + 42 + 14
    hline(im, 16, y - 1, 304)
    for n, (t, dur) in enumerate(TRACKS):
        if y > 422:
            break
        current = n == 2
        if current:
            bars(im, 16 + 2, y + 16, 18, 14, ACCENT)
        else:
            text(im, str(n + 1), 12, y, 46, font("regular", 15), TERTIARY, "center", 30)
        text(im, t, 52, y, 46, font("regular", 17), ACCENT if current else TEXT, w=320 - 16 - 60 - 52)
        text(im, dur, 320 - 16 - 52, y, 46, font("regular", 15), TERTIARY, "right", 52)
        hline(im, 52, y + 46 - 0.5, 268)
        y += 46
    nav_bar(im, title, back="Library", title_alpha=0)
    mini_player(im, 0, "Headlights", "The Lanterns")
    im.convert("RGB").save(os.path.join(out, "2-album.png"))

def blurred_backdrop(i, w, h):
    # PLArtBlur: 64px, three box passes, darkened; then scaled to fill.
    small = art(i).convert("RGB").resize((64, 64), Image.LANCZOS)
    for _ in range(3):
        small = small.filter(ImageFilter.BoxBlur(5))
    dark = Image.new("RGB", small.size, (0, 0, 0))
    small = Image.blend(small, dark, 0.32)
    side = max(w, h)
    big = small.resize((side, side), Image.BILINEAR)
    return big.crop(((side - w) // 2, (side - h) // 2, (side - w) // 2 + w, (side - h) // 2 + h)).convert("RGBA")

def screen_now_playing(out):
    im = Image.new("RGBA", (640, 960), (0, 0, 0, 255))
    W, H, top = 320, 460, 20
    im.alpha_composite(blurred_backdrop(0, 640, P(H)), (0, P(top)))
    status_bar(im, dark=True)
    cx = W / 2
    rounded(im, cx - 18, top + 7, 36, 5, 2.5, rgba(WHITE, 0.35))
    put_icon(im, "chev_down", 26, rgba(WHITE, 0.8), 4 + 22, top + 20)
    ex, ey = W - 16 - 36, top + 10
    lay = aa_layer(P(36), P(22), lambda d, k: d.rounded_rectangle([k * 0.5, k * 0.5, 36 * k - k * 0.5, 22 * k - k * 0.5], radius=6 * k, outline=rgba(WHITE, 0.45), width=int(k)))
    paste(im, lay, P(ex), P(ey))
    text(im, "EQ", ex, ey, 22, font("bold", 12), rgba(WHITE, 0.85), "center", 36)

    side = min(W - 64, (H - 200) - 38)
    ax, ay = cx - side / 2, top + 38 + ((H - 200 - 38) - side) / 2
    shadow(im, ax, ay, side, side, corner_radius(side), 18, 0.45, 12)
    paste(im, rounded_art(0, side), P(ax), P(ay))

    sx, sy, sw = 24, top + H - 192, W - 48
    frac, dur = 0.38, 4 * 60 + 47
    rounded(im, sx, sy + 10, sw, 3, 1.5, rgba(WHITE, 0.22))
    rounded(im, sx, sy + 10, sw * frac, 3, 1.5, rgba(WHITE, 0.85))
    circle(im, sx + sw * frac, sy + 11.5, 4, WHITE)
    el = int(dur * frac)
    text(im, f"{el // 60}:{el % 60:02d}", sx, sy + 19, 15, font("medium", 12), rgba(WHITE, 0.6))
    rem = dur - el
    text(im, f"-{rem // 60}:{rem % 60:02d}", sx, sy + 19, 15, font("medium", 12), rgba(WHITE, 0.6), "right", sw)

    text(im, "Headlights", 16, top + H - 150, 25, font("medium", 20), WHITE, "center", W - 32)
    text(im, "The Lanterns — Night Drive", 16, top + H - 124, 20, font("regular", 16), rgba(WHITE, 0.62), "center", W - 32)

    ty = top + H - 74
    put_icon(im, "prev", 32, WHITE, cx - 80, ty)
    put_icon(im, "pause", 44, WHITE, cx, ty)
    put_icon(im, "next", 32, WHITE, cx + 80, ty)
    put_icon(im, "shuffle", 20, rgba(WHITE, 0.75), 14 + 17, ty)
    rounded(im, W - 14 - 34, ty - 16, 34, 32, 6, rgba(WHITE, 0.92))
    put_icon(im, "repeat", 20, ACCENT, W - 14 - 17, ty)

    vy = top + H - 32 + 11.5
    vx, vw, vol = 48 + 7, W - 96 - 14, 0.62
    rounded(im, vx, vy - 1.5, vw, 3, 1.5, rgba(WHITE, 0.22))
    rounded(im, vx, vy - 1.5, vw * vol, 3, 1.5, rgba(WHITE, 0.85))
    shadow(im, vx + vw * vol - 7, vy - 7, 14, 14, 7, 3, 0.35, 1)
    circle(im, vx + vw * vol, vy, 7, WHITE)
    put_icon(im, "spk_lo", 16, rgba(WHITE, 0.6), 30, vy)
    put_icon(im, "spk_hi", 16, rgba(WHITE, 0.6), W - 30, vy)
    im.convert("RGB").save(os.path.join(out, "3-now-playing.png"))

def catmull(points):
    out = []
    n = len(points)
    for i in range(n - 1):
        p0 = points[max(0, i - 1)]; p1 = points[i]; p2 = points[i + 1]; p3 = points[min(n - 1, i + 2)]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        out += cubic(p1, c1, c2, p2, 16)[:-1]
    out.append(points[-1])
    return out

def screen_eq(out):
    bg = (23, 23, 23)
    im = Image.new("RGBA", (640, 960), bg + (255,))
    status_bar(im, dark=True)
    t = 20
    W = 320
    text(im, "Equalizer", 80, t + 10, 24, font("medium", 17), WHITE, "center", W - 160)
    text(im, "Done", W - 76, t + 4, 36, font("medium", 17), ACCENT, "center", 70)
    text(im, "Equalizer On", 16, t + 54, 24, font("regular", 17), WHITE)
    # iOS 6 UISwitch, on, with the accent onTint
    sx, sy = W - 16 - 79, t + 66 - 13.5
    rounded(im, sx, sy, 79, 27, 13.5, ACCENT)
    text(im, "ON", sx + 8, sy, 27, font("bold", 14), WHITE, "center", 40)
    shadow(im, sx + 79 - 27, sy, 27, 27, 13.5, 2, 0.35, 1)
    circle(im, sx + 79 - 13.5, sy + 13.5, 13.5, (250, 250, 250))
    # The preset strip scrolls so the selected pill sits inside the margin (scrollRectToVisible).
    names = ["Flat", "Bass", "Treble", "Vocal", "Loudness", "IEM warm"]
    f = font("medium", 14)
    widths = [text_w(nm, f) / S + 28 for nm in names]
    xs = [16 + sum(widths[:k]) + 8 * k for k in range(len(names))]
    si = names.index("Loudness")
    content = xs[-1] + widths[-1] + 16
    shift = max(0, min(content - W, xs[si] + widths[si] + 16 - W))
    for name, x, bw in zip(names, xs, widths):
        x -= shift
        if x + bw < 0 or x > W:
            continue
        sel = name == "Loudness"
        rounded(im, x, t + 94, bw, 30, 15, ACCENT if sel else rgba(WHITE, 0.1))
        text(im, name, x, t + 94, 30, f, WHITE if sel else rgba(WHITE, 0.8), "center", bw)
    gains = [5, 4, 2, 0, -1, -1, 0, 2, 4, 5]
    freqs = ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    cx0, cy0, cw, ch = 16, t + 138, W - 32, 64
    mid = cy0 + ch / 2
    d = ImageDraw.Draw(im, "RGBA")
    for xx in range(0, int(cw), 6):
        d.line([(P(cx0 + xx), P(mid)), (P(cx0 + xx + 3), P(mid))], fill=(255, 255, 255, 31), width=2)
    step = cw / 10
    pts = [(cx0 + step * (i + 0.5), mid - g / 12 * (ch / 2 - 4)) for i, g in enumerate(gains)]
    pts = [(cx0, pts[0][1])] + pts + [(cx0 + cw, pts[-1][1])]
    curve = catmull(pts)
    big = Image.new("RGBA", (640 * 2, 960 * 2), (0, 0, 0, 0))
    bd = ImageDraw.Draw(big)
    poly = [(px * S * 2, py * S * 2) for px, py in curve]
    bd.polygon(poly + [(P(cx0 + cw) * 2, P(mid) * 2), (P(cx0) * 2, P(mid) * 2)], fill=rgba(ACCENT, 0.18))
    bd.line(poly, fill=ACCENT, width=8, joint="curve")
    im.alpha_composite(big.resize((640, 960), Image.LANCZOS))
    colW, top, fh = (W - 16) / 10, t + 216, 150
    for i in range(10):
        cx = 8 + colW * (i + 0.5)
        text(im, f"{gains[i]:+d}" if gains[i] else "+0", cx - colW / 2, top, 14, font("medium", 10), rgba(WHITE, 0.7), "center", colW)
        y0, y1 = top + 20 + 11, top + 20 + fh - 11
        rounded(im, cx - 1.5, y0, 3, y1 - y0, 1.5, rgba(WHITE, 0.16))
        ty = y1 - (gains[i] + 12) / 24 * (y1 - y0)
        rounded(im, cx - 1.5, ty, 3, y1 - ty, 1.5, ACCENT)
        shadow(im, cx - 9, ty - 9, 18, 18, 9, 3, 0.5, 1)
        circle(im, cx, ty, 9, WHITE)
        text(im, freqs[i], cx - colW / 2, top + 24 + fh, 14, font("regular", 10), rgba(WHITE, 0.45), "center", colW)
    py = top + 24 + fh + 30
    text(im, "Preamp", 16, py, 28, font("regular", 15), WHITE)
    px0, pw = 16 + 72 + 11, W - 32 - 72 - 56 - 22
    val = -3
    rounded(im, px0, py + 12.5, pw, 3, 1.5, rgba(WHITE, 0.16))
    kx = px0 + (val + 12) / 12 * pw
    rounded(im, px0, py + 12.5, kx - px0, 3, 1.5, ACCENT)
    shadow(im, kx - 9, py + 5, 18, 18, 9, 3, 0.5, 1)
    circle(im, kx, py + 14, 9, WHITE)
    text(im, "-3.0 dB", W - 16 - 54, py, 28, font("medium", 13), rgba(WHITE, 0.7), "right", 54)
    im.convert("RGB").save(os.path.join(out, "4-equalizer.png"))

# ---------------------------------------------------------------- Cover Flow (same math as PLCoverFlowView.m)

COVER = 160
CENTER_Y = 122
FOCAL = 550.0
SIDE_ANGLE = 72.0
SIDE_OFFSET = 106.0
SIDE_SPACING = 34.0
SIDE_DEPTH = 110.0
REFL = 0.42
BORDER_PX = 1

def pose(dd):
    s = -1 if dd < 0 else 1
    a = abs(dd)
    t = min(1, a)
    x = s * (SIDE_OFFSET * t + max(0, a - 1) * SIDE_SPACING)
    z = -SIDE_DEPTH * t - max(0, a - 1) * 0.5
    ang = -s * SIDE_ANGLE * t * math.pi / 180
    return x, z, ang

def coverflow_bitmap(i):
    """PLArtCoverFlow: cover + mirrored reflection faded from 36% to 0, 1px clear border."""
    p = P(COVER)
    refl = round(p * REFL)
    w, h = p + 2 * BORDER_PX, p + refl + 2 * BORDER_PX
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    c = art(i).resize((p, p), Image.LANCZOS)
    im.paste(c, (BORDER_PX, BORDER_PX))
    flipped = c.transpose(Image.FLIP_TOP_BOTTOM).crop((0, 0, p, refl))
    alpha = Image.new("L", (p, refl))
    ad = ImageDraw.Draw(alpha)
    for y in range(refl):
        ad.line([(0, y), (p, y)], fill=int(255 * 0.36 * (1 - y / refl)))
    fl = flipped.copy()
    fl.putalpha(alpha)
    im.paste(fl, (BORDER_PX, BORDER_PX + p), fl)
    return im

def solve_perspective(src, dst):
    """Coefficients for PIL's PERSPECTIVE transform (maps output dst -> input src)."""
    import numpy as np
    A, b = [], []
    for (x, y), (u, v) in zip(dst, src):
        A.append([x, y, 1, 0, 0, 0, -u * x, -u * y]); b.append(u)
        A.append([0, 0, 0, x, y, 1, -v * x, -v * y]); b.append(v)
    return np.linalg.solve(np.array(A, dtype=float), np.array(b, dtype=float)).tolist()

def project_layer(bmp, x, z, ang, W):
    """Project a layer whose anchor is the cover's centre, as Core Animation would."""
    wpts, hpts = bmp.width / S, bmp.height / S
    border = BORDER_PX / S
    ay = (border + COVER / 2) / hpts
    corners = [(-wpts / 2, -ay * hpts), (wpts / 2, -ay * hpts), (wpts / 2, (1 - ay) * hpts), (-wpts / 2, (1 - ay) * hpts)]
    out = []
    for lx, ly in corners:
        X = x + lx * math.cos(ang)
        Z = z - lx * math.sin(ang)
        k = FOCAL / (FOCAL - Z)
        out.append((P(W / 2 + X * k), P(CENTER_Y + ly * k)))
    src = [(0, 0), (bmp.width, 0), (bmp.width, bmp.height), (0, bmp.height)]
    return out, src

def draw_coverflow(base, offset, W, H, dim=1.0, hide_front=False):
    order = list(range(len(ALBUMS)))
    order.sort(key=lambda i: pose(i - offset)[1])   # back to front, like zPosition
    stage = Image.new("RGBA", base.size, (0, 0, 0, 0))
    for i in order:
        if hide_front and i == round(offset):
            continue
        x, z, ang = pose(i - offset)
        bmp = coverflow_bitmap(i)
        dst, src = project_layer(bmp, x, z, ang, W)
        ss = 2
        coeffs = solve_perspective(src, [(px * ss, py * ss) for px, py in dst])
        warped = bmp.transform((base.width * ss, base.height * ss), Image.PERSPECTIVE, coeffs, Image.BICUBIC)
        stage.alpha_composite(warped.resize(base.size, Image.LANCZOS))
    if dim < 1:
        a = stage.getchannel("A").point(lambda v: int(v * dim))
        stage.putalpha(a)
    base.alpha_composite(stage)

def screen_coverflow(out, flipped=False):
    W, H = 480, 320
    im = Image.new("RGBA", (P(W), P(H)), (0, 0, 0, 255))
    focus = 4
    draw_coverflow(im, focus, W, H, dim=0.35 if flipped else 1.0, hide_front=flipped)
    if not flipped:
        title, artist = ALBUMS[focus][0], ALBUMS[focus][1]
        text(im, title, 40, H - 52, 22, font("medium", 17), WHITE, "center", W - 80)
        text(im, artist, 40, H - 29, 18, font("regular", 14), rgba(WHITE, 0.6), "center", W - 80)
        im.convert("RGB").save(os.path.join(out, "5-cover-flow.png"))
        return
    fs = 236
    fx, fy = round(W / 2 - fs / 2), round(CENTER_Y - fs / 2 + 6)
    d = ImageDraw.Draw(im)
    d.rectangle([P(fx), P(fy), P(fx + fs) - 1, P(fy + fs) - 1], fill=(28, 28, 28))
    text(im, ALBUMS[focus][0], fx + 12, fy + 6, 17, font("medium", 13), WHITE, w=fs - 24)
    text(im, ALBUMS[focus][1], fx + 12, fy + 23, 15, font("regular", 11), rgba(WHITE, 0.55), w=fs - 24)
    hline(im, fx, fy + 44, fs, (60, 60, 60))
    tracks = [("Greenhouse", "3:41"), ("Paper Walls", "4:05"), ("Pressure Drop", "3:22"), ("Thin Ice", "4:48"),
              ("Window Seat", "3:09"), ("Glass Houses", "5:14"), ("Fault Lines", "3:57")]
    list_im = Image.new("RGBA", im.size, (0, 0, 0, 0))
    full = im
    im = list_im
    d = ImageDraw.Draw(im)
    y = fy + 45
    for n, (t, dur) in enumerate(tracks):
        if y > fy + fs:
            break
        if n % 2:
            d.rectangle([P(fx), P(y), P(fx + fs) - 1, P(y + 32) - 1], fill=(35, 35, 35))
        current = n == 1
        text(im, str(n + 1), fx + 6, y + 8, 16, font("regular", 12), rgba(WHITE, 0.4), "right", 22)
        text(im, t, fx + 36, y + 7, 18, font("regular", 13), ACCENT if current else WHITE, w=fs - 36 - 50)
        text(im, dur, fx + fs - 48, y + 8, 16, font("regular", 12), rgba(WHITE, 0.4), "right", 38)
        y += 32
    # The list scrolls inside the flipped cover, so the last row is cut at its edge.
    clip = Image.new("L", im.size, 0)
    ImageDraw.Draw(clip).rectangle([P(fx), P(fy + 45), P(fx + fs) - 1, P(fy + fs) - 1], fill=255)
    im.putalpha(Image.composite(im.getchannel("A"), Image.new("L", im.size, 0), clip))
    full.alpha_composite(im)
    full.convert("RGB").save(os.path.join(out, "6-cover-flow-tracks.png"))

VIDEOS = [("Headlights (Official Video)", 0, "4:51"), ("Glass Houses (Live at Echo Hall)", 4, "5:38"),
          ("Low Tide", 3, "3:57"), ("Northbound (Official Video)", 9, "4:12"), ("Paper Moons", 1, "3:44"),
          ("Static Bloom", 8, "3:21"), ("Ember (Visualiser)", 5, "6:05")]

def video_thumb(i, w, h):
    """A made-up video still: the album's art cropped to 16:9 with a little lift and vignette."""
    a = art(i).convert("RGB")
    side = a.width
    ch = int(side * 9 / 16)
    top = int((side - ch) * (0.35 if i != 0 else 0.6))
    frame = a.crop((0, top, side, top + ch)).resize((P(w) * SS, P(h) * SS), Image.LANCZOS)
    vig = Image.new("L", frame.size, 0)
    ImageDraw.Draw(vig).ellipse([-frame.width * 0.2, -frame.height * 0.3, frame.width * 1.2, frame.height * 1.3], fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(frame.width * 0.08))
    frame = Image.composite(frame, Image.blend(frame, Image.new("RGB", frame.size, (0, 0, 0)), 0.45), vig).convert("RGBA")
    mask = Image.new("L", frame.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, frame.width - 1, frame.height - 1], radius=4 * S * SS, fill=255)
    frame.putalpha(mask)
    return frame.resize((P(w), P(h)), Image.LANCZOS)

def screen_videos(out):
    im = Image.new("RGBA", (640, 960), WHITE + (255,))
    status_bar(im)
    large_title(im, "Music Videos", 64)
    tw_, th_ = 112, 63
    row = th_ + 16
    y = 118
    for title, i, dur in VIDEOS:
        if y > 422:
            break
        paste(im, video_thumb(i, tw_, th_), P(16), P(y + 8))
        x = 16 + tw_ + 12
        tw = 320 - x - 16
        f = font("regular", 16)
        # Wrap the title to at most two lines, like the cell does.
        words, lines, cur = title.split(), [], ""
        for wd in words:
            t = (cur + " " + wd).strip()
            if text_w(t, f) / S <= tw or not cur:
                cur = t
            else:
                lines.append(cur); cur = wd
        lines.append(cur)
        if len(lines) > 2:
            lines = [lines[0], ellipsize(" ".join(lines[1:]), f, P(tw))]
        lh = 19
        block = len(lines) * lh + 3 + 16
        ty = y + (row - block) // 2
        for k, ln in enumerate(lines):
            text(im, ln, x, ty + k * lh, lh, f, TEXT, w=tw)
        text(im, f"{ALBUMS[i][1]} · {dur}", x, ty + len(lines) * lh + 3, 16, font("regular", 13), SECOND, w=tw)
        hline(im, x, y + row - 0.5, 320 - x)
        y += row
    nav_bar(im, "Music Videos", back="Library", title_alpha=0)
    mini_player(im, 0, "Headlights", "The Lanterns", playing=False)
    im.convert("RGB").save(os.path.join(out, "7-music-videos.png"))

def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    screen_library(out)
    screen_album(out)
    screen_now_playing(out)
    screen_eq(out)
    screen_coverflow(out)
    screen_coverflow(out, flipped=True)
    screen_videos(out)

if __name__ == "__main__":
    main()
