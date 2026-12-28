"""Repaint the original grove scenery. Python 3.10+ and Pillow only.

Run from any directory. All sprites share the same origin (width / 2, height - 5).
The local drawing coordinates have positive y upward. No antialiasing or filtering.
"""
from __future__ import annotations

import argparse
from io import BytesIO
import math
from pathlib import Path
from random import Random
from PIL import Image, ImageColor, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "asset" / "grove" / "props"
SHEET = {}


def save_changed(image, path):
    """Skip identical files so previewing does not reimport a whole atlas in Godot."""
    stream = BytesIO()
    image.save(stream, format="PNG", optimize=True)
    data = stream.getvalue()
    if not path.exists() or path.read_bytes() != data:
        path.write_bytes(data)


def palette(series):
    return [ImageColor.getrgb("#" + color) for color in series.split()]


# Hues rotate away from warm yellow into cool pine shadows.
OAK = palette("142333 163739 175146 216b42 348843 57a33c 84bf45 b4d958 d8e96e fff3a3")
GOLD = palette("201f34 42273b 673342 963b30 c25929 df792b f4a638 f9ca52 fce778 fff5b5")
WILLOW = palette("102337 133344 134852 165959 13716a 249376 48ae78 7fc778 acde83 edefa1")
PINE = palette("13223a 193343 134749 155b4f 237159 308e5b 49a15b 7aba58 a0d16a d3e993")
FIR = palette("162039 192c46 1c4055 235564 216768 358470 4c9a80 6ab28e 97d09d d3eaaf")
FERN = palette("142330 1b3b32 225436 347133 46923a 78aa38 9aca49 c7dd58 e8ed7b fff1a1")
WOOD = palette("201828 352031 4d2b32 693736 884a39 a86344 c0834d e1a464 f8cd80 ffe4ac")
BIRCH = palette("241b28 3c2937 523443 72474a 95675c b68366 d8a16c eec48e f6dca4 fff6d2")
STONE = palette("121d2c 1e3040 334754 4d6270 607b82 7f9995 a2b3a6 c9cbb0 f3e2c0")
WARM = palette("201a29 432234 7f2b3a af3633 de5234 f5873d f8b550 f9dc7b fff4ca")
PETAL = palette("331b34 572645 853458 c74767 eb6472 f6898a f9b99a fce2bf fffada")
GEM = palette("152134 133548 155868 157974 24b38d 55eaad a8ffe2 f9ffe2")


def clamp(n, low=0, high=9):
    return min(high, max(low, int(n)))


class Sprite:
    def __init__(self, name, width, height, seed=0):
        assert width % 2 == 0
        self.name = name
        self.image = Image.new("RGBA", (width, height))
        self.p = ImageDraw.Draw(self.image)
        self.rng = Random(seed)
        self.cx, self.cy = width // 2, height - 5

    def xy(self, x, y):
        return self.cx + round(x), self.cy - round(y)

    def point(self, color, x, y):
        self.p.point(self.xy(x, y), color)

    def line(self, color, *points, w=1):
        self.p.line([self.xy(*p) for p in points], color, width=w)

    def poly(self, color, *points):
        self.p.polygon([self.xy(*p) for p in points], color)

    def oval(self, color, x, y, rx, ry):
        self.p.ellipse([self.xy(x - rx, y + ry), self.xy(x + rx, y - ry)], color)

    def dash(self, color, x, y, dx, dy=0):
        self.line(color, (x, y), (x + dx, y + dy))

    def shadow(self, radius=14, depth=4, offset=3):
        # A broken penumbra with short parallel pen strokes.
        r = self.rng
        for x, y, a, b, opacity in [
            (offset, 0, radius, depth, 54), (offset - 1, 0, radius * 0.84, depth * 0.83, 90),
            (0, 0, radius * 0.68, depth * 0.68, 121), (0, 0, radius * 0.48, depth * 0.48, 156)
        ]:
            for j in range(-round(b), round(b) + 1):
                hw = max(1, round(a * math.sqrt(max(0, 1 - (j/(b + 0.3))**2))))
                self.line((23, 35, 51, opacity), (x - hw, y + j),
                          (x + hw + r.randint(-2, 1), y + j))
        for i in range(7):
            x, y = r.choice([-1, 1]) * r.randint(int(radius * .55), radius), r.randint(-3, 3)
            self.dash((23, 35, 51, 75), x, y, r.choice([1, 1, 2]))

    def finish(self):
        bounds = self.image.getbbox()
        assert bounds[0] > 0 and bounds[1] > 0 and bounds[2] < self.image.width, (self.name,bounds)
        opaque = self.image.getchannel("A").point(lambda a: 255 if a==255 else 0)
        assert opaque.getbbox()[3] < self.image.height, f"{self.name} is clipped at the foot"
        assert self.image.getpixel((self.cx,self.cy))[3] > 0, f"{self.name} has a floating foot"
        SHEET[self.name] = self.image


def tuft(s, x, y, size=1, colors=FERN, light=0):
    r = s.rng
    s.oval(colors[0], x, y, size + 2, 1)
    leaves = [-1.3, .95, -.55, .5, -.13]
    for idx, tilt in enumerate(leaves):
        h = size + r.randint(1, 3)
        if idx in (0, 1):
            h -= 1
        x1, y1 = x + tilt * h, y + h
        x2, y2 = x + round(tilt * h * .32), y + h * .63
        s.poly(colors[1], (x - 1, y), (x2 - 1, y2), (x1, y1), (x2 + 1, y2), (x + 1, y))
        s.line(colors[clamp(3 + light)], (x, y), (x2, y2), (x1, y1))
        s.line(colors[clamp(6 + light)], (x2, y2), (x1, y1))
    s.dash(colors[clamp(5 + light)], x - 1, y, -size - 1, 1)


def trunk(s, lean=0):
    # Tapered pollard trunk with roots reaching out along the tile axes.
    w = WOOD
    def pts(*points):
        return [(x + round(lean * max(0, y - 6) / 28), y) for x, y in points]
    def poly(i, *points):
        s.poly(w[i], *pts(*points))
    def line(i, *points):
        s.line(w[i], *pts(*points))
    poly(0, (-12, 0), (-8, 3), (-6, 4), (-4, 11), (-4, 19), (-11, 24), (-15, 34),
         (-12, 37), (-8, 29), (-3, 26), (-3, 46), (4, 48), (3, 25), (7, 26),
         (13, 32), (17, 33), (14, 27), (12, 25), (5, 21), (4, 14), (6, 5),
         (8, 3), (12, 2), (13, 0), (9, 0), (6, 1), (7, -2), (3, -2), (0, -1),
         (-3, -2), (-6, -3), (-5, 0), (-5, 2), (-9, 0))
    poly(2, (-10, 1), (-5, 5), (-3, 14), (-3, 19), (-9, 24), (-14, 34), (-12, 34),
         (-9, 29), (-3, 25), (-2, 34), (2, 36), (2, 24), (6, 25), (14, 32),
         (15, 32), (12, 26), (4, 21), (3, 13), (5, 5), (10, 1), (5, 2), (6, -1),
         (0, 1), (-4, -1), (-2, 5), (-5, 3))
    poly(4, (-5, -2), (-2, 6), (-2, 13), (-3, 20), (-7, 24), (-11, 29), (-5, 25),
         (-2, 24), (0, 20), (1, 14), (0, 7), (1, 3), (2, 1), (-2, 3))
    poly(5, (-10, 1), (-5, 5), (-3, 11), (-3, 19), (-2, 16), (-2, 9), (-4, 4))
    poly(3, (5, 0), (3, 1), (1, 6), (2, 12), (3, 6), (3, 3))
    line(5, (6, 2), (4, 4), (4, 7))
    line(3, (0, 5), (-1, 12), (0, 16), (-3, 22), (-7, 24))
    line(6, (-5, -1), (-3, 1), (-2, 4), (-1, 7), (-2, 10))
    line(6, (-9, 2), (-6, 4), (-4, 8), (-3, 10))
    line(6, (-3, 12), (-3, 14), (-2, 16))
    line(1, (2, 9), (2, 15), (3, 21), (7, 24))
    line(3, (3, 13), (4, 21), (10, 25))
    line(2, (-6, 4), (-5, 6), (-4, 9))
    line(7, (-5, 1), (-4, 2))
    line(7, (-2, 5), (-2, 6))
    line(3, (-10, 25), (-13, 32))
    line(4, (0, 18), (3, 23), (10, 27))
    line(5, (-2, 13), (-1, 15), (-1, 18))
    line(5, (-3, 19), (-5, 21))
    s.oval(FERN[1], -9, 1, 3, 1)
    tuft(s, -8, 1, 2, light=-1)
    tuft(s, 8, 1, 1, light=-2)


