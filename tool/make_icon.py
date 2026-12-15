"""Draws the Dross app icon (the sieve mascot) and writes the macOS and Windows icon files.
Run from the project root: python3 tool/make_icon.py   (needs Pillow)"""
import math
from PIL import Image, ImageDraw

S = 4096  # draw big, shrink at the end for smooth edges
INK = (80, 91, 147)  # the sieve colour used in the app
FILES = [(255, 152, 0), (0, 150, 136), (233, 30, 99), (255, 193, 7), (3, 169, 244)]


def render() -> Image.Image:
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    # macOS-style rounded square: artwork 80% of the canvas, soft lavender fill.
    m = int(S * 0.0977)
    bg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(bg).rounded_rectangle((m, m, S - m, S - m), radius=int(S * 0.18), fill=(243, 242, 252, 255))
    img = Image.alpha_composite(img, bg)

    k = S * 0.0029  # scale from the in-app painter units
    ox, oy = S / 2, S / 2 + 6 * k  # origin of the painter's sieve space

    def P(x, y):
        return (ox + x * k, oy + y * k)

    # Files falling in (drawn first so the rim covers their feet).
    for i, col in enumerate(FILES):
        tile = Image.new("RGBA", (int(40 * k), int(46 * k)), (0, 0, 0, 0))
        d = ImageDraw.Draw(tile)
        w, h = 22 * k, 28 * k
        x0, y0 = (tile.width - w) / 2, (tile.height - h) / 2
        d.rounded_rectangle((x0, y0, x0 + w, y0 + h), radius=4 * k, fill=col + (255,))
        d.rectangle((x0 + 5 * k, y0 + 8 * k, x0 + 17 * k, y0 + 10 * k), fill=(255, 255, 255, 180))
        d.rectangle((x0 + 5 * k, y0 + 14 * k, x0 + 14 * k, y0 + 16 * k), fill=(255, 255, 255, 180))
        tile = tile.rotate([-9, 6, -4, 8, -7][i], resample=Image.BICUBIC, expand=True)
        cx, cy = P((i - 2) * 38, [-52, -66, -46, -62, -50][i])
        img.alpha_composite(tile, (int(cx - tile.width / 2), int(cy - tile.height / 2)))

    # Bowl: lower half of an ellipse, tinted fill, mesh, outline.
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    box = (*P(-90, -95), *P(90, 55))
    d.pieslice(box, 0, 180, fill=INK + (46,))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).pieslice(box, 0, 180, fill=255)
    mesh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    md = ImageDraw.Draw(mesh)
    for g in range(-90, 91, 15):
        md.line((*P(g, -20), *P(g, 60)), fill=INK + (110,), width=int(1.6 * k))
    for g in range(-20, 61, 15):
        md.line((*P(-90, g), *P(90, g)), fill=INK + (110,), width=int(1.6 * k))
    layer.paste(mesh, (0, 0), Image.composite(mesh.getchannel("A"), Image.new("L", (S, S), 0), mask))
    d.arc(box, 0, 180, fill=INK + (255,), width=int(4.5 * k))
    d.rounded_rectangle((*P(-98, -26), *P(98, -14)), radius=6 * k, fill=INK + (255,))
    # Face.
    for ex in (-28, 28):
        d.ellipse((*P(ex - 12, 2), *P(ex + 12, 26)), fill=(255, 255, 255, 255), outline=INK + (255,), width=int(2.2 * k))
        d.ellipse((*P(ex - 5, 11), *P(ex + 5, 21)), fill=(30, 30, 30, 255))
    d.arc((*P(-18, 17), *P(18, 39)), 14, 166, fill=INK + (255,), width=int(4.5 * k))
    img = Image.alpha_composite(img, layer)
    # Dust through the mesh.
    d = ImageDraw.Draw(img)
    for i, (x, y, r) in enumerate([(-24, 70, 3.5), (-4, 82, 3), (18, 72, 3.5), (34, 88, 2.5), (-34, 90, 2.5)]):
        a = (*P(x - r, y - r), *P(x + r, y + r))
        d.ellipse(a, fill=INK + (150,))
    return img.resize((1024, 1024), Image.LANCZOS)


if __name__ == "__main__":
    icon = render()
    icon.save("tool/icon_1024.png")
    mac = "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_%d.png"
    for n in (16, 32, 64, 128, 256, 512, 1024):
        icon.resize((n, n), Image.LANCZOS).save(mac % n)
    icon.save("windows/runner/resources/app_icon.ico", sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])
    print("icons written")
