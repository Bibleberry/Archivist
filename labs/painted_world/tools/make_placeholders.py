#!/usr/bin/env python3
"""Synthetic placeholder art for Production Laboratory 001 (The Painted World).

Everything here is drawn procedurally from simple shapes: no external artwork.
Output is committed under art/, so this only needs running after changing it:

    python3 tools/make_placeholders.py      (from labs/painted_world/, needs Pillow)

The look imitates the *mechanics* of a painted plate (opaque planes, hard
decisive edges, coarse brush texture, painted light) so layering, occlusion and
lighting can be judged. It is not a proposal for the final art.
"""
import os
import random
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art")
W, H = 1920, 1080
rng = random.Random(1901)


def out(rel, img):
    path = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, optimize=True)


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + ((c[3],) if len(c) == 4 else ())


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def brush(img, box, base, count=160, length=40, width=9, spread=0.12, mask=None):
    """Coarse strokes of near-base colour inside box (clipped to mask when given)."""
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x0, y0, x1, y1 = box
    for _ in range(count):
        x = rng.uniform(x0, x1)
        y = rng.uniform(y0, y1)
        dx = rng.uniform(-length, length)
        dy = rng.uniform(-length * 0.35, length * 0.35)
        f = 1.0 + rng.uniform(-spread, spread)
        d.line([(x, y), (x + dx, y + dy)], fill=shade(base, f) + (255,), width=width)
    if mask is not None:
        alpha = Image.new("L", img.size, 0)
        alpha.paste(mask, (0, 0))
        layer.putalpha(Image.composite(layer.getchannel("A"), Image.new("L", img.size, 0), alpha))
    img.alpha_composite(layer)


def region(img, poly, colour, strokes=120, **kw):
    """Opaque flat plane plus brushwork clipped to it."""
    m = Image.new("L", img.size, 0)
    ImageDraw.Draw(m).polygon(poly, fill=255)
    flat = Image.new("RGBA", img.size, tuple(colour[:3]) + (255,))
    img.paste(flat, (0, 0), m)
    xs = [p[0] for p in poly]
    ys = [p[1] for p in poly]
    brush(img, (min(xs), min(ys), max(xs), max(ys)), colour, count=strokes, mask=m, **kw)
    ImageDraw.Draw(img).line(poly + [poly[0]], fill=shade(colour, 0.55) + (255,), width=3)


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


# Light conditions as an artist would paint them: wall, floor, sky, and painted light.
LIGHT = {
    "day": dict(wall=(176, 150, 98), floor=(120, 78, 46), sky=(150, 190, 214), dark=1.0, sun=(255, 230, 170), sun_a=110),
    "twilight": dict(wall=(150, 112, 92), floor=(98, 60, 44), sky=(222, 136, 92), dark=0.8, sun=(255, 160, 100), sun_a=70),
    "night": dict(wall=(62, 66, 84), floor=(44, 36, 40), sky=(26, 34, 70), dark=0.5, sun=(0, 0, 0), sun_a=0),
}


def lamp_pool(img, cx, cy, rx, ry, colour, alpha):
    pool = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(pool).ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=colour + (alpha,))
    img.alpha_composite(pool.filter(ImageFilter.GaussianBlur(40)))