# Each leaf brush is a handful of attached silhouettes; offsetting rows avoids tiling.
BRUSHES = [
    ((-3, 0, 2), (-2, 1, 2), (0, 2, 1), (0, 0, 2), (2, 1, 1), (0, -1, 1)),
    ((-3, 1, 2), (-1, 2, 2), (0, 1, 3), (-1, 0, 2), (1, -1, 1)),
    ((-3, 0, 2), (-2, 1, 1), (-1, 0, 3), (1, 1, 2), (2, 2, 2), (-1, -1, 1)),
    ((-2, 1, 1), (-1, 0, 3), (1, 1, 1), (-2, -1, 2), (2, 0, 2)),
    ((-2, 0, 3), (-1, 1, 1), (1, 1, 1), (0, -1, 2)),
    ((-1, 1, 1), (-2, 0, 3), (0, -1, 2), (2, 0, 1)),
    ((0, 1, 2), (-2, 0, 2), (-1, -1, 2)),
    ((-1, 1, 1), (-2, 0, 2), (1, 0, 2), (0, -1, 1)),
]


def brush(s, colors, index, x, y, small=False, shine=False):
    r = s.rng
    stamp = r.choice(BRUSHES[4:] if small else BRUSHES)
    for dx, dy, n in stamp:
        s.dash(colors[clamp(index)], x + dx, y + dy, n - 1)
    if shine:
        dx, dy, n = r.choice([q for q in stamp if q[1] > 0])
        s.dash(colors[clamp(index + 1)], x + dx, y + dy, n - 1)


