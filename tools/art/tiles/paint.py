"""Original isometric meadow and river tiles. Python 3.10+ and Pillow.

Run paint.py --preview for contact sheets and a mixed island sample in .godot.
The exact center of each 48×24 tile, including the bank's top, is (24, 12).
To tile, advance (24,12) along world x and (-24,12) along world y.
"""

from __future__ import annotations

import argparse
from io import BytesIO
import math
from pathlib import Path
from random import Random
from PIL import Image, ImageColor, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "asset" / "grove" / "tiles"
PREVIEW = ROOT / ".godot"
PROPS = OUT.parent / "props"
TILES = {}


def palette(spec):
    return [ImageColor.getrgb("#" + value) for value in spec.split()]


MEADOW = palette("537a47 68944b 80a753 8bae59 95b75f 9dbf65 a6c569 b0cc6e c5d875 dbe68c")
BLOOM = palette("355c44 507a43 699344 98b951 bdd064 e2d65f f2da76 f9edaf fff5d7")
PATH = palette("835239 9e6540 b57a49 c38950 ca945b d49e62 dbab6b e3b977 ecc681 f4d998")
BRUSH = palette("234e42 2f6542 3c7643 48854a 549245 65a049 79af50 8bbd55 a8cc65 c3d972")
RIVER = palette("26607f 2a7290 2e849c 348fa5 3b9bad 44a6b1 52b7b9 6dcac2 92d9ce c5efdc")
ROCK = palette("394c55 556871 65777c 798987 869794 96a49c a3afa3 b4bba9 c5c7ac dbd4af")
TIMBER = palette("553338 6c4137 895136 a7623b b77541 c98748 d99750 e3ab5c eabf72 f3d18b")
EARTH = palette("352633 4d3234 663f38 794d3b 925d3f a57046 b8804d ce975b e2b769 f4cb80")
TURF = palette("263b37 324f35 416435 4e7939 639041 7fa34b 91b354 acc568 c8dc79 e1ee96")


def rect_uv(x, y):
    # One screen pixel is centered at x+.5,y+.5. In this basis, boundaries
    # fall exactly halfway between pixels and no tile can double-claim an edge.
    return x + 2*y - 23, -x + 2*y + 24


def inside(x, y, margin=0):
    u, v = rect_uv(x, y)
    return margin <= u < 48-margin and margin <= v < 48-margin


PIXELS = [(x, y, *rect_uv(x, y)) for y in range(24) for x in range(48) if inside(x, y)]
MASK = Image.new("L", (48, 24))
for px, py, _, _ in PIXELS:
    MASK.putpixel((px, py), 255)


def cap(x, lower=0, upper=9):
    return max(lower, min(upper, int(x)))


class Tile:
    def __init__(self, name, colors, seed):
        self.name, self.pal = name, colors
        self.r = Random(seed)
        self.im = Image.new("RGBA", (48, 24), colors[4])
        self.pen = ImageDraw.Draw(self.im)

    def point(self, x, y, c, pal=None):
        self.pen.point((x, y), (pal or self.pal)[c])

    def dash(self, x, y, length, c, pal=None):
        self.pen.line((x, y, x+length-1, y), (pal or self.pal)[c])

    def path(self, c, *p, pal=None):
        self.pen.line(p, (pal or self.pal)[c])

    def pick(self, margin=3, min_dist=0, occupied=None):
        for _ in range(64):
            x, y, u, v = self.r.choice(PIXELS)
            if min(u, v, 47-u, 47-v) < margin:
                continue
            if occupied is None or all(abs(x-a) + 2*abs(y-b) >= min_dist for a,b in occupied):
                return x, y
        return x, y

    def save(self):
        self.im.putalpha(MASK)
        # Keep unclaimed pixels transparent black. Godot's edge fix can pad them for minification.
        cropped = Image.new("RGBA", self.im.size)
        cropped.paste(self.im, mask=MASK)
        TILES[self.name] = cropped


