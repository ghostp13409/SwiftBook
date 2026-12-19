"""Draws SwiftBook's icon: an open, glowing book with a play button on its
spine, framed by headphones, on a dark background.

Shapes are drawn in a 1024 x 1024 design space and written as Android vector
drawables (crisp at any size). The soft glow cannot be a vector, so the
adaptive icon's background layer is a bitmap per screen density with the glow
baked in. PNGs for older Android versions and the in-app copy
(assets/icon.png) come from the same shapes.

Usage: python tool/make_icon.py [preview.png]
"""
import math
import os
import re
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
RES = os.path.join(HERE, "..", "android", "app", "src", "main", "res")
ASSETS = os.path.join(HERE, "..", "assets")

# ---------------------------------------------------------------- shapes (1024 space)

HEADPHONES = (141, 120, 149)
BOOK = (252, 244, 236)
SPINE = (118, 100, 124)
PLAY = (106, 89, 115)
BG = (6, 4, 7)


def rrect(x, y, w, h, r):
    return (
        f"M{x + r},{y} L{x + w - r},{y} Q{x + w},{y} {x + w},{y + r} L{x + w},{y + h - r} "
        f"Q{x + w},{y + h} {x + w - r},{y + h} L{x + r},{y + h} Q{x},{y + h} {x},{y + h - r} "
        f"L{x},{y + r} Q{x},{y} {x + r},{y} Z"
    )


def band():
    """Headband: the top half of a ring, with short legs down into the ear cups."""
    cx, cy, ro, ri = 512, 560, 367, 319
    pts = [(cx - ro, 640)]
    pts += [(cx + ro * math.cos(a), cy - ro * math.sin(a)) for a in [math.pi - math.pi * i / 48 for i in range(49)]]
    pts += [(cx + ro, 640), (cx + ri, 640)]
    pts += [(cx + ri * math.cos(a), cy - ri * math.sin(a)) for a in [math.pi * i / 48 for i in range(49)]]
    pts += [(cx - ri, 640)]
    return "M" + " L".join(f"{x:.1f},{y:.1f}" for x, y in pts) + " Z"


BAND = band()
CUP_L = rrect(75, 500, 160, 308, 72)
CUP_R = rrect(789, 500, 160, 308, 72)
BOOK_SHAPE = (
    "M247,428 Q340,385 511,470 Q682,385 775,428 L775,808 "
    "Q692,790 511,862 Q330,790 247,808 Z"
)
SPINE_SHAPE = rrect(505, 505, 12, 357, 6)
PLAY_SHAPE = (
    "M445,580 Q445,565 457.3,571.8 L572.7,635.2 Q585,642 572.8,648.8 "
    "L457.2,713.2 Q445,720 445,705 Z"
)

# Colour layers, in drawing order: (paths, colour). Each path is one closed shape.
COLOUR_LAYERS = [
    ([BAND, CUP_L, CUP_R], HEADPHONES),
    ([BOOK_SHAPE], BOOK),
    ([SPINE_SHAPE], SPINE),
    ([PLAY_SHAPE], PLAY),
]

# Where the 1024 design sits in the 108 dp adaptive viewport (visible circle r = 36).
K = 0.063
TX = 54 - 512 * K
TY = 54 - 545 * K


def parse(path):
    """Absolute M/L/Q/Z path -> list of points (one closed shape)."""
    tokens = re.findall(r"[MLQZ]|-?[\d.]+", path)
    pts, i, pos = [], 0, (0.0, 0.0)
    while i < len(tokens):
        t = tokens[i]
        if t in "ML":
            pos = (float(tokens[i + 1]), float(tokens[i + 2]))
            pts.append(pos)
            i += 3
        elif t == "Q":
            c = (float(tokens[i + 1]), float(tokens[i + 2]))
            e = (float(tokens[i + 3]), float(tokens[i + 4]))
            for s in range(1, 17):
                u = s / 16
                pts.append(
                    (
                        (1 - u) ** 2 * pos[0] + 2 * (1 - u) * u * c[0] + u * u * e[0],
                        (1 - u) ** 2 * pos[1] + 2 * (1 - u) * u * c[1] + u * u * e[1],
                    )
                )
            pos = e
            i += 5
        else:
            i += 1
    return pts


