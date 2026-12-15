"""Draws fictional pictures for the demo mode (tool/demo.dart): abstract landscapes, some with made-up EXIF data.
Run from the project root: python3 tool/make_demo.py   (needs Pillow). Nothing here comes from a real phone."""
import math
import random
from PIL import Image, ImageDraw, ImageFilter

OUT = "tool/demo"
N = 16


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def sky(d, w, h, top, bottom, to=0.8):
    for y in range(int(h * to)):
        d.line((0, y, w, y), fill=lerp(top, bottom, y / (h * to)))


def hills(d, w, h, base, color, amp, phase, seed):
    r = random.Random(seed)
    pts = [(0, h)]
    for x in range(0, w + 8, 8):
        pts.append((x, base + amp * math.sin(x / w * 5 + phase) + amp * 0.4 * math.sin(x / w * 11 + r.random())))
    pts.append((w, h))
    d.polygon(pts, fill=color)


PALETTES = [
    ((255, 183, 120), (255, 230, 190), (120, 90, 150), (70, 60, 120), (40, 40, 90)),  # sunrise
    ((20, 24, 60), (60, 70, 130), (30, 40, 80), (20, 28, 60), (10, 14, 40)),  # night
    ((110, 190, 240), (210, 238, 255), (90, 160, 120), (60, 130, 100), (40, 100, 80)),  # day
    ((250, 120, 100), (255, 200, 140), (150, 70, 100), (100, 50, 90), (60, 30, 70)),  # sunset
    ((150, 200, 220), (230, 240, 245), (200, 215, 225), (170, 190, 205), (130, 150, 170)),  # snow
]


def scene(i):
    portrait = i % 3 != 0
    w, h = (900, 1200) if portrait else (1200, 900)
    r = random.Random(i * 7919)
    p = PALETTES[i % len(PALETTES)]
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    sky(d, w, h, p[0], p[1])
    # sun or moon
    sx, sy = int(w * (0.2 + 0.6 * r.random())), int(h * (0.12 + 0.2 * r.random()))
    rad = int(min(w, h) * 0.07)
    d.ellipse((sx - rad, sy - rad, sx + rad, sy + rad), fill=(255, 250, 225) if i % 5 == 1 else (255, 244, 190))
    # stars at night
    if i % 5 == 1:
        for _ in range(70):
            x, y = r.randrange(w), r.randrange(int(h * 0.5))
            d.point((x, y), fill=(255, 255, 255))
    # layered hills
    hills(d, w, h, int(h * 0.62), p[2], h * 0.05, r.random() * 6, i)
    hills(d, w, h, int(h * 0.72), p[3], h * 0.04, r.random() * 6, i + 100)
    hills(d, w, h, int(h * 0.84), p[4], h * 0.03, r.random() * 6, i + 200)
    # a few simple trees or houses on the nearest hill
    for _ in range(5 + i % 4):
        x = r.randrange(40, w - 40)
        y = int(h * 0.84 + h * 0.03 * math.sin(x / w * 5)) + r.randrange(0, int(h * 0.1))
        s = r.randrange(18, 42)
        if i % 2:
            d.polygon([(x, y - 3 * s), (x - s, y), (x + s, y)], fill=tuple(max(0, c - 25) for c in p[4]))
        else:
            d.rectangle((x - s, y - s, x + s, y), fill=tuple(min(255, c + 40) for c in p[2]))
            d.polygon([(x - s - 4, y - s), (x, y - 2 * s), (x + s + 4, y - s)], fill=p[4])
    return img.filter(ImageFilter.GaussianBlur(0.6))


def exif_for(i):
    from PIL import Image as I
    e = I.Exif()
    e[0x010F] = "Demo Devices"
    e[0x0110] = "Demo Phone 1"
    e[0x0112] = 1
    e[0x0132] = f"2026:0{1 + i % 9}:{10 + i}:1{i % 10}:3{i % 6}:12"
    ifd = e.get_ifd(0x8769)
    ifd[0x9003] = f"2026:0{1 + i % 9}:{10 + i}:1{i % 10}:3{i % 6}:12"
    ifd[0x829D] = (18, 10)  # f/1.8
    ifd[0x8827] = 50 + 25 * (i % 4)  # ISO
    gps = e.get_ifd(0x8825)  # a made-up place: 0 N, 0 E ("Null Island")
    gps[1], gps[2], gps[3], gps[4] = "N", (0.0, 0.0, 0.0), "E", (0.0, 0.0, 0.0)
    return e


if __name__ == "__main__":
    for i in range(N):
        img = scene(i)
        kw = {"quality": 80, "optimize": True}
        if i % 3 != 1:  # two thirds carry EXIF (with a fictional location), the rest are clean
            kw["exif"] = exif_for(i)
        img.save(f"{OUT}/img_{i:02d}.jpg", **kw)
    print("demo pictures written")