def quiet_ground(s, center=5):
    # Coarse pan-shaped flecks rather than uniform noise. Reserve contrast for characters.
    r = s.r
    for x,y,u,v in PIXELS:
        tone = math.sin(x*.16 + y*.54 + r.uniform(-.25,.25))*.43
        tone += math.cos(x*.42 - y*.57)*.24 + math.sin(x*.90 + y*.91)*.12
        s.point(x, y, center+round(tone))
    for _ in range(28):
        x, y = s.pick(0)
        n = r.choice([2, 3, 3, 4, 6, 7])
        level = center + r.choice([-1, -1, 0, 1, 1])
        s.dash(x - n//2, y, n, level)
        if r.random() < .63:
            s.dash(x - n//2 + r.choice([-1, 1, 2]), y-1, max(1, n-2), level)


def sprig(s, x, y, shade=0, scale=1, pal=MEADOW):
    r = s.r
    s.dash(x-1, y+1, r.choice([2, 3]), 3+shade, pal)
    s.dash(x-1, y, 3, 2+shade, pal)
    s.point(x-2, y-1, 4+shade, pal)
    s.point(x+1, y-1, 4+shade, pal)
    s.point(x, y, 6+shade, pal)
    s.point(x-1, y-1, 7+shade, pal)
    if scale > 1:
        s.point(x, y-1, 3+shade, pal)
        s.point(x+1, y-2, 6+shade, pal)
        s.point(x+2, y-1, 7+shade, pal)
        s.point(x-2, y-2, 8+shade, pal)


def grass():
    for i in range(5):
        s = Tile(f"grass_{i}", MEADOW, 103+i*7)
        r = s.r
        quiet_ground(s)
        points = []
        for _ in range([2, 4, 3, 4, 3][i]):
            x,y = s.pick(6, 10, points)
            points.append((x,y))
            sprig(s, x, y, r.choice([0,1]), r.choice([1, 1, 2]))
        for _ in range(14):
            x, y = s.pick(1)
            c = r.choice([3, 4, 5, 7, 7, 8])
            s.dash(x, y, r.choice([1,1,1,2]), c)
            if r.random() < .4:
                s.point(x + r.choice([-2, 2]), y-1, c)
        if i == 2:
            for x,y in points[:2]:
                s.point(x, y-1, 6, BLOOM)
                s.dash(x-1, y-2, 2, 8, BLOOM)
            x,y = points[0]
            s.point(x+3, y, 7, BLOOM)
            s.point(x+3, y+1, 2)
        if i == 4:
            x,y = points[0]
            s.point(x-2, y-1, 5, BLOOM)
            s.point(x-1, y-2, 7, BLOOM)
        s.save()


def dirt():
    for i in range(3):
        s = Tile(f"dirt_{i}", PATH, 415+i)
        quiet_ground(s)
        r = s.r
        points = []
        for j in range([5, 6, 4][i]):
            x,y = s.pick(5, 8, points)
            points.append((x,y))
            w = r.choice([1, 2, 2, 3])
            s.dash(x, y, w, r.choice([2,3]))
            s.dash(x, y-1, max(1, w-1), r.choice([6,7,8]))
            if r.random() < .6:
                s.point(x-2, y, 3)
                s.point(x-2, y-1, 7)
        for j in range(15):
            x,y = s.pick()
            s.dash(x, y, r.choice([1,1,2,3]), r.choice([3,4,6,7]))
        if i == 1:
            # A shallow crack in dry river clay.
            s.path(4, (8,11),(14,13),(18,13),(21,15))
            s.path(3, (11,12),(14,13),(17,13))
            s.dash(14, 14, 4, 7)
            s.path(4, (16,13),(17,11),(19,11))
        if i == 2:
            x,y = points[1]
            sprig(s, x, y, 0, 1)
        s.save()


def scrub():
    for i in range(3):
        s = Tile(f"brush_{i}", BRUSH, 526+i*3)
        quiet_ground(s, 4)
        r = s.r
        # Work back to front in strips of varied leaf clusters.
        for y in range(-1, 26, 3):
            x = -r.randrange(4)
            while x < 49:
                w = r.randint(3,7)
                c = r.choice([3, 4, 4, 5, 5, 5, 6])
                j = y + r.choice([-1, 0, 0, 0, 1])
                s.dash(x, j+1, w+1, cap(c-2))
                s.dash(x, j, w, c)
                s.dash(x+1, j-1, max(1, w-3), c+1)
                s.point(x+1, j+1, c)
                s.point(x+2, j+1, c-1)
                if r.random() < .75:
                    s.point(x-1, j-1, c)
                    s.dash(x, j-2, r.choice([1,2]), c+1)
                if r.random() < .55:
                    s.point(x+w-2, j-1, c+2)
                    s.point(x+w-1, j, c-1)
                x += w + r.choice([-1, 0, 1, 2])
        points = []
        for j in range(12):
            x,y = s.pick(3, 6, points)
            points.append((x,y))
            sprig(s, x, y, r.choice([-1,0,0]), r.choice([1,2]), BRUSH)
        if i:
            for x,y in points[:i+1]:
                if i == 2:
                    s.dash(x-1, y-2, 2, 8, BLOOM)
                    s.point(x, y-1, 6, BLOOM)
                else:
                    s.dash(x-1, y-2, 2, 7, BLOOM)
                    s.point(x, y-1, 5, BLOOM)
        s.save()


def river():
    # A common low-contrast current lets the variants meet without visible borders.
    # Break phase in the middle so large lakes do not show repeating diagonal streaks.
    glitter = [
        [(20,6,5,5), (32,14,8,6), (16,17,6,5)],
        [(12,12,7,7), (28,5,6,6), (23,19,4,5)],
        [(8,13,4,5), (22,9,7,5), (35,10,6,6), (25,17,4,6)],
        [(16,7,5,6), (20,16,8,7), (38,12,6,5)]
    ]
    for i in range(4):
        s = Tile(f"water_{i}", RIVER, 1034+i*13)
        r = s.r
        for x,y,u,v in PIXELS:
            phase = min(1, min(u,v,47-u,47-v) / 8) * i * 1.7
            wave = .45*math.sin(math.pi*(x/12 + y/2) + phase) + .30*math.cos(math.pi*(x/8 - y/4) - phase)
            wave += .19*math.cos(math.pi*(x/6 + y/3) + phase/3)
            s.point(x,y, 4+round(wave))
        for j in range(15):
            x, y = s.pick(1)
            w = r.randint(3, 10)
            c = r.choice([2, 3, 3, 3, 4, 5, 5])
            s.dash(x-w//2, y, w, c)
            if r.random() < .68:
                s.dash(x-w//2+r.randint(-2,2), y+1, w-2, c)
        for x,y,w,c in glitter[i]:
            s.dash(x-w//2,y+1,w,3)
            s.dash(x-w//2,y,w-1,c)
            s.dash(x-w//2-1,y+(-1 if i%2 else 1),2,c-1)
            s.dash(x+w//2-1,y+(-1 if i<3 else 1),2,c if i!=3 else c-1)
            if c == 7:
                s.dash(x-2,y,3 if i==1 else 1,8)
                s.point(x+w//2+2, y, 6)
                s.point(x+w//2+3, y-1, 7 if i==1 else 6)
        s.save()


def bridge_bases():
    for axis in ("x", "y"):
        # Keep the exposed stringer only four pixels deep so water can show below it.
        im = Image.new("RGBA", (48,28))
        im.alpha_composite(TILES["bridge_"+axis])
        for x in range(48):
            y0 = 11 + min((x+1)//2, (48-x)//2)
            left = x < 24
            beam = (axis == "x") == left
            t = x if left else (47-x)
            for h in range(1,5):
                if beam:
                    k = (3,2,2,0)[h-1] + int(left and h<4)
                    if h == 2 and t in (1,2,3,8,9,10,11,17,18,19):
                        k -= 1
                    color = TIMBER[k]
                    if t in (5,6,7,20,21,22):
                        color = ROCK[(3,1,0,0)[h-1] + int(t in (5,20) and h < 4)]
                        if t in (6,21) and h == 2:
                            color = ROCK[6]
                else:
                    color = TIMBER[(2,1,1,0)[h-1] + int(left and h < 4)]
                im.putpixel((x, y0+h), color+(255,))
        TILES["bridge_base_"+axis] = im


def slab():
    for i in range(3):
        s = Tile(f"stone_{i}", ROCK, 325+i)
        r = s.r
        for x,y,u,v in PIXELS:
            a,b,c,d = u,v,47-u,47-v
            shade = 5
            if i == 1:
                if u < 26:
                    c = 25-u
                else:
                    a = u-26
                    shade = 4
            if i == 2:
                if v < 20:
                    d = 19-v
                    shade = 4
                    if u < 20:
                        c = 19-u
                    else:
                        a = u-20
                        shade = 5
                else:
                    b = v-20
            # Light from above left. A narrow dark joint below the chamfer.
            tone = shade
            if r.random() < .045:
                tone += r.choice([-1,1])
            if b < 4:
                tone = shade+1
            if a < 5:
                tone = shade+2
            if c < 3 or d < 2:
                tone = shade-1
            if a < 1 or b < 1:
                tone = 2
            if c == 0 or d == 0:
                tone = 2
            if min(a,c) + min(b,d) < 5:
                tone = 2 if r.random() < .5 else 1
            s.point(x,y,tone)
        if i == 0:
            s.path(3, (3,12), (9,12), (12,10), (17,10), (21,8))
            s.path(6, (7,13), (9,13), (13,11), (14,11))
            s.dash(16,10,3,4)
            s.path(4, (12,10),(15,12),(18,12))
            s.point(9,11,3)
            s.dash(24,6,4,6)
            s.dash(25,7,2,6)
            s.dash(29,12,3,4)
            s.point(33, 12, 6)
            s.path(3, (30,20),(32,17),(31,16),(33,15))
        if i == 1:
            s.path(3, (12,6),(12,8),(14,9))
            s.dash(18, 6, 3, 6)
            s.dash(22, 8, 3, 4)
            s.dash(15, 12, 3, 4)
            s.path(3, (32,7),(33,9),(36,10),(35,12),(39,12))
            s.dash(36,13,3,5)
            s.point(30,14,5)
        if i == 2:
            s.path(3, (16,20),(19,17),(22,16),(23,14))
            s.path(6, (20,17),(23,16),(24,14))
            s.dash(11,13,5,6)
            s.dash(27,8,2,4)
        for x,y in (([(10,6), (36,17)], [(21,12), (37,6)], [(16,7), (28,14), (39,14)])[i]):
            for j in range(5):
                a,b = x + r.randint(-2,2), y + r.randint(-1,1)
                s.dash(a, b, r.randint(1,2), r.choice([2,3,4]), BRUSH)
            s.dash(x, y-1, 2, 6, BRUSH)
            s.point(x-1,y,6,BRUSH)
        s.save()


def bridge():
    for axis in ("x","y"):
        s = Tile("bridge_" + axis, TIMBER, 76)
        for x,y,u,v in PIXELS:
            # Along one axis, transverse planks run across the other one.
            a,b = (u,v) if axis == "x" else (v,u)
            row = a//12
            k = a%12
            c = [5, 4, 5, 5][row]
            if k == 0:
                c = 1
            elif k == 1:
                c = 2
            elif k < 4:
                c += 2
            elif k >= 10:
                c -= 1
            else:
                # Fine end-to-end grain and occasional checks in old boards.
                if k in [5,8] and math.sin(b*.26+row*2+k) > .2:
                    c -= 1
                if k in [6,9] and math.cos(b*.25-row+k) > .6:
                    c += 1
                if k == 7 and b < [11,18,13,14][row]:
                    c -= 1
            if b < 8 or b >= 40:
                edge = b if b < 8 else 47-b
                c = ([1,3,7,7,6,5,3,2] if b < 8 else [1,2,4,5,6,7,7,2])[edge]
                if a in (0,47):
                    c = max(1,c-2)
                if edge in (3,4) and a % 24 in (5,6,7,8):
                    c = 4
            s.point(x,y,c)
        for a in (7,31):
            for b in (12,35):
                u,v = (a,b) if axis == "x" else (b,a)
                x = round(23.5+(u-v)/2)
                y = round((u+v-1)/4)
                s.dash(x,y,2,1)
                s.point(x,y-1,7,ROCK)
                s.point(x+1,y-1,4,ROCK)
        s.save()


def bank():
    # Each vertical column of the diamond is extruded exactly 12 pixels.
    im = Image.new("RGBA", (48, 36))
    im.alpha_composite(TILES["grass_0"])
    r = Random(188)
    for x in range(48):
        end = max((y for y in range(24) if inside(x,y)), default=11)
        right = x >= 24
        light = 0 if right else 1
        u = x%24
        turf = [2, 2, 3, 3, 2, 3, 3, 4, 3, 2, 2, 2, 3, 3, 2, 2, 3, 2, 3, 3, 4, 4, 3, 3][u]
        if right:
            turf = 2 + int(math.sin(x*1.1)>.25) + int(x in (28,36,37,41))
        for depth in range(1,13):
            if depth <= turf:
                idx = 4+light if depth == 1 else (2+light if depth == turf else 3+light)
                if r.random() < .16:
                    idx += r.choice([-1,1])
                color = TURF[idx]
            else:
                # Irregular strata, fissures and the projecting edges of sunlit blocks.
                tone = 3 + light
                if depth == turf+1:
                    tone = 1 + light
                elif depth >= 10:
                    tone -= 1
                if depth == 12:
                    tone = 1
                if (x + (depth-4)//4) % 8 in (0,1):
                    tone -= 1
                if x in (4,13,14,21,26,30,31,41) and depth in range(5,10):
                    tone += 1
                if depth in (5,7) and r.random() > .58:
                    tone += 1
                color = EARTH[cap(tone)]
            im.putpixel((x,end+depth), color+(255,))
    # Draw chips, rock faces, and roots in side-local coordinates.
    def p(x, depth, idx, pal=EARTH):
        y = 11 + min((x+1)//2, (48-x)//2) + depth
        im.putpixel((x,y), pal[idx]+(255,))
    def band(x,d,values,pal=EARTH):
        for j,c in enumerate(values):
            p(x+j,d,int(c),pal)
    band(1,5,"56655")
    band(0,6,"4555432")
    band(1,7,"43321")
    band(4,8,"2243")
    band(5,9,"35543")
    band(7,10,"4432")
    band(9,4,"6655")
    band(9,5,"655441")
    band(10,6,"5432")
    band(12,7,"2155")
    band(13,8,"365542")
    band(15,9,"4422")
    band(17,5,"54666")
    band(18,6,"45544")
    band(21,9,"543")
    band(24,6,"34543")
    band(23,7,"13321")
    band(28,5,"2445")
    band(28,6,"1343")
    band(27,8,"444321")
    band(28,9,"3322")
    band(34,5,"554")
    band(33,6,"34421")
    band(35,8,"344")
    band(35,9,"23311")
    band(39,6,"23454")
    band(40,7,"3321")
    band(42,8,"23443")
    band(43,9,"3432")
    band(44,4,"3454")
    for x, d in [(6,4),(7,5),(14,4),(20,5),(28,4),(36,5),(37,4),(45,4)]:
        for t in range(2,d+1):
            p(x,t,cap(6-t - int(x>=24),1,5),TURF)
    TILES["bank"] = im


def validate():
    assert len(PIXELS) == 576
    coverage = [0]*(48*24)
    for x,y,_,_ in PIXELS:
        coverage[y*48+x] += 1
        coverage[((y+12)%24)*48+(x+24)%48] += 1
    assert min(coverage) == max(coverage) == 1
    assert len(TILES) == 23
    for name, im in TILES.items():
        assert im.crop((0,0,48,24)).mode == "RGBA"
        for x in range(48):
            margin = round(abs(x+.5-24)/2)
            occupied = [y for y in range(im.height) if im.getpixel((x,y))[3] == 255]
            assert occupied == list(range(margin,im.height-margin)), (name,x,occupied)
        if name == "bank" or name.startswith("bridge_base_"):
            extrusion = 12 if name == "bank" else 4
            assert im.size == (48,24+extrusion)
            assert sum(a for n,a in im.getchannel("A").getcolors() if a not in (0,255)) == 0
            assert sum(n for n,a in im.getchannel("A").getcolors() if a == 255) == 576+48*extrusion
        else:
            assert im.size == (48,24)
            assert im.getchannel("A").tobytes() == MASK.tobytes()


def preview():
    groups = [
        [f"grass_{i}" for i in range(5)],
        [f"dirt_{i}" for i in range(3)],
        [f"stone_{i}" for i in range(3)],
        ["bridge_x","bridge_y"],
        [f"brush_{i}" for i in range(3)],
        [f"water_{i}" for i in range(4)],
        ["bank", "bridge_base_x", "bridge_base_y"]
    ]
    PREVIEW.mkdir(exist_ok=True)
    sheet = Image.new("RGBA", (290, 230), "#293b48")
    for j,g in enumerate(groups):
        for i,name in enumerate(g):
            sheet.alpha_composite(TILES[name], ((290-len(g)*56)//2+i*56, 4+j*31))
    sheet.resize((1160,920), Image.Resampling.NEAREST).save(PREVIEW/"tiles_sheet.png")
    strip = Image.new("RGBA", (420, 408), "#293b48")
    for j,g in enumerate(groups):
        r = Random(56+j)
        for y in range(-1 if j == 0 else 0, 5):
            for x in range(-1, 10):
                if not j == 6:
                    tile = TILES[r.choice(g)] if j != 3 else TILES[g[int(x >= 5)]]
                else:
                    tile = TILES["bank"]
                strip.alpha_composite(tile, (x*48+(y%2)*24, 60*j+12*y))
    strip.resize((strip.width*3,strip.height*3), Image.Resampling.NEAREST).save(PREVIEW/"tiles_tessellation.png")
    island_sample()


def island_sample():
    board = [
        "  gg   gg  ",
        " gggg gsbg ",
        "ggbbgggssgg",
        "gsggg ggsgg",
        "ggddd==dddg",
        "ggdg  gbggg",
        "ggdg  ggbgg",
        "gbgg   ggg ",
        " ggg   ssb ",
        "  gg    gg ",
    ]
    decor = {
        (2,0): "oak", (3,0):"bush_flower", (0,2):"bush", (0,3):"boulder",
        (0,5): "aspen", (0,6): "bush_berry", (0,7): "fir",
        (8,0): "pine", (7,0): "fir", (9,1): "boulder", (10,3): "bush",
        (8,2): "rune_pillar", (9,3): "boulder_small",
        (1,3): "mushrooms", (1,5):"signpost", (2,8): "fallen_log",
        (2,9): "grass", (1,8):"daisies", (7,8): "boulder_small",
        (9,7): "stump", (9,9):"bush_flower", (10,6): "willow",
        (7,4):"pebbles", (7,6):"violets", (8,5):"grass",
        (5,5): "reeds", (5,8):"lilies", (4,7):"lily_pads",
        (-1,4):"lilies", (10,8):"reeds", (4,9):"reeds",
        (6,1): "reeds", (2,1): "bush_berry", (4,3): "fern"
    }
    r = Random(188)
    im = Image.new("RGBA", (640, 360), "#f0139b")
    def world(x,y):
        return (308+(x-y)*24, 66+(x+y)*12)
    for i in range(-2, 31):
        for j in range(-1, 15):
            im.alpha_composite(TILES["water_"+str(r.randrange(4))], (j*48+((i+1)%2)*24-4, i*12+3))
    queue = []
    for y,row in enumerate(board):
        for x,sym in enumerate(row):
            if sym == " ":
                continue
            u,v = world(x,y)
            kind = {"g":"grass", "b":"brush", "s":"stone", "d":"dirt", "=":"bridge"}[sym]
            variant = str(r.randrange(5 if sym == "g" else 3)) if sym != "=" else "x"
            queue.append((v,u,kind+"_"+variant))
    for v,u,name in sorted(queue):
        base = "bridge_base_"+name[-1] if name.startswith("bridge") else "bank"
        im.alpha_composite(TILES[base], (u-24, v-12))
        im.alpha_composite(TILES[name], (u-24, v-12))
    for (x,y),name in sorted(decor.items(), key=lambda entry: sum(entry[0])):
        u,v = world(x,y)
        file = PROPS/(name+".png")
        if file.exists():
            prop = Image.open(file).convert("RGBA")
            water = name in ("reeds","lilies","lily_pads")
            im.alpha_composite(prop, (u-prop.width//2, v-prop.height+5+int(water)*9))
    assert not any(c == (240,19,155,255) for _, c in im.getcolors(640*360))
    im.resize((1280,720), Image.Resampling.NEAREST).save(PREVIEW/"tiles_island.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", action="store_true")
    options = parser.parse_args()
    grass()
    dirt()
    slab()
    bridge()
    bridge_bases()
    scrub()
    river()
    bank()
    validate()
    OUT.mkdir(parents=True, exist_ok=True)
    for name, image in TILES.items():
        stream = BytesIO()
        image.save(stream, format="PNG", optimize=True)
        path = OUT/(name+".png")
        if not path.exists() or path.read_bytes() != stream.getvalue():
            path.write_bytes(stream.getvalue())
    if options.preview:
        preview()
    print(f"{len(TILES)} ground tiles. Exact one-pixel coverage across every isometric junction.")


if __name__ == "__main__":
    main()