def to_px(size):
    """Map design space to an icon canvas of `size` px (the full 108 dp layer)."""
    s = size / 108
    return lambda p: [((x * K + TX) * s, (y * K + TY) * s) for x, y in p]


def silhouette(paths, size, fill=255, cut=()):
    m = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(m)
    f = to_px(size)
    for p in paths:
        d.polygon(f(parse(p)), fill=fill)
    for p in cut:
        d.polygon(f(parse(p)), fill=0)
    return m


# ---------------------------------------------------------------- bitmaps

SS = 3  # supersampling


def background(size):
    """Dark background with a lavender glow behind the book (the adaptive background layer)."""
    big = size * SS
    img = Image.new("RGB", (big, big), BG)
    # Wide, dim lavender light behind everything.
    wide = Image.new("L", (big, big), 0)
    cx, cy = big * 0.5, big * 0.55
    ImageDraw.Draw(wide).ellipse([cx - big * 0.36, cy - big * 0.32, cx + big * 0.36, cy + big * 0.32], fill=150)
    wide = wide.filter(ImageFilter.GaussianBlur(big * 0.09))
    img = Image.composite(Image.new("RGB", (big, big), (92, 78, 102)), img, wide)
    # Bright halo hugging the book and, fainter, the headphones.
    halo = silhouette([BOOK_SHAPE], big, 255)
    halo = ImageChops.lighter(halo, silhouette([BAND, CUP_L, CUP_R], big, 110))
    halo = halo.filter(ImageFilter.GaussianBlur(big * 0.035))
    img = Image.composite(Image.new("RGB", (big, big), (222, 210, 228)), img, halo)
    return img.resize((size, size), Image.LANCZOS)


def foreground(size, mono=None):
    """The shapes on a transparent canvas; with mono, one colour (for themed icons)."""
    big = size * SS
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    if mono:
        a = silhouette([BAND, CUP_L, CUP_R], big, 150)
        a = ImageChops.lighter(a, silhouette([BOOK_SHAPE], big, 255, cut=[SPINE_SHAPE, PLAY_SHAPE]))
        img = Image.new("RGBA", (big, big), mono + (0,))
        img.putalpha(a)
    else:
        for paths, colour in COLOUR_LAYERS:
            layer = Image.new("RGBA", (big, big), colour + (255,))
            layer.putalpha(silhouette(paths, big))
            img.alpha_composite(layer)
    return img.resize((size, size), Image.LANCZOS)


def icon(size, shape="circle"):
    """The icon as a launcher shows it: layers composited, then masked."""
    full = background(size).convert("RGBA")
    full.alpha_composite(foreground(size))
    mask = Image.new("L", (size * SS, size * SS), 0)
    d = ImageDraw.Draw(mask)
    inset = size * SS * 18 / 108  # launchers show the middle 72 of the 108 dp layer
    if shape == "circle":
        d.ellipse([inset, inset, size * SS - inset, size * SS - inset], fill=255)
    else:
        w = size * SS - 2 * inset
        d.rounded_rectangle([inset, inset, inset + w, inset + w], radius=w * 0.3, fill=255)
    full.putalpha(mask.resize((size, size), Image.LANCZOS))
    return full


def crop_visible(img):
    """Cut the visible middle 72 dp out of a 108 dp layer image."""
    s = img.size[0]
    a = round(s * 18 / 108)
    return img.crop((a, a, s - a, s - a))


# ---------------------------------------------------------------- Android resources

def vector(layers, comment, mono=False):
    body = []
    for paths, colour, alpha, cuts in layers:
        data = " ".join([*paths, *cuts])
        fill = "#FFFFFFFF" if mono else f"#FF{colour[0]:02X}{colour[1]:02X}{colour[2]:02X}"
        body.append(
            f'        <path android:fillColor="{fill}" android:fillAlpha="{alpha}" '
            f'android:fillType="evenOdd" android:pathData="{data}"/>'
        )
    return f"""<?xml version="1.0" encoding="utf-8"?>
<!-- Generated by tool/make_icon.py. {comment} -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <group android:translateX="{TX:.3f}" android:translateY="{TY:.3f}" android:scaleX="{K}" android:scaleY="{K}">
{chr(10).join(body)}
    </group>
</vector>
"""