def seated_plate(cond, lamp_lit=True):
    L = LIGHT[cond]
    img = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    region(img, rect(0, 0, W, 700), L["wall"], strokes=900, length=60, width=14)
    region(img, rect(0, 700, W, H), L["floor"], strokes=500, length=90, width=10)
    region(img, rect(0, 680, W, 712), shade(L["wall"], 0.6), strokes=40)  # skirting
    # Window: frame, sky, mullions.
    region(img, rect(240, 120, 660, 580), shade(L["wall"], 0.7), strokes=40)
    region(img, rect(270, 150, 630, 550), L["sky"], strokes=160, length=50)
    if cond == "night":
        ImageDraw.Draw(img).ellipse((540, 190, 590, 240), fill=(230, 226, 200, 255))
    for x in (450,):
        region(img, rect(x - 8, 150, x + 8, 550), shade(L["wall"], 0.55), strokes=4)
    region(img, rect(270, 342, 630, 356), shade(L["wall"], 0.55), strokes=4)
    # Doorway (the leaf is a separate prop): dark corridor behind it.
    region(img, rect(1290, 170, 1570, 704), shade(L["wall"], 0.62), strokes=40)
    region(img, rect(1310, 190, 1550, 700), shade(L["wall"], 0.25), strokes=60)
    # A painted picture on the wall (part of the plate, not interactive).
    region(img, rect(760, 200, 1020, 380), shade(L["wall"], 0.5), strokes=30)
    region(img, rect(780, 220, 1000, 360), mix(L["wall"], (90, 120, 90), 0.6), strokes=60)
    # Painted daylight: the window's light on the floor; at night nothing.
    if L["sun_a"]:
        patch = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ImageDraw.Draw(patch).polygon([(300, 760), (700, 760), (900, 1000), (420, 1000)], fill=L["sun"] + (L["sun_a"],))
        img.alpha_composite(patch.filter(ImageFilter.GaussianBlur(8)))
    if cond == "night" and lamp_lit:
        lamp_pool(img, 470, 760, 420, 260, (255, 190, 110), 70)  # the lamp painted lit
    return img