def crown(s, colors, x, y, rx, ry, light):
    """Paint irregular shaded leaf masses with overlapping, clustered edge leaves."""
    r = s.rng
    # Mid-tone base and scalloped silhouettes.
    base = max(0, light - 5)
    s.oval(colors[base], x, y, rx - 2, ry - 1)
    count = int((rx + ry) * .9)
    for j in range(count):
        t = j * math.tau / count + r.uniform(-.16, .16)
        px = x + (rx - 2) * math.cos(t)
        py = y + (ry - 2) * math.sin(t)
        w, h = r.randint(2, 4), r.randint(2, 3)
        s.oval(colors[base], px, py, w, h)
        if r.random() < .8:
            brush(s, colors, base, px + w * math.cos(t), py + h * math.sin(t), small=True)
    # Nested zones displaced toward the light. Irregular groups break the contour.
    for i, (ox, oy, ax, ay) in enumerate([
        (-.03, .12, .98, .83), (-.09, .25, .92, .74),
        (-.18, .39, .79, .55), (-.27, .55, .6, .38),
        (-.38, .69, .37, .22)
    ]):
        hue = light - 4 + i
        if hue <= base:
            continue
        ox, oy = x + ox * rx, y + oy * ry
        ax, ay = ax * rx, ay * ry
        s.oval(colors[hue], ox, oy, ax - 1, max(0, ay - 1))
        n = max(4, int((ax + ay) * .95))
        for j in range(n):
            t = j * math.tau / n + r.uniform(-.18, .18)
            px = ox + (ax - 1) * math.cos(t)
            py = oy + (ay - 1) * math.sin(t)
            brush(s, colors, hue, px, py + r.choice([-1, 0, 0, 1]),
                  small=(i >= 3 or rx < 9), shine=(i == 4 and r.random() < .35))
        # Let shadow leaves poke into the lit area.
        for j in range(n // 4):
            t = r.uniform(-3.1, 0)
            px = ox + (ax - 1) * math.cos(t)
            py = oy + (ay - 1) * math.sin(t)
            brush(s, colors, hue - 1, px, py, True)
    # Lit stepping-stones among the shadows.
    for j in range(max(4, int(rx * ry / 16))):
        u, v = r.uniform(-1, 1), r.uniform(-.91, .64)
        if u*u + v*v > 1.03:
            continue
        px, py = x + u * rx, y + v * ry
        n = light + clamp(v * 2.3 - u, -2, 1) - r.randint(1, 3)
        brush(s, colors, n, px, py, small=True, shine=r.random() < .45)
        if r.random() < .3:
            s.point(colors[clamp(n + 1)], px - 2, py + 2)


def twig(s, vertices, index=2, bark=WOOD):
    s.line(bark[0], *vertices, w=2)
    s.line(bark[index], *vertices)


def aspen_trunk(s):
    b = BIRCH
    s.poly(b[0], (-11, 0), (-7, 2), (-5, 3), (-3, 9), (-3, 16), (-4, 19),
           (-10, 25), (-11, 36), (-8, 36), (-7, 27), (-3, 23), (-4, 33), (-3, 40),
           (3, 42), (1, 30), (1, 26), (6, 29), (9, 38), (13, 37), (9, 27), (2, 22),
           (3, 15), (4, 8), (3, 5), (5, 4), (7, 2), (12, 0), (6, 0), (5, 1),
           (6, -2), (-1, -1), (-4, -3), (-3, 1), (-6, 0))
    s.poly(b[2], (-7, 1), (-4, 3), (-2, 10), (-2, 19), (-9, 25), (-10, 35),
           (-9, 35), (-8, 27), (-2, 21), (-3, 33), (0, 38), (0, 24), (7, 29),
           (10, 36), (11, 36), (8, 28), (1, 22), (2, 14), (3, 8), (2, 4), (9, 1),
           (5, 1), (3, 2), (5, -1), (1, 0), (-2, -1), (-2, 2))
    s.poly(b[5], (-3, -1), (0, 5), (-1, 10), (-2, 19), (-7, 24), (-8, 27),
           (-2, 21), (0, 20), (1, 13), (1, 5), (3, 2), (1, 2), (0, 1))
    s.poly(b[7], (-7, 1), (-3, 4), (-2, 10), (-2, 17), (0, 13), (0, 7), (-2, 3))
    s.line(b[4], (-1, 0), (0, 5), (-1, 8), (-1, 13))
    s.line(b[6], (3, 1), (2, 3), (1, 13))
    s.line(b[3], (0, 19), (0, 23), (8, 29))
    s.line(b[4], (-9, 28), (-9, 32), (-10, 34))
    s.line(b[8], (-5, 2), (-3, 4), (-2, 7))
    s.line(b[8], (-2, 10), (-2, 14))
    s.dash(b[8], -1, 16, -1, 2)
    for x, y, length in [(2, 3, -2), (1, 6, -1), (-1, 7, -1), (1, 10, 2), (0, 13, 2),
                         (2, 16, -1), (1, 17, -3), (1, 20, -1)]:
        s.dash(b[1], x, y, length)
    s.dash(b[4], -1, 11, -1)
    s.dash(b[4], -2, 18, 2)
    s.dash(b[4], -2, 6, 1)
    twig(s, [(-9, 26), (-14, 30), (-17, 30), (-20, 34)], index=3)
    twig(s, [(2, 17), (7, 21), (13, 23), (18, 29)], index=3)
    twig(s, [(13, 24), (13, 30), (16, 35)], index=2)
    s.line(b[5], (3, 18), (7, 21), (10, 22))
    s.line(b[5], (-9, 27), (-13, 30))
    # A few leaves below the crown.
    for x, y, tint in [(-14, 31, 5), (-17, 32, 6), (13, 29, 3), (16, 27, 4), (18, 30, 4)]:
        brush(s, GOLD, tint, x, y, True, True)
    s.oval(FERN[1], -9, 1, 4, 1)
    tuft(s, -8, 1, 3, light=0)
    tuft(s, 8, 1, 1, light=-2)
    s.dash(GOLD[6], -4, -1, -1)
    s.dash(GOLD[4], 8, -1, 1)
    s.dash(GOLD[7], 5, 1, 1)


def droplet(s, x, y, length, color, sway=0, leafiness=.8, colors=WILLOW):
    """Tapered hanging leaf strand, with a long enough tip to read against the trunk."""
    r = s.rng
    left = x
    x0 = x
    for i in range(length):
        x0 = left + round(sway * (i/length)**1.4 + .65 * math.sin((i + left) * .4))
        tint = clamp(color - (i / length) * 2 + r.choice([0, 1, 1]))
        s.point(colors[clamp(tint - 1)], x0, y-i)
        if r.random() <= leafiness and i < length - 1:
            side = r.choice([-1, 1])
            s.dash(colors[tint], x0 + side, y-i, side, 1)
            if i < length * .72:
                s.dash(colors[tint], x0 - side, y-i, side)
                if side == -1 and r.random() < .8:
                    s.point(colors[clamp(tint + 1)], x0 - 1, y-i+1)
        if r.random() < .12:
            s.point(colors[clamp(tint + 1)], x0 - 1, y-i)
    s.point(colors[clamp(color - 1)], x0 + 1, y-length)


def river_tree():
    s = Sprite("willow", 92, 91, 1441)
    s.shadow(17, 4, 5)
    for group in [(-20, 40, 15, 10, 4), (8, 48, 16, 10, 4), (17, 42, 15, 10, 4), (-7, 47, 14, 9, 3)]:
        crown(s, WILLOW, *group)
    for x in range(-31, 31, 4):
        droplet(s, x, 40, s.rng.randint(9, 23), 2, -3)
    b = WOOD
    twig(s, [(-4, 16), (-12, 21), (-19, 22), (-24, 32), (-23, 40)], index=3)
    twig(s, [(-18, 22), (-14, 26), (-13, 35)])
    twig(s, [(5, 20), (10, 21), (14, 26), (24, 33), (25, 37)])
    twig(s, [(17, 29), (14, 34), (14, 37)])
    s.poly(b[0], (-14, 0), (-9, 1), (-6, 4), (-6, 10), (-9, 14), (-10, 20),
           (-16, 28), (-17, 42), (-9, 42), (-12, 29), (-6, 23), (-4, 31), (7, 42),
           (14, 44), (9, 32), (3, 28), (3, 22), (8, 24), (14, 36), (17, 34), (11, 22),
           (2, 19), (2, 14), (5, 10), (5, 6), (11, 3), (15, 1), (9, 0), (5, 1), (6, -2),
           (3, -1), (0, 0), (-5, -3), (-4, 1), (-8, -1))
    s.poly(b[2], (-10, 1), (-5, 5), (-5, 10), (-8, 14), (-9, 20), (-15, 28),
           (-16, 38), (-11, 39), (-13, 28), (-6, 22), (-3, 30), (8, 40), (11, 40),
           (8, 33), (2, 28), (2, 21), (8, 23), (14, 33), (10, 23), (1, 19), (0, 16),
           (3, 10), (4, 6), (12, 1), (4, 2), (5, -1), (0, 1), (-3, -1), (-3, 2), (-8, 0))
    s.poly(b[4], (-4, -1), (-2, 4), (0, 9), (-2, 13), (-7, 17), (-11, 25),
           (-6, 20), (-4, 22), (-1, 27), (6, 33), (0, 26), (-2, 20), (-2, 17),
           (2, 10), (2, 6), (0, 4))
    s.poly(b[3], (-8, 1), (-4, 5), (-4, 9), (-6, 14), (-2, 10), (-2, 5), (-5, 2))
    s.line(b[5], (-11, 0), (-6, 2), (-3, 5), (-3, 9), (-5, 12))
    s.line(b[6], (-5, -2), (-2, 2), (0, 7), (0, 9), (-3, 13), (-6, 15))
    s.line(b[5], (4, 0), (2, 4), (2, 8))
    s.line(b[5], (-8, 16), (-7, 19), (-5, 19), (-3, 23))
    s.line(b[3], (-1, 15), (0, 18), (6, 21))
    s.line(b[1], (1, 12), (-3, 16), (-4, 18), (-4, 21))
    s.line(b[3], (-4, 10), (-6, 10), (-10, 14))
    s.line(b[4], (-9, 20), (-13, 26), (-13, 29))
    s.dash(b[6], -7, 15, -1, 3)
    s.dash(b[6], -4, 19, 1, 2)
    s.dash(b[1], -1, 9, -3, 3)
    s.dash(b[3], 6, 3, -2, 2)
    tuft(s, -9, 1, 2, WILLOW)
    tuft(s, 9, 1, 3, WILLOW)
    tuft(s, 7, 0, 1, FERN)
    for x, y, length, tint in [
        (-32, 41, 26, 5), (-29, 40, 21, 4), (-25, 40, 27, 4), (-22, 39, 23, 3),
        (-18, 43, 17, 4), (-14, 45, 19, 4), (-10, 45, 26, 3), (-6, 41, 16, 3),
        (-3, 46, 15, 3), (3, 41, 17, 3), (6, 40, 13, 4), (10, 41, 23, 4),
        (14, 42, 19, 3), (19, 42, 16, 3), (22, 41, 25, 4), (25, 42, 24, 3),
        (28, 43, 30, 3), (31, 45, 32, 4), (33, 44, 23, 3), (35, 44, 28, 2)
    ]:
        droplet(s, x, y, length, tint, -2)
    for group in [
        (27, 43, 11, 9, 5), (-31, 44, 8, 9, 6), (-16, 48, 16, 11, 5),
        (15, 47, 16, 9, 5), (-3, 43, 10, 10, 4), (19, 57, 13, 9, 6),
        (0, 60, 17, 11, 7), (-18, 57, 16, 10, 7), (-6, 68, 14, 10, 7),
        (6, 64, 14, 9, 7), (-10, 61, 12, 9, 8), (-24, 54, 10, 7, 8),
        (12, 52, 14, 8, 7), (-8, 49, 11, 8, 7), (-26, 45, 7, 5, 6)
    ]:
        crown(s, WILLOW, *group)
    for x, y, length, tint in [
        (-35, 48, 20, 6), (-33, 47, 25, 5), (-28, 49, 17, 5), (-22, 52, 18, 6),
        (-15, 51, 27, 5), (-13, 51, 20, 5), (-7, 52, 15, 6), (-1, 49, 12, 5),
        (7, 54, 21, 5), (13, 55, 18, 5), (16, 54, 26, 5), (21, 51, 14, 5),
        (28, 48, 25, 5), (30, 46, 29, 4), (36, 44, 17, 4)
    ]:
        droplet(s, x, y, length, tint, -3)
    s.finish()



def hardwood():
    s = Sprite("oak", 88, 97, 92)
    s.shadow(18, 4, 4)
    for group in [(-12, 42, 15, 10, 3), (12, 42, 13, 9, 4), (0, 53, 19, 13, 4)]:
        crown(s, OAK, *group)
    trunk(s, lean=4)
    twig(s, [(-2, 17), (-11, 21), (-15, 26), (-21, 30), (-23, 36)])
    s.line(WOOD[3], (-2, 17), (-5, 19), (-9, 20))
    twig(s, [(5, 19), (11, 23), (16, 25), (21, 31), (26, 33)])
    twig(s, [(15, 25), (15, 30), (19, 36)])
    s.line(WOOD[4], (-10, 21), (-14, 26), (-18, 28))
    s.line(WOOD[3], (7, 21), (11, 23), (16, 25))
    for x, y, tint in [(-21, 29, 4), (-22, 31, 5), (-16, 29, 3), (19, 27, 4), (25, 30, 4)]:
        brush(s, OAK, tint, x, y, True, True)
    for group in [
        (25, 43, 9, 7, 5), (-26, 40, 10, 8, 5), (-18, 52, 15, 11, 6),
        (4, 41, 11, 8, 4), (-12, 38, 9, 7, 5), (16, 50, 14, 10, 5),
        (23, 59, 10, 8, 6), (-16, 64, 13, 11, 7), (-4, 54, 16, 11, 6),
        (9, 63, 14, 9, 6), (5, 72, 11, 8, 7), (-5, 76, 12, 10, 8),
        (-16, 68, 11, 7, 8), (-25, 55, 10, 7, 7), (-7, 58, 10, 7, 7),
        (15, 57, 7, 6, 7), (-18, 42, 7, 5, 6), (2, 48, 9, 6, 6),
    ]:
        crown(s, OAK, *group)
    for x, y, length, tint in [(-26, 34, 8, 4), (-21, 32, 10, 4), (16, 33, 5, 3),
                                (23, 35, 9, 4), (25, 34, 6, 4)]:
        droplet(s, x, y, length, tint, 0, .35, OAK)
    s.finish()

    s = Sprite("aspen", 68, 109, 360)
    s.shadow(15, 4, 4)
    for group in [(-10, 40, 12, 9, 3), (9, 44, 10, 11, 4), (2, 53, 14, 14, 3)]:
        crown(s, GOLD, *group)
    aspen_trunk(s)
    for group in [
        (-16, 41, 9, 7, 6), (-2, 45, 12, 11, 4), (12, 46, 10, 9, 6),
        (-13, 51, 11, 10, 7), (15, 57, 10, 10, 5), (6, 63, 11, 10, 7),
        (-7, 61, 14, 10, 6), (-15, 68, 9, 8, 7), (11, 71, 7, 9, 6),
        (-2, 75, 13, 11, 7), (0, 86, 9, 10, 8), (-9, 77, 8, 8, 8),
        (-2, 69, 9, 7, 8), (4, 55, 9, 7, 7), (-8, 51, 8, 6, 8),
        (12, 48, 8, 6, 6), (-17, 45, 7, 5, 6)
    ]:
        crown(s, GOLD, *group)
    s.finish()


def pine_limb(s, color, x, y, span, fall, thick, light):
    # Sweep the lash outwards. A branch has its own dark fringe, bright top and end needles.
    r = s.rng
    sign = -1 if span < 0 else 1
    rise = min(3, int(thick * .45))
    def pos(u, z=0):
        return x + u * span, y - fall * u + z - rise * math.sin(math.pi * u)
    def c(idx):
        return color[clamp(light + idx)]
    s.poly(c(-5), pos(0, thick), pos(.2, thick * .87), pos(.63, thick * .71),
           pos(.85, thick * .34), pos(1), pos(.90, -2), pos(.72, -thick * .44),
           pos(.5, -thick*.54), pos(.22, -thick * .74), pos(0, -thick*.5))
    count = max(4, int(abs(span) * .45))
    for j in range(count):
        u = (j + r.uniform(.1, .85)) / count
        size = r.randint(2, max(3, round(thick*.85)))
        z = -thick * .52 * (1 - u * .55) + r.choice([0, 1, 1])
        a, b = pos(u, z)
        dx = min(size + 1, int(size * (.45 + u))) * sign
        s.poly(c(-5), (a - sign, b + 3), (a, b), (a + dx, b - size),
               (a + dx * .6, b - size * .33), (a + sign, b + 2))
        s.dash(c(-4), a, b, dx, -size + 1)
        if r.random() < .52:
            s.dash(c(-4), a, b, -sign, -2)
    for idx, z in [(-3, .18), (-2, .5), (-1, .75)]:
        u1 = .95 if idx == -3 else (.82 if idx == -2 else .64)
        width = max(1, round(thick *.44))
        s.line(c(idx), *[pos(u*u1/4, z*thick*(1 - .75*u*u1/4)) for u in range(5)], w=width)
        for j in range(count):
            u = (j + r.random()) / count * u1
            a, b = pos(u, z * thick * (1 - u*.7) + r.randint(-1, 1))
            length = min(5, round(r.uniform(.38, .84) * thick) + 1)
            dx = sign * round(length * (.57 + .35*u))
            s.poly(c(idx), (a - sign, b + 1), (a, b - 1), (a + dx, b - length),
                   (a + dx - sign, b - 1), (a + 2 * sign, b))
            if r.random() < .57:
                s.dash(c(idx + 1), a, b, sign, -1)
            if r.random() < .45:
                s.dash(c(idx + 1), a + dx - 1, b - length + 1, sign, -2)
    for j in range(max(2, count // 2)):
        u = r.random() * .73
        a, b = pos(u, (.74 - .64 * u)*thick)
        s.dash(c(0), a, b, sign*r.randint(1, 3), -r.randint(1, 3))
        if r.random() < .47:
            s.dash(c(0), a, b, sign, 0)
            s.point(c(1), a + sign, b + 1)


def pine_tier(s, colors, x, y, left, right, fall, thick, tint):
    r = s.rng
    pine_limb(s, colors, x, y, right, fall - 2, thick, tint - 1)
    pine_limb(s, colors, x, y + 1, -left, fall + 1, thick, tint)
    pine_limb(s, colors, x, y - 1, right * .64, fall + 1, thick - 1, tint - 1)
    pine_limb(s, colors, x, y + 1, -left * .56, fall + 3, thick, tint)
    # Facing the light, one branch foreshortens towards the viewer.
    pine_limb(s, colors, x - 1, y, (right - left) * .45 + r.choice([-1, 1]) * 5,
              fall + 4, thick, tint)


def evergreen_trunk(s, x):
    b = WOOD
    s.poly(b[0], (x-9, 0), (x-4, 4), (x-3, 10), (x-3, 35), (x+4, 36),
           (x+4, 6), (x+6, 3), (x+10, 1), (x+5, 0), (x+4, -1), (x+1, -1),
           (x-3, -2), (x-3, 1), (x-6, 0))
    s.poly(b[2], (x-6, 1), (x-3, 4), (x-2, 9), (x-2, 34), (x+2, 34), (x+3, 6),
           (x+4, 3), (x+7, 1), (x+2, 2), (x+3, 0), (x-2, -1), (x-1, 3))
    s.poly(b[4], (x-6, 1), (x-3, 4), (x-2, 9), (x-2, 21), (x, 18), (x, 7), (x-2, 3))
    s.line(b[3], (x+3, 1), (x+1, 4), (x+1, 15))
    s.line(b[4], (x-1, 0), (x+1, 5), (x, 9))
    s.line(b[6], (x-3, 2), (x-2, 6), (x-2, 10))
    s.line(b[6], (x-2, 11), (x-1, 13))
    s.line(b[1], (x+1, 8), (x, 12), (x+1, 18))
    s.dash(b[3], x-2, 9, 2, 2)
    s.dash(b[3], x-2, 5, 2, 3)
    s.dash(b[4], x+3, 3, 2, -1)
    tuft(s, x-7, 1, 1, light=-1)
    tuft(s, x+6, 1, 2, light=-2)


def needletop(s, colors, x, y):
    for index, coords in [
        (2, [(3, -14), (4, -12), (1, -6), (0, 0), (-2, -9), (-6, -13), (-1, -11), (0, -14), (1, -11)]),
        (4, [(2, -11), (0, -6), (-1, -2), (-2, -7), (-4, -11)]),
        (6, [(0, -5), (-1, -2), (-1, -6), (-5, -9), (-1, -7), (0, -8)])
    ]:
        s.poly(colors[index], *[(x + a, y + b) for a, b in coords])
    s.line(colors[7], (x, y), (x-1, y-4), (x-3, y-6))
    s.line(colors[8], (x-1, y-2), (x-2, y-1))
    s.dash(colors[5], x+1, y-4, 2, 1)
    s.dash(colors[3], x+1, y-7, 3, -3)
    s.dash(colors[3], x+2, y-6, 3, -2)
    s.dash(colors[6], x, y-7, 2, -2)
    s.dash(colors[8], x-3, y-7, -1, -1)


def evergreens():
    s = Sprite("pine", 80, 108, 880)
    s.shadow(16, 4, 3)
    evergreen_trunk(s, -1)
    twig(s, [(-3, 20), (-9, 18), (-15, 18), (-19, 21)])
    twig(s, [(2, 18), (9, 17), (13, 17), (19, 21)])
    needletop(s, PINE, 6, 99)
    for layer in [
        (-1, 28, 28, 24, 6, 6, 5), (-2, 37, 26, 30, 7, 7, 6), (0, 45, 30, 21, 8, 7, 6),
        (1, 55, 22, 24, 9, 7, 6), (2, 63, 22, 15, 8, 6, 7), (2, 72, 14, 17, 8, 6, 7),
        (2, 79, 13, 8, 8, 5, 7), (4, 86, 10, 8, 8, 4, 7), (5, 90, 6, 4, 7, 3, 8)
    ]:
        pine_tier(s, PINE, *layer)
    s.finish()
    s = Sprite("fir", 58, 84, 623)
    s.shadow(15, 4, 4)
    evergreen_trunk(s, 0)
    needletop(s, FIR, -3, 76)
    for layer in [
        (-1, 24, 22, 22, 10, 6, 6), (0, 32, 20, 19, 9, 6, 6),
        (0, 40, 17, 21, 10, 6, 6), (-1, 48, 17, 14, 11, 5, 7),
        (-2, 55, 11, 14, 10, 5, 7), (-1, 61, 11, 8, 10, 4, 7),
        (-3, 67, 6, 6, 9, 3, 8)
    ]:
        pine_tier(s, FIR, *layer)
    s.finish()



def pebble(s, x, y, size=1, tint=0):
    b = STONE
    s.oval(b[0], x, y, size+1, size)
    s.oval(b[3+tint], x, y+.75, size+.4, size-.4)
    s.dash(b[6+tint], x-size, y+size, size)
    s.dash(b[4+tint], x+1, y, size-1)
    if size > 1:
        s.dash(b[1], x+1, y-1, size-1)
        s.dash(b[5+tint], x, y+2, 1)


def moss(s, x, y, width, shade=0, hanging=False):
    r = s.rng
    for j in range(width):
        k = j + x
        d = y + r.choice([-1, 0, 0, 0, 1])
        s.dash(OAK[1], k, d, 0, -2)
        if r.random() > .55:
            s.dash(OAK[2], k, d-1, 0, -1)
        s.dash(FERN[clamp(4 + shade)], k, d, 0, -1)
        s.dash(FERN[clamp(r.choice([6, 7]) + shade)], k, d, 0, 1)
    if hanging:
        droplet(s, x+width-3, y-1, 6, 5+shade, -1, .7, OAK)


def boulders():
    b = STONE
    s = Sprite("boulder", 52, 34, 653)
    s.shadow(18, 4, 3)
    # Irregular wall of blue granite with an uplifted ochre-lit cap.
    s.poly(b[0], (-17, 3), (-17, 10), (-13, 18), (-6, 23), (3, 24), (8, 22),
           (13, 16), (15, 8), (16, 6), (14, 2), (8, 0), (5, 0), (2, -2),
           (-8, -2), (-13, 0))
    s.poly(b[1], (-16, 3), (-16, 10), (-11, 18), (5, 22), (12, 16), (14, 8),
           (15, 6), (12, 2), (4, 1), (1, -1), (-7, -1))
    s.poly(b[2], (-16, 5), (-14, 13), (-6, 18), (5, 19), (9, 12), (6, 8),
           (5, 4), (0, 2), (-4, 1), (-9, 1))
    s.poly(b[3], (5, 22), (11, 16), (12, 12), (10, 11), (6, 12), (4, 16))
    s.poly(b[3], (-16, 8), (-10, 17), (-5, 18), (-2, 12), (-6, 5), (-12, 4))
    s.poly(b[3], (0, 16), (4, 17), (6, 12), (3, 7), (-1, 5))
    s.poly(b[4], (-16, 10), (-13, 17), (-10, 20), (-6, 17), (-7, 10), (-10, 8), (-13, 8))
    s.poly(b[4], (8, 20), (11, 17), (11, 15), (7, 15), (6, 17))
    s.poly(b[5], (-13, 17), (-8, 21), (-4, 23), (3, 23), (8, 21), (6, 15),
           (1, 12), (-7, 12), (-12, 14))
    s.poly(b[6], (-12, 17), (-9, 20), (-5, 22), (0, 22), (-4, 16), (-8, 14), (-12, 15))
    s.poly(b[6], (-7, 13), (0, 14), (3, 15), (1, 13), (-3, 12))
    s.dash(b[7], -13, 17, 3, 3)
    s.dash(b[7], -9, 20, 4, 2)
    s.dash(b[7], -10, 14, 3, -1)
    s.dash(b[5], -15, 11, 3, 3)
    s.dash(b[3], -12, 6, 2, -1)
    s.dash(b[3], 0, 3, 3, 1)
    s.line(b[1], (4, 21), (4, 19), (2, 17), (0, 17), (-3, 10), (-5, 9), (-7, 5), (-7, 3))
    s.line(b[4], (4, 20), (2, 18), (0, 18), (-3, 13))
    s.dash(b[6], 0, 17, -2, -4)
    s.line(b[2], (-2, 13), (-1, 11), (2, 10), (3, 8))
    s.line(b[1], (8, 13), (7, 9), (9, 8), (10, 6), (13, 6))
    s.line(b[4], (8, 11), (8, 9), (10, 8))
    s.dash(b[5], -8, 8, -2, 1)
    s.dash(b[4], -11, 6, -1, 1)
    s.dash(b[5], 4, 14, 2, 1)
    s.dash(b[6], 7, 21, -2, 1)
    moss(s, -4, 23, 9)
    moss(s, -9, 21, 9, shade=0)
    moss(s, -11, 20, 4)
    moss(s, -14, 16, 6, hanging=True)
    moss(s, 6, 16, 5, -1, True)
    for x,y in [(-7, 19), (-7, 17), (-9, 15), (-5, 18), (5, 19), (6, 15), (2, 21)]:
        s.dash(FERN[4], x, y, 1)
        s.point(FERN[6], x, y+1)
    pebble(s, 12, 2, 3)
    pebble(s, 8, 0, 1)
    pebble(s, 17, 1)
    pebble(s, -13, 1, 2)
    pebble(s, -16, 0)
    tuft(s, -16, 2, 3, light=0)
    tuft(s, 15, 2, 2, light=-1)
    tuft(s, -7, 0, 2, light=-1)
    s.finish()

    s = Sprite("boulder_small", 42, 23, 537)
    s.shadow(14, 3, 3)
    s.poly(b[0], (-13, 2), (-12, 10), (-7, 14), (-3, 15), (4, 13),
           (8, 8), (10, 3), (7, 0), (1, -2), (-8, -1))
    s.poly(b[1], (-12, 3), (-7, 12), (4, 12), (9, 3), (6, 1), (1, -1), (-8, 0))
    s.poly(b[2], (-11, 4), (-7, 10), (2, 8), (5, 3), (3, 2), (-3, 0), (-7, 2))
    s.poly(b[3], (-12, 5), (-11, 10), (-7, 13), (4, 11), (6, 8), (0, 4), (-4, 3), (-9, 3))
    s.poly(b[4], (-10, 7), (-8, 12), (-2, 14), (3, 12), (4, 9), (-3, 5))
    s.poly(b[5], (-11, 8), (-10, 11), (-6, 13), (-3, 14), (2, 12), (2, 9), (-4, 7))
    s.line(b[6], (-11, 8), (-8, 12), (-3, 14), (1, 12))
    s.line(b[6], (-11, 8), (-7, 7), (-3, 7))
    s.dash(b[7], -10, 10, 2, 2)
    s.line(b[1], (2, 12), (0, 9), (0, 7), (2, 5), (3, 2))
    s.line(b[6], (1, 12), (-1, 9), (-1, 7))
    s.dash(b[4], -9, 4, 3, -1)
    s.dash(b[3], -5, 1, 3, 1)
    s.point(b[4], -2, 3)
    moss(s, -7, 13, 6, 0)
    moss(s, 2, 9, 4, -1)
    pebble(s, 9, 3, 3)
    pebble(s, 12, 1, 2)
    pebble(s, 6, 0, 1)
    pebble(s, -10, 0, 1)
    tuft(s, -12, 1, 2)
    tuft(s, 6, 2, 2, light=-1)
    s.finish()


def pillar():
    s = Sprite("rune_pillar", 48, 56, 236)
    s.shadow(17, 4, 4)
    b = STONE
    # Collapsed fragments behind the marker.
    s.poly(b[0], (-18, 4), (-17, 10), (-12, 15), (-5, 15), (-5, 4), (-10, 1))
    s.poly(b[2], (-17, 4), (-16, 11), (-9, 13), (-8, 5), (-11, 2))
    s.poly(b[4], (-17, 8), (-16, 11), (-12, 14), (-8, 14), (-9, 9), (-12, 7))
    s.line(b[6], (-16, 10), (-12, 14), (-10, 14))
    # Two blocks of a plinth, each step following the isometric grid.
    for y, hw in [(3, 13), (7, 11)]:
        dy = hw // 2
        s.poly(b[0], (-hw, y), (-hw, y+4), (0, y+dy+4), (hw, y+4), (hw, y), (0, y-dy))
        s.poly(b[1], (-hw+1, y+1), (-hw+1, y+4), (hw-1, y+4), (hw-1, y), (0, y-dy+1))
        s.poly(b[3], (-hw+1, y), (-hw+1, y+4), (0, y+4-dy), (0, y+1-dy))
        s.poly(b[5], (-hw, y+4), (0, y+dy+4), (hw, y+4), (0, y+4-dy))
        s.line(b[6], (-hw+1, y+4), (0, y+4-dy))
        s.line(b[4], (0, y+4-dy), (hw-1, y+4))
        s.dash(b[2], 0, y+3-dy, 0, -2)
        s.dash(b[4], -hw+2, y+1, 1, -1)
        s.dash(b[2], -4, y+4-dy, 1, -1)
    # Split, chipped upright. The face is deliberately wider than the return.
    s.poly(b[0], (-9, 11), (-9, 31), (-8, 33), (-9, 36), (-9, 44),
           (-3, 48), (1, 47), (2, 44), (3, 46), (6, 44), (6, 39), (10, 37),
           (10, 28), (9, 24), (10, 23), (10, 11), (3, 7))
    s.poly(b[2], (2, 8), (2, 38), (5, 43), (5, 39), (9, 37), (9, 28),
           (8, 25), (9, 21), (9, 12))
    s.poly(b[3], (3, 31), (4, 39), (9, 37), (9, 30), (7, 28))
    s.poly(b[4], (-8, 12), (-8, 31), (-7, 33), (-8, 36), (-8, 44),
           (-4, 46), (0, 45), (1, 42), (3, 40), (2, 8))
    s.poly(b[3], (-8, 12), (-7, 22), (-4, 20), (-4, 16), (2, 14), (2, 8))
    s.poly(b[5], (-8, 35), (-8, 44), (-3, 47), (0, 45), (1, 40), (1, 35), (-4, 32))
    s.poly(b[6], (-8, 44), (-3, 47), (0, 46), (0, 43), (-3, 42))
    s.dash(b[7], -8, 44, 5, 3)
    s.dash(b[7], -6, 42, 3, -1)
    s.dash(b[6], -8, 43, 0, -6)
    s.line(b[2], (-8, 36), (-6, 34), (-3, 34), (-1, 31))
    s.line(b[6], (-7, 36), (-6, 35), (-3, 35))
    s.dash(b[1], 3, 31, 5, 4)
    s.dash(b[3], 4, 29, 4, 3)
    s.line(b[1], (4, 18), (5, 21), (8, 22), (9, 24))
    s.dash(b[3], 5, 20, 3, 1)
    s.dash(b[1], 4, 10, 0, 5)
    s.dash(b[3], 1, 17, 0, 14)
    s.dash(b[5], 2, 12, 0, 21)
    s.dash(b[5], -8, 15, 0, 15)
    s.dash(b[5], -7, 18, 1, 1)
    s.dash(b[5], -2, 14, 2, -1)
    s.dash(b[1], -6, 13, 2, 3)
    s.dash(b[6], -6, 31, 3, -1)
    s.dash(b[2], -5, 12, 2, -1)
    # Inset luminous knot and two halves of a stem.
    rune = [(-3, 18), (-3, 29), (-6, 26), (-3, 21), (0, 24), (-3, 29), (-3, 31)]
    s.line(GEM[0], *rune, w=3)
    s.line(GEM[2], *[(x+1, y-1) for x, y in rune])
    s.line(GEM[5], *rune)
    s.line(GEM[6], (-6, 26), (-3, 29), (-2, 27))
    s.point(GEM[7], -3, 29)
    s.point(GEM[7], -3, 22)
    s.point(GEM[7], -3, 18)
    s.dash(GEM[4], -3, 16, 0, -1)
    # Windblown moss and a hanging ivy strand.
    moss(s, -9, 42, 6, -1, True)
    moss(s, 3, 38, 6, -2, True)
    moss(s, -16, 12, 6, -1)
    moss(s, 4, 9, 6, -1)
    pebble(s, 12, 3, 3)
    pebble(s, 16, 2, 2)
    pebble(s, -9, 1, 2)
    tuft(s, -14, 2, 3)
    tuft(s, 11, 0, 2, light=-1)
    tuft(s, -5, 0, 1, light=-2)
    s.finish()



def fern(s, x, y, length, direction=1, arch=0, shade=0, color=FERN):
    p = [(x + direction * i, y + round(arch * (i / length) + (length / 2) * math.sin(i / length * 2.45)))
         for i in range(length+1)]
    for i, (px, py) in enumerate(p):
        if i in (0, len(p)-1):
            continue
        size = max(1, int((length - i) / 3.5))
        tint = shade + round(i/length * 3)
        s.dash(color[clamp(tint+2)], px, py, direction, size)
        s.dash(color[clamp(tint+1)], px, py, direction, -size)
        s.point(color[clamp(tint+4)], px + direction, py + size)
    s.line(color[clamp(shade+3)], *p)
    s.line(color[clamp(shade+5)], *p[len(p)//2:])


def small_blossom(s, x, y, color=PETAL, large=False, white=False):
    if large:
        s.oval(color[1], x, y, 3, 2)
        s.oval(color[2], x, y+1, 2, 2)
        for a,b in [(-2, 0), (0, 2), (2, 1), (0, -1)]:
            s.oval(color[7 if white else 4], x+a, y+b, 1, 1)
            s.point(color[8 if white else 6], x+a, y+b+1)
            s.point(color[8 if white else 5], x+a-1, y+b)
        s.point(color[8], x-2, y+1)
        s.dash(color[1], x, y+1, 1, -1)
        s.point(GOLD[7], x, y)
        s.point(GOLD[9], x-1, y)
    else:
        s.oval(color[3], x, y, 1, 1)
        s.dash(color[7 if white else 5], x-1, y, 2)
        s.dash(color[8 if white else 6], x-1, y+1, 1)
        s.point(color[7 if white else 6], x, y-1)
        s.point(GOLD[8], x, y)


def shrubs():
    s = Sprite("bush", 50, 29, 158)
    s.shadow(18, 4, 3)
    for group in [(-11, 8, 7, 5, 5), (-2, 9, 8, 7, 5), (7, 9, 9, 6, 6),
                  (-4, 14, 9, 6, 7), (-11, 10, 6, 4, 6), (11, 6, 6, 4, 5),
                  (1, 6, 7, 4, 5)]:
        crown(s, FERN, *group)
    tuft(s, -15, 2, 3, light=-1)
    fern(s, -11, 4, 8, -1)
    fern(s, -8, 1, 10, 1, arch=3, shade=-1)
    fern(s, 8, 2, 9, 1)
    s.finish()

    s = Sprite("bush_flower", 54, 33, 149)
    s.shadow(18, 4, 4)
    for group in [(-10, 9, 7, 5, 5), (3, 10, 10, 7, 6), (13, 8, 6, 5, 5),
                  (-2, 15, 8, 7, 7), (-12, 9, 6, 5, 7), (8, 8, 6, 5, 6),
                  (-3, 5, 8, 4, 5)]:
        crown(s, OAK, *group)
    fern(s, -12, 2, 10, -1, arch=1, shade=-1)
    fern(s, 10, 1, 11, 1, arch=2)
    for x, y, big, white in [
        (-12, 13, True, False), (-3, 20, True, True), (-5, 11, True, False),
        (4, 17, True, False), (12, 11, True, True), (3, 6, True, False),
        (8, 15, False, False), (-9, 17, False, True), (-14, 9, False, False),
        (7, 10, False, True), (-1, 14, False, True), (0, 23, False, False),
        (16, 9, False, False), (-9, 5, False, True)
    ]:
        small_blossom(s, x, y, PETAL, big, white)
    tuft(s, -7, 1, 2, light=-1)
    s.finish()

    s = Sprite("bush_berry", 48, 34, 206)
    s.shadow(16, 4, 3)
    for group in [(-8, 8, 7, 5, 5), (7, 9, 8, 6, 5), (0, 16, 10, 8, 7),
                  (-9, 11, 6, 5, 6), (8, 9, 6, 4, 6), (0, 7, 6, 5, 5)]:
        crown(s, PINE, *group)
    for x, y in [(-11, 10), (-6, 17), (0, 11), (4, 20), (10, 11), (7, 6)]:
        s.dash(PINE[1], x-1, y, 2, 3)
        s.dash(PINE[6], x, y+2, 1, 1)
        for dx, dy in [(-1, 0), (2, 1), (1, -2)]:
            s.oval(WARM[1], x+dx, y+dy, 1, 1)
            s.dash(WARM[4], x+dx-1, y+dy, 1)
            s.point(WARM[5], x+dx, y+dy+1)
            s.point(WARM[7], x+dx-1, y+dy+1)
    tuft(s, -10, 1, 3, colors=FERN, light=0)
    tuft(s, 14, 1, 2, colors=PINE, light=-1)
    fern(s, 7, 1, 10, 1, arch=2, shade=-1)
    s.finish()


def rushes():
    s = Sprite("reeds", 42, 36, 24)
    s.shadow(13, 3, 3)
    r = s.rng
    for center, gy, height, tint in [(-6, 3, 17, -2), (6, 3, 16, -1), (0, 1, 19, 0)]:
        for i in range(10):
            dx = r.choice([-1,1]) * r.randint(3, 11)
            dy = r.randint(height//2, height)
            mid = center + round(dx * .35)
            h = gy + round(dy*.79)
            s.poly(FERN[clamp(2 + tint)], (center-1, gy), (mid-1, h), (center+dx, gy+dy),
                   (mid+1, h), (center+1, gy))
            s.line(FERN[clamp(4 + tint)], (center, gy), (mid, h), (center+dx, gy+dy))
            s.line(FERN[clamp(6 + tint)], (mid, h), (center+dx, gy+dy))
    for x,y,dx,h in [(-6, 2, -5, 21), (3, 3, 5, 20), (0, 3, -2, 25), (6, 1, 6, 16)]:
        mid = x + dx*.4
        s.line(FERN[2], (x, y), (mid, y+h*.65), (x+dx, y+h))
        s.line(FERN[6], (x-1, y+4), (mid-1, y+h*.65), (x+dx-1, y+h))
        px, py = x + dx, y + h
        tilt = -1 if dx > 0 else 1
        s.line(WOOD[1], (px, py), (px+tilt, py-5), w=3)
        s.line(WOOD[4], (px, py), (px+tilt, py-4))
        s.line(WOOD[6], (px-1, py), (px+tilt-1, py-4))
        s.point(GOLD[7], px, py+1)
    for x in (-8, -4, 0, 4, 9):
        tuft(s, x, 1, r.randint(2,5), colors=PINE, light=-1)
    s.dash((157, 237, 205, 220), -14, -1, 5)
    s.dash((197, 244, 216, 185), -7, -2, 7)
    s.dash((157, 237, 205, 210), 5, -1, 6)
    s.finish()



def signpost():
    s = Sprite("signpost", 42, 46, 58)
    s.shadow(11, 3, 4)
    w = WOOD
    # Squared stake, triangular crown and two stakes nailed across it.
    s.poly(w[0], (-3, 0), (-3, 36), (0, 39), (3, 37), (3, 0), (0, -1))
    s.poly(w[2], (-2, 0), (-2, 35), (0, 37), (2, 36), (2, 1), (0, 0))
    s.poly(w[4], (-2, 2), (-2, 36), (0, 35), (0, 1))
    s.poly(w[7], (-2, 36), (0, 38), (2, 36), (0, 35))
    s.dash(w[6], -2, 3, 0, 6)
    s.dash(w[6], -2, 10, 0, 4)
    s.dash(w[3], -1, 7, 0, 4)
    s.dash(w[3], 2, 3, 0, 12)
    s.dash(w[1], 1, 2, 0, 3)
    s.line(w[5], (-2, 10), (0, 9), (2, 10))
    # Broad arrow pointing northeast.
    s.poly(w[0], (-5, 25), (11, 33), (12, 36), (17, 32), (12, 23), (12, 25),
           (-3, 18), (-5, 19), (-4, 22), (-6, 23))
    s.poly(w[2], (-4, 24), (11, 32), (12, 34), (16, 32), (12, 26),
           (-3, 19), (-4, 20))
    s.poly(w[5], (-4, 23), (12, 31), (12, 34), (15, 31), (12, 27),
           (-3, 20), (-4, 21))
    s.poly(w[6], (-4, 24), (12, 32), (12, 34), (14, 32), (11, 30), (-3, 22))
    s.line(w[7], (-4, 24), (11, 32), (12, 34))
    s.line(w[8], (-3, 25), (2, 27))
    s.dash(w[4], -4, 21, 2, 1)
    s.dash(w[4], 1, 23, 6, 3)
    s.dash(w[4], 3, 27, 3, 1)
    s.line(w[9], (7, 28), (12, 30), (11, 28))
    s.dash(w[9], 12, 30, -3)
    s.dash(w[7], -3, 22, 1, 1)
    s.point(w[2], -4, 22)
    s.oval(STONE[0], 0, 24, 1, 1)
    s.point(STONE[7], 0, 25)
    # Lower arrow pointing northwest.
    s.cy += 3
    s.poly(w[0], (-15, 23), (-11, 25), (8, 16), (9, 10), (8, 8), (-9, 16),
           (-10, 14), (-16, 22))
    s.poly(w[3], (-14, 22), (-10, 24), (7, 16), (8, 10), (7, 9), (-10, 17))
    s.poly(w[5], (-14, 22), (-10, 23), (7, 15), (7, 11), (-10, 18))
    s.line(w[7], (-14, 22), (-10, 24), (7, 16))
    s.line(w[6], (-10, 22), (7, 14))
    s.dash(w[4], -3, 17, 5, -2)
    s.dash(w[4], 4, 13, 2, -1)
    s.line(w[9], (-10, 19), (-12, 21), (-7, 20))
    s.oval(STONE[0], 0, 15, 1, 1)
    s.point(STONE[7], 0, 16)
    s.cy -= 3
    # Faded vermilion cloth tied under the cap.
    s.poly(WARM[1], (-3, 33), (-8, 34), (-12, 32), (-15, 32), (-13, 30),
           (-14, 28), (-10, 29), (-6, 31), (-3, 30))
    s.poly(WARM[4], (-3, 33), (-8, 33), (-12, 31), (-13, 31), (-12, 30),
           (-10, 30), (-7, 32), (-3, 31))
    s.dash(WARM[6], -11, 32, 4, 2)
    s.line(WARM[1], (-3, 32), (0, 31), (3, 32), w=4)
    s.line(WARM[4], (-3, 33), (0, 32), (3, 33), w=2)
    s.dash(WARM[6], -2, 34, 2, -1)
    pebble(s, 4, 1, 2)
    pebble(s, -3, 0, 1)
    tuft(s, -5, 1, 3)
    tuft(s, 6, 0, 1, light=-1)
    s.finish()


def mushroom(s, x, y, size=3, light=0):
    h = size + 2
    s.line(WOOD[1], (x, y), (x+1, y+h), w=3)
    s.line(BIRCH[6+light], (x, y+1), (x+1, y+h))
    s.dash(BIRCH[8], x-1, y+1, 1, 1)
    s.oval(WARM[1], x, y+h, size, max(size*.58, 1))
    s.oval(WARM[3], x, y+h+1, size, max(size*.66, 1))
    s.oval(WARM[4+light], x-1, y+h+2, size-1, max(size*.5, 1))
    s.dash(WARM[5+light], x-size, y+h+1, 2, 2)
    s.dash(WARM[7], x-1, y+h+round(size*.5)+1, -1)
    s.point(WARM[8], x+1, y+h+1)
    if size >= 3:
        s.point(WARM[8], x-2, y+h+1)
        s.point(WARM[8], x, y+h+3)
        s.dash(BIRCH[6], x-1, y+h-1, 1)


def log():
    s = Sprite("fallen_log", 54, 34, 390)
    w = WOOD
    # Elongated contact shadow follows a receding diagonal, ending at the high edge of the tile.
    for col, size in [((20, 33, 41, 75), 10), ((20, 33, 41, 116), 8), ((20, 33, 41, 154), 6)]:
        for x in range(-9, 13):
            s.oval(col, x, (x+9)*.37, size, size*.42)
    s.poly(w[0], (-16, 5), (-13, 12), (9, 22), (13, 22), (17, 17), (17, 9),
           (15, 6), (-7, -2), (-13, -1))
    s.poly(w[2], (-15, 6), (-12, 12), (10, 21), (13, 21), (16, 17), (16, 9),
           (14, 7), (-8, -1), (-12, 0))
    s.poly(w[3], (-11, 11), (10, 21), (14, 19), (16, 13), (11, 9),
           (-7, 1))
    s.poly(w[4], (-12, 11), (10, 21), (14, 18), (14, 15), (-8, 6))
    s.poly(w[5], (-12, 11), (9, 21), (12, 20), (13, 17), (-6, 9))
    s.line(w[7], (-10, 12), (4, 18), (9, 20))
    s.line(w[6], (-9, 11), (-5, 13), (-2, 13), (2, 15))
    s.dash(w[3], -6, 11, 8, 3)
    s.line(w[2], (-4, 8), (0, 10), (4, 10), (12, 14), (14, 13))
    s.line(w[1], (-3, 2), (4, 6), (7, 6), (15, 10))
    s.line(w[3], (-3, 4), (2, 6), (4, 8), (7, 8))
    s.dash(w[5], -2, 8, 5, 2)
    s.dash(w[6], 2, 12, 5, 2)
    s.dash(w[5], 9, 11, 4, 2)
    s.dash(w[4], 0, 6, 4, 2)
    s.dash(w[1], 5, 7, -2, 1)
    s.dash(w[3], 15, 11, -1, 5)
    # Growth rings and the broken pith.
    s.oval(w[0], -10, 5, 7, 7)
    s.oval(w[2], -10, 5, 6, 6)
    s.oval(w[4], -10, 6, 5, 5)
    s.oval(w[6], -10, 6, 4, 5)
    s.oval(w[4], -10, 6, 3, 4)
    s.oval(w[6], -10, 6, 2, 3)
    s.oval(w[3], -10, 6, 1, 2)
    s.point(w[6], -10, 6)
    s.line(w[7], (-14, 5), (-14, 8), (-12, 10), (-10, 11))
    s.line(w[7], (-11, 4), (-10, 3), (-8, 5))
    s.line(w[2], (-15, 2), (-13, 4), (-11, 4))
    s.line(w[3], (-8, 11), (-9, 9), (-9, 7))
    s.dash(w[3], -4, 4, -2, 1)
    # A split branch stub, moss and mushrooms.
    s.poly(w[1], (5, 12), (7, 16), (11, 17), (11, 14), (8, 11))
    s.oval(w[3], 8, 15, 3, 2)
    s.oval(w[6], 8, 16, 2, 1)
    s.dash(w[7], 7, 17, 1)
    moss(s, -9, 12, 6, -1)
    moss(s, -5, 14, 6, -1, True)
    moss(s, 4, 19, 7)
    moss(s, 9, 21, 5)
    mushroom(s, 1, 16, 3)
    mushroom(s, -3, 15, 2)
    tuft(s, -16, 2, 2)
    tuft(s, 14, 6, 3)
    tuft(s, 4, 3, 3, light=-1)
    fern(s, 8, 4, 11, 1)
    mushroom(s, 9, 3, 2)
    s.finish()



def flowers(name, tint):
    s = Sprite(name, 30, 19, 71 + tint)
    s.shadow(10, 2, 1)
    for x,y,size in [(-6, 1, 3), (-1, 2, 3), (4, 1, 4), (8, 0, 1)]:
        tuft(s, x, y, size, light=0)
    petals = PETAL if not tint else palette("1a2134 2f2453 423470 654588 8958bb a372cd c792e6 e4c1f5 fff5e5")
    for x,y,h,big in [(-7, 1, 5, False), (-1, 1, 8, True), (5, 2, 5, False), (1, 0, 4, False)]:
        s.line(FERN[3], (x, y), (x-1, y + h - 1), (x-1, y + h))
        s.dash(FERN[6], x, y+1, 2, 1)
        small_blossom(s, x-1, y+h, color=petals, large=big, white=not tint)
    s.dash(FERN[5], 4, 2, 2, 2)
    s.point(FERN[7], 5, 2)
    s.finish()


def small_scatter():
    s = Sprite("pebbles", 30, 13, 72)
    s.shadow(10, 2, 1)
    pebble(s, -4, 1, 2)
    pebble(s, -8, 0, 1)
    pebble(s, 3, 3, 3)
    pebble(s, 7, 1, 1)
    pebble(s, 1, -1, 1)
    s.dash(STONE[4], 10, -1, 1)
    s.point(STONE[6], 10, 0)
    s.finish()
    s = Sprite("grass", 28, 15, 771)
    s.shadow(9, 2, 2)
    tuft(s, -5, 1, 2, light=0)
    tuft(s, 4, 1, 2, light=-1)
    tuft(s, 0, 0, 5, light=0)
    s.dash(FERN[5], 6, 1, 3, 2)
    s.dash(FERN[7], 8, 3, 1, 1)
    s.finish()
    s = Sprite("fern", 36, 21, 419)
    s.shadow(11, 3, 2)
    tuft(s, 0, 1, 4, light=-1)
    for x, y, length, side, z, shade in [(-3, 1, 11, -1, 1, 0), (0, 1, 11, -1, 5, -1),
                                        (0, 1, 7, 1, 10, -1), (3, 1, 11, 1, 4, 0),
                                        (-1, 1, 6, -1, 7, 1), (1, 0, 9, 1, 0, -1),
                                        (-1, 0, 9, -1, 0, 0)]:
        fern(s, x, y, length, side, z, shade)
    s.finish()
    s = Sprite("mushrooms", 36, 22, 165)
    s.shadow(11, 3, 2)
    tuft(s, 6, 1, 4, light=-1)
    tuft(s, -4, 1, 3, light=-1)
    mushroom(s, -2, 2, 4)
    mushroom(s, 6, 0, 3, -1)
    mushroom(s, -8, 0, 2)
    tuft(s, 1, 0, 1)
    s.finish()
    flowers("daisies", 0)
    flowers("violets", 1)


def water_leaves():
    for name, bloom in [("lilies", True), ("lily_pads", False)]:
        s = Sprite(name, 48, 21, 32)
        water = (31, 66, 91, 132)
        ripple = (196, 249, 231, 186)
        leaves = [(-10, 6, 6), (9, 6, 7), (0, 2, 9), (13, 0, 4), (-13, 0, 4)] if bloom else [
            (-4, 6, 7), (10, 3, 6), (-12, 1, 5), (2, 0, 4)]
        for x,y,hw in leaves:
            s.oval(water, x+1, y-1, hw+1, max(1,hw*.5))
            s.oval(PINE[1], x, y, hw, max(1,hw*.5))
            s.oval(PINE[4], x, y+1, hw, max(1,hw*.5))
            s.oval(FERN[4], x-1, y+1, hw-1, max(1,hw*.46))
            s.oval(FERN[5], x-2, y+2, max(1,hw-3), max(1,hw*.27))
            s.dash(FERN[7], x-hw+2, y+hw*.35, max(1,hw//3), 1)
            side = -1 if s.rng.random() < .5 else 1
            s.poly(PINE[1], (x, y+1), (x+side*hw*.44, y-hw*.5), (x+side*hw*.78, y-hw*.27))
            s.dash(PINE[4], x, y+1, -side*hw*.58, 1)
            s.point(FERN[7], x-1, y+2)
        if bloom:
            for dx,dy,shade in [(-2, 4, 4), (2, 4, 4), (0, 6, 6), (5, 2, 5), (-5, 2, 5),
                                (-3, 0, 5), (3, 0, 5)]:
                s.poly(PETAL[shade], (0, 3), (-1, 6), (dx, 6+dy), (1, 6))
                s.dash(PETAL[shade+2], dx, 6+dy, round(-dx*.55), round(-dy*.5))
            s.dash(WARM[7], -1, 6, 2)
            s.point(WARM[8], 0, 7)
            s.dash(PETAL[7], -2, 4, 4)
            s.dash(PETAL[8], -1, 5, 2)
        s.dash(ripple, -20, -1, 4)
        s.dash(ripple, -8, -3, 6)
        s.dash(ripple, 12, -2, 5)
        s.dash(ripple, 17, 4, 2)
        s.finish()


def stump():
    s = Sprite("stump", 44, 29, 95)
    s.shadow(15, 4, 3)
    w = WOOD
    s.poly(w[0], (-16, 0), (-12, 4), (-9, 9), (-9, 15), (-6, 18),
           (1, 20), (8, 18), (10, 15), (9, 10), (12, 4), (16, 2), (11, 1),
           (8, 2), (10, -1), (4, -2), (-2, 0), (-7, -2), (-7, 2), (-11, 0))
    s.poly(w[2], (-13, 1), (-9, 6), (-8, 13), (-3, 16), (8, 14), (8, 9),
           (11, 5), (14, 3), (8, 3), (6, 5), (8, 0), (5, -1), (0, 2),
           (-5, 0), (-5, 4), (-9, 2))
    s.poly(w[4], (-12, 2), (-8, 7), (-8, 15), (-3, 13), (-5, 7))
    s.poly(w[4], (-5, 0), (-3, 6), (-3, 12), (1, 12), (0, 7))
    s.poly(w[3], (2, 5), (3, 13), (6, 13), (6, 7), (5, 4), (6, 1))
    s.line(w[5], (-13, 2), (-8, 6), (-8, 11))
    s.line(w[6], (-6, 1), (-4, 5), (-3, 10))
    s.line(w[4], (6, 0), (4, 3), (4, 9))
    s.line(w[4], (13, 2), (8, 5), (8, 9))
    s.line(w[1], (1, 3), (2, 8), (1, 12))
    s.line(w[5], (1, 4), (0, 6), (0, 9))
    s.oval(w[1], 0, 15, 9, 4)
    s.oval(w[5], 0, 15, 8, 4)
    s.oval(w[7], -1, 15, 7, 3)
    s.oval(w[5], -1, 15, 5, 2)
    s.oval(w[7], -1, 15, 4, 1)
    s.dash(w[4], -2, 15, 2)
    s.dash(w[8], -6, 17, 3, 1)
    s.line(w[3], (2, 12), (2, 14), (1, 15))
    s.dash(w[3], -8, 16, 4)
    moss(s, 4, 16, 5, -1, True)
    tuft(s, -10, 1, 3)
    tuft(s, 11, 2, 2)
    mushroom(s, -6, 2, 2, -1)
    s.finish()



def contact_sheet():
    groups = [
        ["oak", "aspen", "willow", "pine", "fir"],
        ["bush", "bush_flower", "bush_berry", "boulder", "boulder_small", "rune_pillar", "signpost",
         "fallen_log", "reeds"],
        ["grass", "fern", "daisies", "violets", "mushrooms", "pebbles", "lilies", "lily_pads", "stump"],
    ]
    groups = [[k for k in g if k in SHEET] for g in groups]
    groups = [g for g in groups if g]
    widths = [sum(max(50, SHEET[k].width + 3) for k in g) for g in groups]
    heights = [max(SHEET[k].height for k in g) + 11 for g in groups]
    sheet = Image.new("RGBA", (max(widths) + 6, sum(heights) + 11), "#91ae52")
    y = 0
    p = ImageDraw.Draw(sheet)
    for g, h, w in zip(groups, heights, widths):
        x = (sheet.width - w) // 2
        y += h
        for k in g:
            im = SHEET[k]
            margin = max(50, im.width + 3)
            cx, cy = x + margin // 2, y - 5
            water = k in ["lilies", "lily_pads", "reeds"]
            p.polygon([(cx - 24, cy), (cx, cy + 12), (cx + 24, cy), (cx, cy - 12)],
                      "#62b2cd" if water else "#a8ca58", "#478eaf" if water else "#869f3f")
            sheet.alpha_composite(im, (cx - im.width // 2, y - im.height))
            x += margin
    (ROOT / ".godot").mkdir(exist_ok=True)
    sheet.resize((sheet.width * 4, sheet.height * 4), Image.Resampling.NEAREST).save(ROOT / ".godot/props_sheet.png")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--preview", action="store_true", help="Also save a 4x contact sheet under .godot")
    args = ap.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    hardwood()
    river_tree()
    evergreens()
    boulders()
    pillar()
    shrubs()
    rushes()
    signpost()
    log()
    small_scatter()
    water_leaves()
    stump()
    for name, image in SHEET.items():
        save_changed(image, OUT / (name + ".png"))
    if args.preview:
        contact_sheet()


if __name__ == "__main__":
    main()