def write_resources():
    def write(rel, text):
        path = os.path.join(RES, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)

    write(
        "drawable/ic_launcher_foreground.xml",
        vector([(p, c, 1, []) for p, c in COLOUR_LAYERS], "Headphones, open book, play button."),
    )
    mono_layers = [([BAND, CUP_L, CUP_R], None, 0.6, []), ([BOOK_SHAPE], None, 1, [SPINE_SHAPE, PLAY_SHAPE])]
    write("drawable/ic_launcher_monochrome.xml", vector(mono_layers, "Themed-icon version.", mono=True))
    # Status-bar icon: same shapes, white, cropped to the 24 dp grid (viewport 66 around the centre).
    stat = vector(mono_layers, "Status-bar icon.", mono=True)
    stat = stat.replace('android:width="108dp" android:height="108dp"', 'android:width="24dp" android:height="24dp"')
    stat = stat.replace(
        'android:viewportWidth="108" android:viewportHeight="108"',
        'android:viewportWidth="66" android:viewportHeight="66"\n    android:tint="#FFFFFFFF"',
    )
    stat = stat.replace(
        f'android:translateX="{TX:.3f}" android:translateY="{TY:.3f}"',
        f'android:translateX="{TX - 21:.3f}" android:translateY="{TY - 21:.3f}"',
    )
    write("drawable/ic_stat_swiftbook.xml", stat)
    write(
        "mipmap-anydpi-v26/ic_launcher.xml",
        """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background"/>
    <foreground android:drawable="@drawable/ic_launcher_foreground"/>
    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>
</adaptive-icon>
""",
    )
    old = os.path.join(RES, "drawable", "ic_launcher_background.xml")
    if os.path.exists(old):
        os.remove(old)
    for folder, scale in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]:
        background(round(108 * scale)).save(os.path.join(RES, f"mipmap-{folder}", "ic_launcher_background.png"))
        # Older Android (7 and below): a 48 dp icon of the visible part.
        crop_visible(icon(round(72 * scale), "circle")).resize((round(48 * scale),) * 2, Image.LANCZOS).save(
            os.path.join(RES, f"mipmap-{folder}", "ic_launcher.png")
        )
    os.makedirs(ASSETS, exist_ok=True)
    crop_visible(icon(432, "squircle")).save(os.path.join(ASSETS, "icon.png"))


def preview(path):
    sheet = Image.new("RGBA", (1320, 620), (246, 245, 242, 255))
    sheet.alpha_composite(Image.new("RGBA", (660, 310), (24, 26, 31, 255)), (660, 310))
    big = 384  # 108 dp layer -> visible 256 px
    sheet.alpha_composite(crop_visible(icon(big, "circle")), (30, 25))
    sheet.alpha_composite(crop_visible(icon(big, "squircle")), (330, 25))
    themed = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    a, b = big * 18 / 108, big * 90 / 108
    ImageDraw.Draw(themed).ellipse([a, a, b, b], fill=(232, 222, 240, 255))
    themed.alpha_composite(foreground(big, mono=(70, 52, 82)))
    sheet.alpha_composite(crop_visible(themed), (690, 25))
    sheet.alpha_composite(crop_visible(icon(big, "squircle")), (990, 25))
    x = 50
    for s in (48, 64, 96, 144):
        img = crop_visible(icon(round(s * 1.5), "circle")).resize((s, s), Image.LANCZOS)
        sheet.alpha_composite(img, (x, 465 - s // 2))
        sheet.alpha_composite(img, (x + 660, 465 - s // 2))
        x += s + 50
    sheet.save(path)


if __name__ == "__main__":
    write_resources()
    if len(sys.argv) > 1:
        preview(sys.argv[1])