def door_plate(cond, lamp_lit=True):
    L = LIGHT[cond]
    img = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    region(img, rect(0, 0, W, 860), L["wall"], strokes=900, length=60, width=14)
    region(img, rect(0, 860, W, H), L["floor"], strokes=400, length=90, width=10)
    region(img, rect(0, 840, W, 872), shade(L["wall"], 0.6), strokes=30)
    region(img, rect(660, 60, 1180, 870), shade(L["wall"], 0.62), strokes=60)
    region(img, rect(700, 100, 1140, 866), shade(L["wall"], 0.25), strokes=80)
    # A coat hook and the edge of the window's light on the side wall.
    region(img, rect(1300, 300, 1330, 330), shade(L["wall"], 0.4), strokes=4)
    if L["sun_a"]:
        patch = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ImageDraw.Draw(patch).polygon([(0, 300), (260, 340), (260, 900), (0, 980)], fill=L["sun"] + (L["sun_a"] // 2,))
        img.alpha_composite(patch.filter(ImageFilter.GaussianBlur(12)))
    if cond == "night" and lamp_lit:
        lamp_pool(img, 140, 980, 360, 200, (255, 190, 110), 60)
    return img


def sprite(size, draw_fn):
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    draw_fn(img)
    return img


def door_leaf(w, h):
    def f(img):
        region(img, rect(0, 0, w - 1, h - 1), (96, 58, 36), strokes=120, length=30, width=8)
        for y0, y1 in ((h * 0.08, h * 0.45), (h * 0.55, h * 0.92)):
            region(img, rect(w * 0.15, y0, w * 0.85, y1), (82, 48, 30), strokes=30)
        ImageDraw.Draw(img).ellipse((w * 0.78, h * 0.5, w * 0.86, h * 0.54), fill=(200, 170, 90, 255))
    return sprite((w, h), f)


def door_leaf_open(w, h):
    # Opened inwards: a narrow sliver seen edge-on against the hinge side.
    def f(img):
        region(img, [(0, 0), (w - 1, 30), (w - 1, h - 30), (0, h - 1)], (70, 42, 26), strokes=30, length=12, width=6)
    return sprite((w, h), f)


def jamb(w, h):
    def f(img):
        region(img, rect(0, 0, w - 1, h - 1), (120, 96, 66), strokes=40, length=20, width=6)
    return sprite((w, h), f)


def visitor(pose, w, h, coat=(52, 64, 88)):
    """A figure in coat and hat. pose: standing | seated | side."""
    def f(img):
        d = ImageDraw.Draw(img)
        cx = w / 2
        head_r = w * 0.16
        hy = h * 0.14
        body_top = hy + head_r * 1.05
        if pose == "seated":
            region(img, [(cx - w * 0.36, body_top), (cx + w * 0.36, body_top), (cx + w * 0.44, h * 0.72), (cx - w * 0.44, h * 0.72)], coat, strokes=80, length=20, width=7)
            region(img, rect(cx - w * 0.40, h * 0.70, cx + w * 0.40, h * 0.86), shade(coat, 0.8), strokes=30)
            region(img, rect(cx - w * 0.34, h * 0.86, cx - w * 0.10, h - 1), (40, 36, 34), strokes=20)
            region(img, rect(cx + w * 0.10, h * 0.86, cx + w * 0.34, h - 1), (40, 36, 34), strokes=20)
        else:
            region(img, [(cx - w * 0.30, body_top), (cx + w * 0.30, body_top), (cx + w * 0.40, h * 0.74), (cx - w * 0.40, h * 0.74)], coat, strokes=100, length=20, width=7)
            region(img, rect(cx - w * 0.24, h * 0.74, cx - w * 0.04, h - 1), (40, 36, 34), strokes=20)
            region(img, rect(cx + w * 0.04, h * 0.74, cx + w * 0.24, h - 1), (40, 36, 34), strokes=20)
        d.ellipse((cx - head_r, hy - head_r, cx + head_r, hy + head_r), fill=(214, 172, 140, 255), outline=(120, 84, 64, 255), width=3)
        region(img, rect(cx - head_r * 1.1, hy - head_r * 1.6, cx + head_r * 1.1, hy - head_r * 0.55), (34, 30, 30), strokes=10)
        region(img, rect(cx - head_r * 1.6, hy - head_r * 0.7, cx + head_r * 1.6, hy - head_r * 0.5), (34, 30, 30), strokes=6)
        d.line([(cx, body_top), (cx, h * 0.6)], fill=(230, 226, 214, 255), width=6)  # shirt front
    return sprite((w, h), f)


def portrait():
    def f(img):
        region(img, rect(0, 0, 599, 799), (70, 84, 92), strokes=300, length=50, width=12)
        region(img, [(110, 520), (490, 520), (560, 799), (40, 799)], (52, 64, 88), strokes=120)
        ImageDraw.Draw(img).ellipse((190, 200, 410, 470), fill=(214, 172, 140, 255), outline=(120, 84, 64, 255), width=5)
        region(img, rect(170, 120, 430, 250), (34, 30, 30), strokes=30)
        region(img, rect(120, 230, 480, 262), (34, 30, 30), strokes=10)
        d = ImageDraw.Draw(img)
        d.ellipse((245, 320, 275, 340), fill=(40, 30, 30, 255))
        d.ellipse((325, 320, 355, 340), fill=(40, 30, 30, 255))
        d.line([(270, 410), (330, 410)], fill=(120, 60, 50, 255), width=5)
    return sprite((600, 800), f)


def chair_back(w, h):
    def f(img):
        region(img, rect(w * 0.12, 0, w * 0.88, h * 0.62), (110, 40, 36), strokes=80, length=20, width=7)
        region(img, rect(w * 0.05, h * 0.60, w * 0.95, h * 0.74), (88, 52, 32), strokes=30)
        region(img, rect(w * 0.08, h * 0.74, w * 0.16, h - 1), (70, 42, 26), strokes=6)
        region(img, rect(w * 0.84, h * 0.74, w * 0.92, h - 1), (70, 42, 26), strokes=6)
    return sprite((w, h), f)


def chair_arms(w, h):
    # Two armrests that pass in front of a seated figure: an occluder, not interactive.
    def f(img):
        region(img, rect(0, 0, w * 0.14, h - 1), (88, 52, 32), strokes=12)
        region(img, rect(w * 0.86, 0, w - 1, h - 1), (88, 52, 32), strokes=12)
    return sprite((w, h), f)


def chair_side(w, h):
    def f(img):
        region(img, rect(w * 0.6, 0, w * 0.78, h * 0.62), (110, 40, 36), strokes=30)
        region(img, rect(w * 0.1, h * 0.55, w * 0.85, h * 0.66), (88, 52, 32), strokes=20)
        region(img, rect(w * 0.12, h * 0.66, w * 0.2, h - 1), (70, 42, 26), strokes=4)
        region(img, rect(w * 0.7, h * 0.66, w * 0.78, h - 1), (70, 42, 26), strokes=4)
    return sprite((w, h), f)


def desk(w, h, top=(104, 66, 40)):
    def f(img):
        region(img, [(80, 0), (w - 80, 0), (w - 1, 150), (0, 150)], top, strokes=300, length=80, width=10)
        region(img, rect(0, 150, w - 1, h - 1), shade(top, 0.72), strokes=200, length=60, width=10)
    return sprite((w, h), f)


def drawer(w, h, opened):
    def f(img):
        if opened:
            region(img, rect(0, 0, w - 1, h * 0.35), (60, 38, 24), strokes=20)  # inside of the drawer
            region(img, rect(w * 0.2, h * 0.08, w * 0.6, h * 0.28), (232, 224, 200), strokes=10)  # paper inside
            region(img, rect(0, h * 0.35, w - 1, h - 1), (92, 58, 36), strokes=40)
        else:
            region(img, rect(0, h * 0.35, w - 1, h - 1), (86, 54, 34), strokes=40)
        ImageDraw.Draw(img).ellipse((w / 2 - 14, h * 0.62, w / 2 + 14, h * 0.62 + 28), fill=(196, 164, 90, 255))
    return sprite((w, h), f)


def lamp(w, h, shade_c, lit):
    def f(img):
        region(img, rect(w * 0.38, h - 40, w * 0.62, h - 1), (60, 60, 50), strokes=6)
        region(img, rect(w * 0.47, h * 0.42, w * 0.53, h - 40), (70, 70, 60), strokes=6)
        sc = shade_c if not lit else mix(shade_c, (255, 236, 170), 0.55)
        region(img, [(w * 0.25, 0), (w * 0.75, 0), (w - 1, h * 0.44), (0, h * 0.44)], sc, strokes=40, length=14, width=6)
    return sprite((w, h), f)


def book(w, h, opened):
    def f(img):
        if opened:
            region(img, [(0, 20), (w / 2, 0), (w / 2, h - 20), (0, h - 1)], (234, 226, 204), strokes=20)
            region(img, [(w / 2, 0), (w - 1, 20), (w - 1, h - 1), (w / 2, h - 20)], (226, 218, 196), strokes=20)
            d = ImageDraw.Draw(img)
            for i in range(6):
                y = 40 + i * (h - 70) / 6
                d.line([(16, y + 6), (w / 2 - 14, y)], fill=(90, 80, 70, 255), width=3)
                d.line([(w / 2 + 14, y), (w - 16, y + 6)], fill=(90, 80, 70, 255), width=3)
        else:
            region(img, [(20, 0), (w - 1, 0), (w - 21, h - 1), (0, h - 1)], (120, 34, 34), strokes=30)
            region(img, [(0, h - 16), (w - 21, h - 16), (w - 21, h - 1), (0, h - 1)], (230, 220, 196), strokes=6)
    return sprite((w, h), f)


def letter(w, h):
    # Deliberately not a rectangle: a folded sheet at an angle with a transparent corner.
    def f(img):
        region(img, [(30, 0), (w - 1, 24), (w - 40, h - 1), (0, h - 30)], (238, 230, 206), strokes=20, length=20, width=6)
        d = ImageDraw.Draw(img)
        for i in range(5):
            y = 30 + i * 22
            d.line([(40, y), (w - 60, y + 10)], fill=(70, 70, 110, 255), width=3)
    return sprite((w, h), f)


def inkwell(w, h):
    def f(img):
        region(img, [(w * 0.1, h * 0.3), (w * 0.9, h * 0.3), (w - 1, h - 1), (0, h - 1)], (30, 40, 60), strokes=10)
        region(img, rect(w * 0.35, 0, w * 0.65, h * 0.32), (40, 50, 70), strokes=4)
    return sprite((w, h), f)


def radial_mask(w, h, colour=(255, 255, 255)):
    """Soft light mask: white with alpha falloff; used additively or as a tint pool."""
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).ellipse((w * 0.1, h * 0.1, w * 0.9, h * 0.9), fill=255)
    m = m.filter(ImageFilter.GaussianBlur(min(w, h) * 0.12))
    img = Image.new("RGBA", (w, h), colour + (0,))
    img.putalpha(m)
    return img


def window_mask():
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    d.rectangle((270, 150, 630, 550), fill=255)  # the glass itself
    d.polygon([(300, 760), (700, 760), (900, 1000), (420, 1000)], fill=150)  # its light on the floor
    m = m.filter(ImageFilter.GaussianBlur(10)).resize((W // 4, H // 4))  # quarter resolution: a mask needs no detail
    img = Image.new("RGBA", m.size, (255, 255, 255, 0))
    img.putalpha(m)
    return img


def cutout_mask(w, h, hole):
    """Occluder mask cut from the plate: opaque frame/wall, transparent doorway."""
    m = Image.new("RGBA", (w, h), (255, 255, 255, 255))
    ImageDraw.Draw(m).rectangle(hole, fill=(255, 255, 255, 0))
    return m


def main():
    out("views/seated/cut_doorframe.png", cutout_mask(360, 570, (60, 60, 299, 569)))
    out("views/door/cut_doorframe.png", cutout_mask(600, 840, (60, 60, 499, 839)))
    out("views/seated/plate_night_lamp_off.png", seated_plate("night", lamp_lit=False))
    out("views/door/plate_night_lamp_off.png", door_plate("night", lamp_lit=False))
    for cond in LIGHT:
        out(f"views/seated/plate_{cond}.png", seated_plate(cond))
        out(f"views/door/plate_{cond}.png", door_plate(cond))
    out("views/seated/mask_window.png", window_mask())
    out("views/seated/mask_lamp.png", radial_mask(900, 560, (255, 200, 130)))
    out("views/door/mask_lamp.png", radial_mask(720, 400, (255, 200, 130)))
    out("props/door_leaf_closed.png", door_leaf(240, 510))
    out("props/door_leaf_open.png", door_leaf_open(60, 510))
    out("props/door_jamb_left.png", jamb(28, 540))
    out("props/door_leaf_closed_large.png", door_leaf(440, 766))
    out("props/door_leaf_open_large.png", door_leaf_open(90, 766))
    out("props/door_jamb_left_large.png", jamb(44, 810))
    out("props/chair_back.png", chair_back(300, 360))
    out("props/chair_arms.png", chair_arms(300, 70))
    out("props/chair_side.png", chair_side(260, 340))
    out("props/desk.png", desk(1600, 330))
    out("props/desk_corner.png", sprite((520, 260), lambda i: region(i, [(0, 0), (380, 0), (519, 259), (0, 259)], (104, 66, 40), strokes=120)))
    out("props/drawer_closed.png", drawer(420, 120, False))
    out("props/drawer_open.png", drawer(420, 120, True))
    out("props/lamp_off.png", lamp(200, 280, (40, 90, 70), False))
    out("props/lamp_on.png", lamp(200, 280, (40, 90, 70), True))
    out("props/lamp_side_off.png", lamp(150, 210, (40, 90, 70), False))
    out("props/lamp_side_on.png", lamp(150, 210, (40, 90, 70), True))
    out("props/book_closed.png", book(240, 150, False))
    out("props/book_open.png", book(360, 200, True))
    out("props/letter.png", letter(260, 170))
    out("props/inkwell.png", inkwell(70, 80))
    out("characters/visitor_standing.png", visitor("standing", 240, 600))
    out("characters/visitor_seated.png", visitor("seated", 260, 470))
    out("characters/visitor_portrait.png", portrait())
    # Supplied replacements for the swap exercise (same dimensions as what they replace).
    out("alternates/lamp_off_brass.png", lamp(200, 280, (150, 120, 50), False))
    out("alternates/lamp_on_brass.png", lamp(200, 280, (150, 120, 50), True))
    alt = seated_plate("day")
    alt_wall = Image.new("RGBA", (W, 700), (0, 0, 0, 0))
    region(alt_wall, rect(0, 0, W, 700), (98, 120, 110), strokes=900, length=60, width=14)
    alt.alpha_composite(Image.composite(alt_wall, alt.crop((0, 0, W, 700)), _wall_mask()), (0, 0))
    out("alternates/seated_plate_day_green.png", alt)
    # A deliberately wrong replacement, to see the validator's diagnostics.
    out("alternates/broken_lamp_wrong_size.png", lamp(180, 300, (150, 120, 50), False))


def _wall_mask():
    m = Image.new("L", (W, 700), 255)
    d = ImageDraw.Draw(m)
    d.rectangle((240, 120, 660, 580), fill=0)
    d.rectangle((1290, 170, 1570, 700), fill=0)
    d.rectangle((760, 200, 1020, 380), fill=0)
    d.rectangle((0, 680, W, 700), fill=0)
    return m


if __name__ == "__main__":
    main()
