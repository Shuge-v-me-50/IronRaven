"""Original Iron Rook camp sprites for a 48x24 isometric grid.

Run with --preview to see the contact sheet. Requires Pillow; the shared primitives
and plant palette are imported from paint.py beside this file.
"""
from __future__ import annotations

import argparse
import math
import sys
from PIL import Image, ImageDraw

sys.dont_write_bytecode = True
from paint import (Sprite, OUT, ROOT, SHEET, palette, clamp, STONE, WOOD, WARM,
                   moss, pebble, tuft, save_changed)

BRASS = palette("352234 55323a 774539 9e5c37 bf7636 d99643 ebb654 f5ce70 fbe391 fff6cc")
CANVAS = palette("291f2f 4e3639 6d4440 93644a b38759 cda86c ddbd80 e9d294 f6e3ae fff4cc")
BLUE = palette("10192b 15273c 143854 164961 185b70 206e80 308694 55a3a4 7fc2b7 c1ebcd")
RED = palette("24192b 411930 611d30 802130 9e2832 bb3030 d74a36 ed6340 f79352 fed381")
YELLOW = palette("311e2c 543033 80412c a95d24 c67a20 df9421 ebae32 fac947 fcdd6a fff1a8")
STEEL = palette("121a2a 1f2a3e 343f50 455466 596e7b 748d96 98a7a5 b7beb2 d5d6bd f5e7c9")
FIRE = palette("751127 9d1c20 c63316 ec511e f2761d ff9628 ffb936 ffd954 ffeb88 fffbc3")
SLATE = palette("151928 212437 2a3145 39485a 475f74 5a7887 769396 92a9a0 b1bdab d3d2ac")

# Tiny hand-embroidered designs. Each row is a single native-size stitch.
RAVEN = (
    "............x.",
    "..........xx..",
    "........xxx.xx",
    ".......xxxxxx.",
    "..xxx.xxxx..xx",
    ".xx.x.xxxxxxx.",
    "xxxxxxxxxx....",
    "..xxxxxx..xx..",
    "...xxxxxxx....",
    "....xxxxxxx...",
    "......xx.xxx..",
    ".....x..x..xx.",
    "....xx..xx....",
    "..............",
)
CROWN = (
    "......x......",
    ".....xxx.....",
    "......x......",
    "x.....x.....x",
    "xx...xxx...xx",
    ".xx.xx.xx.xx.",
    ".xxxxxxxxxxx.",
    "..xxxxxxxxx..",
    "..xx..x..xx..",
    "..xxxxxxxxx..",
    ".............",
    "...xxxxxxx...",
    "......x......",
)
STAR = (
    "......x......",
    ".....xxx.....",
    "....xx.xx....",
    "...xx.x.xx...",
    "..xx..x..xx..",
    ".xx..xxx..xx.",
    "xx.xxxxxxx.xx",
    ".xx..xxx..xx.",
    "..xx..x..xx..",
    "...xx.x.xx...",
    "....xx.xx....",
    ".....xxx.....",
    "......x......",
)


def spear_tip(s, x, y, metal=STEEL):
    s.poly(metal[0], (x,y+6), (x-2,y+1), (x,y-1), (x+2,y+1))
    s.line(metal[6], (x,y+5), (x-1,y+1), (x,y))
    s.dash(metal[4], x, y+3, 1, -2)
    s.dash(metal[9], x, y+5, -1, -3)
    s.point(metal[8], x, y+1)


def standard(s, kind, pole_top, frame=None):
    s.shadow(9, 3, 2)
    w = WOOD
    s.poly(w[0], (-2, 0), (-2,pole_top-2), (0,pole_top+1), (2,pole_top-2), (2,1), (0,-1))
    s.line(w[3], (1, 1), (1, pole_top-1))
    s.line(w[5], (0, 1), (0, pole_top))
    s.line(w[6], (-1, 3), (-1, pole_top-2))
    for h in (6,19,25,34):
        s.dash(w[4], -1,h,1,3)
    for h in (4, 9, pole_top-2, pole_top-20):
        s.dash(STEEL[0],-2,h,4,0)
        s.dash(STEEL[4],-2,h+1,4)
        s.dash(STEEL[7],-1,h+1,1)
    s.oval(STEEL[1], 0,1,3,2)
    s.dash(STEEL[5], -2,2,3)
    s.dash(STEEL[3], -1,0,3)
    pebble(s, -3,0,1)
    pebble(s, 4,0,1)
    tuft(s, -6,0,1, light=0)
    tuft(s, 6,1,1, light=-1)
    spear_tip(s, 0, pole_top, BRASS if kind != "red" else STEEL)
    s.dash(BRASS[3], -2, pole_top-1, 4)
    s.dash(BRASS[7], -1, pole_top-1, 1)
    # Matching knot and wind-tossed ties.
    silk = {"blue":BLUE, "red":RED, "goal":YELLOW}[kind]
    s.poly(silk[1], (-1,pole_top-3), (-4,pole_top-4), (-6,pole_top-7),
           (-10,pole_top-8), (-7,pole_top-9), (-5,pole_top-9), (-3,pole_top-6), (-1,pole_top-5))
    s.line(silk[6], (-2,pole_top-3), (-5,pole_top-5), (-6,pole_top-7), (-9,pole_top-8))
    s.dash(silk[4], -2,pole_top-4, -3,-6)
    # Quilt each strip with a different lightness through the folds.
    pole = pole_top-3
    stripe = [3,4,5,6,7,7,7,6,6,5,5,5,5,5,5,4,4,3,3,3,4,5,6,6,5]
    wave =   [0,0,1,1,1,1,1,1,1,1,0,0,0,-1,-1,-1,-2,-2,-2,-2,-2,-1,-1,0,0]
    if frame is not None:
        phase = frame*math.tau/8
        for col in range(25):
            # Tension at the pole pins the first stitch. A slower secondary
            # wave carries the fold along the flag while the tip whips higher.
            t = col/24
            a = col*.27 - phase
            wave[col] = round((.5+1.8*t)*math.sin(a) + t*.5*math.sin(a*2.0))
            stripe[col] = clamp(round(5.0 + 1.6*math.sin(a+.65) + .35*math.sin(a*2.0)),3,7)
    def location(col, row):
        y = pole + wave[col] - row
        x = col+1
        return x,y
    for col in range(25):
        for row in range(22):
            if kind == "blue":
                width = 25-max(0,7-abs(row-10))
            elif kind == "red":
                width = 25 - round(2.5*(1-math.cos(row*.63)))
            else:
                width = 25 - int(abs(row-10)*.40)
            if col >= width:
                continue
            x,y = location(col,row)
            brightness = stripe[col] - int(row>=13) - int(row>=19)
            if kind == "blue":
                brightness -= 1
            if kind == "goal":
                brightness += 1
            if (row in [6,7] and col < 5) or (row in [14,15] and col < 5):
                brightness -= 1
            if row == 0 or row == 21 or col == width-1:
                color = silk[1]
            elif row in [1, 19] and col < width-2:
                color = (BRASS if kind != "goal" else BLUE)[clamp(brightness+1)]
            elif col == 1:
                color = silk[clamp(brightness-2)]
            elif row == 20:
                color = silk[clamp(brightness-1)]
            else:
                color = silk[clamp(brightness)]
            s.point(color,x,y)
    # The leading stitch follows the pole instead of the cloth.
    s.line(silk[1], (1,pole), (1,pole-22))
    s.dash(BRASS[6], -2, pole, 4)
    s.dash(BRASS[6], -2, pole-21, 4)
    s.point(BRASS[9], -1,pole)
    s.point(BRASS[9], -1,pole-21)
    glyph = {"blue":RAVEN, "red":CROWN, "goal":STAR}[kind]
    for y, row in enumerate(glyph):
        for x, stitch in enumerate(row):
            if stitch == ".":
                continue
            if frame is None:
                a,b = x+4, pole-y-3 - int(x >= 9)
            else:
                a,b = x+4, pole-y-4 + round(.65*wave[x+3])
            if kind == "goal":
                ink = BLUE[1 if y>6 else 2]
            else:
                c = 8 - int(y>6) - int(y>10) - int(x>=10)
                if kind == "red":
                    c += 1
                ink = BRASS[clamp(c)]
            s.point(ink, a, b)
    s.finish()


def flags():
    for index, kind in enumerate(("blue","red","goal")):
        standard(Sprite("banner_"+kind, 60, 61, 358+index), kind, [46,45,48][index])


def miniature_pennant(s,x,y,colors=BLUE):
    # A three-pixel ribbon attached to a roof spire.
    s.poly(colors[1], (x,y), (x+6,y+2), (x+11,y+1), (x+17,y+1),
           (x+11,y-2), (x+7,y-2), (x+1,y-4))
    s.poly(colors[4], (x+1,y), (x+6,y+1), (x+11,y), (x+14,y+1),
           (x+11,y-1), (x+7,y-1), (x+1,y-3))
    s.line(colors[7], (x+2,y), (x+6,y+1),(x+9,y+1))
    s.dash(BRASS[6], x+2, y-2, 3,1)


def guy(s, a, b):
    x,y = b
    s.line(WOOD[0], a, b)
    s.line(CANVAS[5], (a[0],a[1]+1), (x,y+1))
    s.line(WOOD[0], (x,y+3), (x,y-2), w=3)
    s.dash(WOOD[5], x,y+3,0,-4)
    s.dash(WOOD[7], x-1,y+3,1)
    s.dash(CANVAS[7],x-1,y+1,2)


def lantern(s,x,y):
    s.oval(STEEL[1], x,y+5,1,2)
    s.poly(STEEL[0], (x-3,y+2), (x,y+5), (x+3,y+2), (x+2,y-3), (x-2,y-3))
    s.dash(BRASS[6], x-1,y+3,2)
    s.oval(WARM[5], x,y,1,2)
    s.dash(WARM[7], x-1,y+1,2)
    s.dash(WARM[8], x,y+1,0,-2)
    s.dash(STEEL[4], x-2,y-2,2)


def tent():
    s = Sprite("camp_tent", 88, 68, 41)
    c,b,w = CANVAS,BLUE,WOOD
    # Contact shadow and low stakes.
    s.poly((14,28,47,76), (-36,11), (0,-4), (40,10), (3,29))
    s.poly((14,28,47,119), (-32,11), (0,-3), (34,10), (1,26))
    s.poly((14,28,47,156), (-30,11), (0,-2), (32,11), (1,25))
    guy(s, (14,48), (37,17))
    guy(s, (-14,33), (-37,13))
    s.line(w[0], (14,49), (14,59), w=3)
    s.line(w[6], (13,50), (13,58))
    miniature_pennant(s,15,57)
    s.point(BRASS[7],14,60)
    # Broad roof and darker, reinforced straight skirting.
    s.poly(w[0], (-30,11), (-14,36), (15,50), (31,18), (32,11), (1,-3))
    s.poly(c[2], (-14,35), (15,49), (30,18), (31,12), (1,-2))
    s.poly(c[5], (-13,35), (14,49), (29,19), (2,6))
    s.poly(c[6], (-12,35), (13,48), (16,39), (23,26), (3,11), (0,9))
    s.poly(c[7], (-11,35), (14,48), (15,44), (3,36), (-9,31))
    s.line(c[8], (-12,35), (14,48))
    # Folds, broad navy reinforcement bands, and eyelets.
    s.poly(c[4], (-6,34), (5,14), (6,10), (1,8))
    s.poly(c[6], (2,41), (8,28), (13,17), (18,16), (16,21))
    s.poly(c[4], (9,45), (11,37), (15,28), (23,18), (25,20))
    s.poly(c[7], (-6,38), (-3,39), (-1,30), (3,22))
    s.poly(c[4], (26,18), (28,21), (30,17), (30,13), (26,12))
    s.line(c[7], (2,42), (7,28), (12,19), (15,16))
    s.line(c[4], (0,41), (5,29), (10,20), (14,15))
    s.line(c[7], (10,44), (13,35), (21,23))
    s.line(c[7], (-9,33), (-3,20), (3,11))
    s.poly(b[2], (-15,35), (-11,37), (-8,29), (-2,16), (6,8), (5,2), (1,0))
    s.poly(b[4], (-13,35), (-11,36), (-8,27), (-2,14), (5,7), (3,5))
    s.line(b[6], (-12,36), (-8,26), (-1,13), (4,7))
    s.line(BRASS[6], (-10,36), (-7,28), (0,15), (6,9))
    s.poly(b[2], (11,47), (15,49), (20,36), (30,19), (31,13), (28,12),
           (26,19), (18,31))
    s.line(b[5], (13,47), (19,32), (28,19))
    s.line(BRASS[6], (11,46), (17,31), (25,19))
    s.poly(b[1], (1,6), (30,20), (31,12), (1,-2))
    s.poly(b[3], (2,5), (29,18), (30,13), (2,0))
    s.line(b[5], (2,5), (29,18))
    s.line(BRASS[6], (2,2), (29,15))
    for i in [4,10,16,22,28]:
        y = 4+i//2
        s.dash(b[1],i,y,0,-5)
        s.point(BRASS[7],i,y)
    # Dark open gable, tied-back flaps, and the main post.
    s.poly(c[1], (-29,11), (-14,35), (-7,16), (1,-1))
    s.poly(c[0], (-24,9), (-14,28), (-5,2))
    s.poly(c[7], (-30,12), (-14,34), (-17,24), (-22,12), (-23,8))
    s.poly(c[8], (-29,13), (-15,33), (-18,25), (-22,19))
    s.poly(c[4], (-29,11), (-20,22), (-22,15), (-23,8))
    s.poly(c[7], (-26,12), (-20,21), (-22,13), (-22,9))
    s.line(c[9], (-28,15), (-15,34))
    s.line(c[5], (-27,12), (-20,21))
    s.line(b[3], (-30,11), (-23,8), w=3)
    s.line(BRASS[6], (-30,12), (-23,9))
    s.poly(c[6], (-14,33), (-7,18), (1,-1), (-8,3), (-11,17))
    s.poly(c[8], (-13,31), (-8,18), (-8,11), (-10,14))
    s.poly(c[4], (-8,13), (-4,9), (-1,0), (-7,3))
    s.poly(c[7], (-7,11), (-6,8), (-5,2), (-7,3))
    s.line(c[9], (-14,34), (-8,17), (0,2))
    s.line(b[2], (-8,2), (0,-1), w=3)
    s.line(BRASS[6], (-8,3), (-1,0))
    s.line(w[0], (-14,36), (-14,3), w=3)
    s.line(w[5], (-14,36), (-14,6))
    s.line(w[7], (-15,36), (-15,22))
    s.dash(w[3], -16,6,4)
    s.dash(BRASS[6], -15,35,3)
    s.line(b[3], (-20,19), (-23,17), w=2)
    s.line(b[3], (-11,15), (-6,13), w=2)
    s.line(BRASS[6], (-11,15), (-6,13))
    # Hanging lantern, ropes, and a rolled blanket.
    s.line(w[0], (-16,27), (-11,25), w=2)
    s.dash(w[6], -16,28,5,-2)
    s.dash(w[1], -11,25, 0,-4)
    lantern(s,-11,16)
    guy(s, (3,9), (9,0))
    guy(s, (29,20), (36,8))
    s.oval(b[0], -21,4,6,3)
    s.oval(b[4], -22,5,5,2)
    s.dash(b[5], -25,6,5)
    s.oval(b[1], -18,4,2,2)
    s.dash(b[5], -19,5,2,-1)
    s.dash(CANVAS[5],-23,6,1,-4)
    tuft(s, -31,10, 2)
    tuft(s, 30,10, 2)
    tuft(s, 4,-1, 1)
    s.finish()


def beam(s, a, b, width=4, value=4, pal=WOOD):
    """Rough, light-catching timbers and iron braces. Width is in source pixels."""
    x0,y0 = a
    x1,y1 = b
    s.line(pal[0], a, b, w=width+1)
    s.line(pal[max(1,value-1)], a, b, w=width-1)
    if abs(y1-y0) >= abs(x1-x0):
        dx,dy = -1,0
    else:
        dx,dy = 0,1
    if width >= 3:
        s.line(pal[value], (x0+dx,y0+dy), (x1+dx,y1+dy))
        p = ((2*x0+x1)//3+dx, (2*y0+y1)//3+dy)
        s.line(pal[value+1], (x0+dx,y0+dy), p)
    else:
        s.line(pal[value], a, b)


def fasten(s,x,y):
    s.dash(STEEL[1], x,y,1)
    s.point(STEEL[7], x,y+1)


def roof(s):
    # Blue-slate hipped roof. Every row follows the pyramid's projected slopes.
    p = SLATE
    s.poly(p[0], (-27,65), (0,87), (27,65), (27,63), (0,50), (-27,63))
    for sign in (1,-1):
        light = 2 * int(sign==-1)
        def uv(t,q):
            return (sign*27*t*q, 87-(35-13*q)*t)
        for row in (5,4,3,2,1):
            t = row/5
            top = (row-1)/5
            count = max(1, round(t*6))
            for i in range(count):
                l,r = i/count, (i+1)/count
                shade = min(7, light+2+s.rng.choice([0,0,1,1,1]) + int(row<=2))
                s.poly(p[shade],uv(top,l),uv(top,r),uv(t,r),uv(t,l))
                s.line(p[shade-2],uv(t,l),uv(t,r))
                s.line(p[shade-1],uv(top,l),uv(t,l))
                if row > 1:
                    s.line(p[shade+1],uv(t-.04,l+.05),uv(t-.04,r))
        s.line(p[1],(0,52),(sign*27,65),w=2)
        s.line(WOOD[4+int(sign==-1)],(0,51),(sign*27,64))
        s.line(p[1],(0,87),(sign*27,65))
        s.line(p[5+light], (0,86),(sign*25,65))
    s.line(p[1],(0,86),(0,52),w=3)
    s.line(p[7],(-1,86),(-1,53))
    s.dash(BRASS[4], 0,53,0,4)
    s.dash(BRASS[7], -1,53,0,4)
    s.oval(BRASS[1],0,87,3,2)
    s.oval(BRASS[6],0,88,2,1)
    s.point(BRASS[8],-1,89)
    s.line(WOOD[1],(0,88),(0,99),w=2)
    s.line(BRASS[5],(0,90),(0,99))
    miniature_pennant(s,1,98,BLUE)
    s.point(BRASS[8],0,100)


def tower():
    s = Sprite("watchtower", 68, 108, 209)
    b,c,w = STEEL, CANVAS, WOOD
    s.poly((18,29,46,69), (-24,9), (0,19),(26,9),(4,-4),(-4,-4))
    s.poly((18,29,46,95), (-20,8), (1,17), (22,8), (1,-2))
    # Back brace is dimmer so the silhouettes of the nearer cross-beams remain clean.
    beam(s,(0,17),(0,50),4,2)
    beam(s,(-17,15),(0,36),3,2)
    beam(s,(17,15),(0,36),3,2)
    beam(s,(-17,11),(0,19),3,2)
    beam(s,(17,11),(0,19),3,2)
    for sign in (-1,1):
        shade = int(sign < 0)
        x = 18*sign
        s.oval(b[1],x,9,4,2)
        s.dash(b[4+shade],x-2,10,4)
        beam(s,(x,10),(16*sign,42),5,3+shade)
        beam(s,(x,12),(0,31),3,3+shade)
        beam(s,(x,38),(0,6),3,4+shade)
        beam(s,(x,14),(0,5),4,3+shade)
        beam(s,(17*sign,34),(0,25),3,3+shade)
        for y in (14,34,38):
            fasten(s,x-sign*(y>20),y)
        fasten(s,8*sign,21)
    beam(s,(0,1),(0,38),6,5)
    s.oval(b[1],0,1,4,2)
    s.dash(b[5],-3,2,4)
    s.dash(w[6],-2,10,0,6)
    for y in (5,23,29):
        s.dash(b[0],-3,y,6)
        s.dash(b[3],-3,y+1,6)
        fasten(s,-1,y)
    # Plank gallery, recessed lookout with a lit lamp and open timber shutters.
    s.poly(w[0],(-23,46),(0,56),(23,46),(0,33))
    s.poly(w[2],(-22,46),(0,54),(22,46),(0,35))
    s.poly(SLATE[0],(-18,48),(0,61),(17,48),(0,38))
    s.poly(SLATE[1],(-16,48),(0,57),(0,40))
    for x in (-17,-10,0,10,17):
        beam(s,(x,36+abs(x)//2),(x,55+abs(x)//2),4,3+int(x<=0))
    lantern(s,8,50)
    # Plank cladding follows both faces of the raised platform.
    for sign in (-1,1):
        light = int(sign < 0)
        for i in range(5):
            a = sign * (i*4)
            b0 = sign * ((i+1)*4)
            y = 36+2*i
            tone = 3+light+s.rng.randint(0,1)
            s.poly(w[1],(a,y),(b0,y+2),(b0,y+12),(a,y+10))
            s.poly(w[tone],(a+sign,y+1),(b0-sign,y+2),(b0-sign,y+11),(a+sign,y+10))
            s.dash(w[tone+1],a+sign,y+3,0,5)
            s.dash(w[tone-1],a+2*sign,y+4,0,3)
        beam(s,(0,33),(22*sign,44),4,4+light)
        beam(s,(0,45),(21*sign,56),3,4+light)
        beam(s,(20*sign,42),(20*sign,59),4,3+light)
        fasten(s,20*sign,44)
        fasten(s,20*sign,55)
        fasten(s,9*sign,38)
        # Braces below the cantilever.
        beam(s,(12*sign,31),(21*sign,44),3,3+light)
    beam(s,(0,32),(0,55),5,5)
    fasten(s,-1,34)
    fasten(s,-1,45)
    roof(s)
    # Rope-lashed ladder on the left.
    for i in range(8):
        x = -16+i*.55
        y = 8+i*4
        beam(s,(x-3,y+2),(x+4,y-1),2,6)
    for x0,y0 in [(-19,8),(-12,4)]:
        beam(s,(x0,y0),(x0+5,y0+35),2,5)
    for x,y in [(-14,42),(-7,39)]:
        s.dash(CANVAS[7],x-1,y,2)
        s.dash(CANVAS[5],x-1,y-1,2)
    # A narrow heraldic pennant on the shadow face.
    s.poly(BLUE[1], (4,45),(13,49),(13,34),(8,27),(4,31))
    s.poly(BLUE[4], (5,45),(12,48),(12,35),(8,29),(5,32))
    s.line(BRASS[6], (5,33),(8,30),(12,35))
    s.line(BRASS[8], (8,43),(6,39),(8,36),(10,41),(8,43))
    s.dash(BRASS[7],8,38,0,-5)
    tuft(s,-18,7,3)
    tuft(s,17,8,2)
    tuft(s,5,1,2,light=-1)
    s.finish()


def iso_block(s,x,y,u,v,h,pal=STONE,shade=0):
    """A block's lower front corner is (x,y); u recedes left and v right."""
    p = pal
    a,b,c = (x-u, y+u//2), (x,y), (x+v,y+v//2)
    d = (x-u+v,y+(u+v)//2)
    ah,bh,ch,dh = [(j,k+h) for j,k in (a,b,c,d)]
    s.poly(p[0],a,b,c,ch,dh,ah)
    s.poly(p[clamp(3+shade)],a,b,bh,ah)
    s.poly(p[clamp(2+shade)],b,c,ch,bh)
    s.poly(p[clamp(5+shade)],ah,bh,ch,dh)
    s.line(p[1],a,b,c)
    s.line(p[clamp(4+shade)], (x-1,y+1),(x-1,y+h-1))
    s.line(p[clamp(6+shade)],ah,bh)
    s.line(p[clamp(4+shade)],bh,ch)
    s.line(p[clamp(6+shade)],ah,dh)


def ancient_walls():
    for axis in ("x","y"):
        s = Sprite("wall" if axis=="x" else "wall_y", 50, 54, 75)
        sign = -1 if axis=="x" else 1
        origin = -6*sign
        def block(start, length, breadth, y, h, shade):
            x0,y0 = origin+sign*start, y + start//2
            u,v = (length,breadth) if sign<0 else (breadth,length)
            iso_block(s,x0,y0,u,v,h,STONE,shade)
        # A staggered ashlar wall with a narrow coping.
        s.poly((17,31,47,106), (-22,8),(0,17),(22,5), (origin+2,-4),(origin-2,-4))
        block(0,24,12,-2,4,0)
        for j, widths in enumerate(([8,10,6],[14,10],[6,10,8])):
            start=0
            for length in widths:
                y = 2+5*j
                block(start,length,12,y,5,(start+j)%2)
                x0 = origin+sign*start
                y0 = y+start//2
                if start > 0:
                    s.line(STONE[1],(x0,y0),(x0,y0+4))
                    s.dash(STONE[4],x0+sign,y0+2,0,2)
                s.dash(STONE[3],x0+sign*3,y0+4,sign*2,1)
                s.dash(STONE[2],x0+sign*2,y0+2,sign,1)
                start += length
        block(0,24,12,17,3,1)
        block(0,8,12,20,7,0)
        block(16,8,12,20,7,0)
        block(0,8,12,27,1,1)
        block(16,8,12,27,1,1)
        for x,y in ((7,4),(4,8),(8,14)):
            sx = origin-sign*x
            sy = y+x//2
            s.line(STONE[1],(sx,sy-1),(sx,sy+2))
            s.dash(STONE[4],sx-sign,sy+1,0,1)
        for x,y in ((7,12),(5,4),(8,23),(2,12),(9,9)):
            sx = origin-sign*x
            sy = y+x//2
            s.dash(STONE[3],sx,sy,-sign*2,1)
        s.line(STONE[4],(origin,31),(origin-sign*3,33),(origin-sign*4,33))
        s.line(STONE[6],(origin+sign*19,41),(origin+sign*17,40),(origin+sign*16,41))
        a = origin+sign*9
        s.line(STONE[1],(a,20),(a+sign,18),(a,16),(a+2*sign,14),(a+2*sign,12))
        s.dash(STONE[5],a-sign,18,sign,2)
        s.dash(STONE[4],a+sign,12,0,3)
        moss(s, origin+sign*19-2, 39, 5, -1, True)
        moss(s, origin+sign*7-1, 24, 5, -2)
        moss(s, origin-2, 17, 4, -1, True)
        tuft(s, origin+sign*18, 7, 3)
        tuft(s, origin+sign*8, 1, 2, light=-1)
        tuft(s, origin-sign*8, 1, 3, light=-1)
        pebble(s, origin-sign*4, 0, 1)
        s.finish()



def box(s, x, y, size=10):
    w = WOOD
    h = size
    iso_block(s,x,y,size,size,h,w,0)
    for side in (-1,1):
        def f(u,z):
            return x+side*u, y+u//2+z
        shade = int(side==-1)
        for j in range(2,size,3):
            s.line(w[2],f(j,1),f(j,h-1))
            s.line(w[3+shade],f(j+1,1),f(j+1,h-1))
        s.line(w[2],f(0,2),f(size,2))
        s.line(w[4+shade],f(0,1),f(size,1))
        s.line(w[4+shade],f(0,h-1),f(size,h-1))
        s.line(w[6+shade],f(0,h),f(size,h))
        s.line(w[1],f(1,2),f(size-1,h-1),w=3)
        s.line(w[4+shade],f(1,2),f(size-1,h-1),w=2)
        s.line(w[5+shade],f(1,3),f(size-1,h))
        s.line(w[2],f(size,0),f(size,h))
        s.line(w[5+shade],f(size-1,1),f(size-1,h-1))
        for j in (1,h-1):
            fasten(s,*f(size-1,j))
    for j in range(3,size,3):
        s.line(w[3],(x-j,y+h+j//2),(x-j+size,y+h+size//2+j//2))
        s.line(w[6],(x-j+1,y+h+j//2),(x-j+size,y+h+size//2+j//2-1))
    s.line(w[2],(x,y),(x,y+h))
    s.line(w[5],(x-1,y+1),(x-1,y+h-1))
    s.dash(STEEL[1],x-1,y+1,2)
    s.dash(STEEL[1],x-1,y+h-1,2)
    fasten(s,x,y+h-1)
    s.line(w[7],(x-size,y+h+size//2),(x,y+h),(x+size,y+h+size//2))


def supply_crates():
    s = Sprite("crate", 54, 46, 128)
    s.shadow(19,4,4)
    box(s,-8,4,11)
    box(s,10,3,10)
    box(s,-4,13,10)
    box(s,-1,-2,9)
    tuft(s,-17,1,2)
    tuft(s,16,1,1,light=-1)
    s.finish()


def coopered_barrel(s, x=0, y=0):
    w = WOOD
    # Lower and upper hoops both follow the projected elliptic top.
    s.oval(w[0],x,y+2,7,3)
    s.poly(w[0],(x-7,y+2),(x-8,y+8),(x-7,y+17),(x+7,y+17),(x+8,y+8),(x+7,y+2))
    s.oval(w[0],x,y+17,7,3)
    for i in range(-7,8):
        curve = round((1-(i/8)**2)**.5*3)
        dx = 1 if i<0 else -1 if i>0 else 0
        c = [3,4,5,6,4,5,5,4,3,4,3,2,3,2,1][i+7]
        s.line(w[c],(x+i+dx,y+3-curve),(x+i,y+10),(x+i+dx,y+17-curve))
    s.dash(w[6],x-5,y+8,0,4)
    s.dash(w[2],x-1,y+6,0,5)
    s.dash(w[3],x-3,y+4,0,4)
    for height in [5,14]:
        for i in range(-8,9):
            curve = round((1-(i/8)**2)**.5*3)
            shade = [2,3,4,5,6,5,4,4,3,3,4,3,3,2,2,2,1][i+8]
            s.point(STEEL[0],x+i,y+height-curve-1)
            s.point(STEEL[shade-1],x+i,y+height-curve)
            s.point(STEEL[shade],x+i,y+height+1-curve)
        fasten(s,x-2,y+height-3)
    s.oval(w[1],x,y+17,7,3)
    s.oval(w[5],x,y+17,6,2)
    s.dash(w[6],x-3,y+18,5)
    s.line(w[3],(x-4,y+16),(x+1,y+19))
    s.dash(w[3],x+1,y+15,4,2)
    s.dash(w[7],x-5,y+17,3,1)
    s.oval(w[2],x+2,y+18,1,1)
    s.point(w[7],x+1,y+18)
    s.line(w[6],(x-7,y+17),(x-5,y+19),(x-1,y+20))


def barrel():
    s = Sprite("barrel", 34, 28, 85)
    s.shadow(11,3,2)
    coopered_barrel(s)
    tuft(s,-9,1,2)
    s.finish()


def wheel(s,x,y,shade=0):
    w = WOOD
    # An open spoked wheel, with the visible rim displaced one pixel from the iron tyre.
    for j in range(4):
        t = math.pi*j/4
        a,b = round(6*math.cos(t)), round(8*math.sin(t)+2*math.cos(t))
        s.line(w[1], (x-a,y-b), (x+a,y+b), w=2)
        s.line(w[4+shade],(x-a,y-b),(x+a,y+b))
    for dx,dy,color,weight in [(0,0,w[0],4),(0,0,STEEL[3],2),(-1,0,w[3+shade],2),(-1,1,w[5+shade],1)]:
        ring = [(x+dx+6*math.cos(i*math.tau/24), y+dy+8*math.sin(i*math.tau/24)+2*math.cos(i*math.tau/24)) for i in range(25)]
        s.line(color,*ring,w=weight)
    s.oval(STEEL[0],x,y,3,3)
    s.oval(w[3],x,y,2,2)
    s.oval(w[5+shade],x,y+1,2,1)
    s.point(STEEL[8],x,y+1)
    s.point(STEEL[2],x,y)


def handcart():
    s = Sprite("cart", 60, 46, 118)
    w,c,b = WOOD,CANVAS,BLUE
    s.poly((17,31,47,90), (-20,7),(0,16),(23,6),(8,-3),(-5,-2))
    s.oval((17,31,47,124),9,0,9,3)
    wheel(s,-7,16,-1)
    beam(s,(-23,8),(8,23),3,5)
    beam(s,(-10,0),(19,15),3,5)
    beam(s,(-10,11),(-11,4),3,4)
    s.poly(w[1],(-15,16),(-15,22),(4,31),(20,24),(20,15),(-1,8))
    s.poly(w[3],(-15,20),(4,29),(17,23),(-1,14))
    s.line(w[6], (-15,22),(4,31),(20,24))
    # Rolled cloth and sacks of grain.
    s.poly(c[1],(-9,18),(-7,27),(-4,30),(1,29),(3,24),(2,18))
    s.oval(c[5],-4,23,5,6)
    s.oval(c[7],-5,24,3,4)
    s.dash(c[3],-5,29,5)
    s.dash(c[5],-4,30,3,1)
    s.oval(c[2],5,27,6,6)
    s.oval(c[5],4,27,5,5)
    s.oval(c[6],3,28,4,3)
    s.dash(c[4],5,32,3)
    s.dash(c[7],4,33,2,1)
    s.poly(b[1],(-6,20),(11,28),(15,23),(-4,14))
    s.line(b[4],(-5,18),(12,26),w=5)
    s.line(b[6],(-5,20),(12,28))
    s.dash(c[6],3,24,2,-4)
    s.dash(c[6],9,26,2,-3)
    s.oval(b[1],-5,18,3,3)
    s.oval(b[4],-5,18,2,2)
    s.dash(b[1],-6,18,1)
    # Battened sides with rivets.
    for sign, span in ((-1,14),(1,20)):
        shade = int(sign==-1)
        for j in range(3):
            y = 9+j*3
            s.line(w[1],(-1,y),(-1+sign*span,y+span//2),w=4)
            s.line(w[3+shade],(-1,y+1),(-1+sign*span,y+span//2+1),w=2)
            s.line(w[5+shade],(-1,y+2),(-1+sign*span,y+span//2+2))
        for x in (1,span-1):
            a,y0 = -1+x*sign, 9+x//2
            beam(s,(a,y0),(a,y0+10),3,4+shade)
            fasten(s,a,y0+8)
            fasten(s,a,y0+1)
    for y in (10,13,16):
        s.dash(w[5],-12,y+5,8,-4)
        s.dash(w[6],-10,y+4,3,-1)
        s.dash(w[4],2,y+2,9,4)
        s.dash(w[4],13,y+7,3,2)
    wheel(s,10,9)
    tuft(s,-12,2,1)
    s.finish()


def firepit(frame=None):
    s = Sprite("firepit", 42, 39, 674)
    s.shadow(15,4,2)
    s.oval(STEEL[1],0,3,12,5)
    s.oval(WARM[1],0,4,10,4)
    for x,y in [(-11,4),(-8,6),(-4,7),(1,7),(6,6),(10,5),(12,3)]:
        pebble(s,x,y,2)
        s.point(WARM[5],x-1,y+2)
    beam(s,(-9,4),(7,9),4,5)
    beam(s,(-6,9),(9,4),4,4)
    beam(s,(-7,2),(4,6),3,5)
    beam(s,(-3,7),(6,2),3,5)
    for x,y in [(-11,2),(-8,0),(-4,-1),(1,-1),(6,0),(10,1)]:
        pebble(s,x,y,2)
        s.dash(WARM[5],x-1,y+2,2)
        s.point(WARM[7],x,y+2)
    f=FIRE
    # Independently keyed center, left, and right tongues. Their base stays
    # between the logs and the sparks continue rising as the flame contracts.
    key = 0 if frame is None else frame
    tx,ty,lx,ly,rx,ry,center = [
        (0,30,-7,20,8,20,16), (2,28,-9,22,7,18,18),
        (4,25,-8,24,6,16,17), (1,23,-5,20,8,21,15),
        (-2,25,-6,18,9,23,14), (-4,28,-8,16,7,24,16),
        (-2,30,-6,18,5,20,19), (1,31,-5,19,6,21,17)
    ][key]
    k = tx//2
    s.poly(f[1],(-7,7),(-9,11),(-7,16),(lx,ly),(-4,15),(k-3,19),
           (tx,ty-6),(tx,ty),(k+4,ty-5),(5,18),(3,15),(6,ry-3),(rx,ry),(7,15),
           (9,12),(8,8),(5,5),(-3,5))
    s.poly(f[3],(-7,8),(-8,11),(lx+1,ly-3),(-4,13),(k-3,18),(tx+1,ty-5),
           (tx+1,ty-3),(k+3,ty-6),(2,16),(4,14),(rx-1,ry-2),(6,14),(8,10),(4,6),(-3,6))
    s.poly(f[5],(-6,9),(-6,13),(-4,11),(-2,16),(k+1,ty-8),(2,18),
           (1,16),(4,13),(5,ry-5),(6,10),(3,7),(-3,7))
    s.poly(f[7],(-5,8),(-4,11),(-2,10),(k,center),(2,12),(4,11),
           (3,9),(5,8),(0,6))
    s.poly(f[9],(-3,8),(-1,10),(k,center-2),(2,9),(3,7),(-1,7))
    for i, (x,y,k) in enumerate([(-10,15,4),(-4,23,6),(-5,28,4),(6,24,6),(10,18,4),(8,27,4),(4,30,5)]):
        if frame is not None:
            y = 15 + (y-15+frame*2)%16
            x += round(2*math.sin(frame*math.tau/8+i))
            k -= int(y>25)
        if y>28:
            s.point(f[k],x,y)
        else:
            s.dash(f[k],x,y,0,1)
            s.point(f[k+1],x,y)
    s.finish()


def animations():
    frames = {}
    for name in ("banner_blue","banner_red","banner_goal","firepit"):
        still = SHEET[name]
        strip = Image.new("RGBA",(still.width*8,still.height))
        for k in range(8):
            if name == "firepit":
                firepit(k)
            else:
                idx = ["banner_blue","banner_red","banner_goal"].index(name)
                standard(Sprite(name,60,61,358+idx), name[7:], [46,45,48][idx], k)
            strip.alpha_composite(SHEET[name],(k*still.width,0))
        SHEET[name] = still
        assert len({strip.crop((k*still.width,0,(k+1)*still.width,still.height)).tobytes()
                    for k in range(8)}) == 8
        frames[name] = strip
    return frames



def camp_sample(loops):
    """Dry-fit the camp sprites at actual scale on an isometric terrain patch."""
    from random import Random
    r = Random(736)
    root = OUT.parent/"tiles"
    tiles = {p.stem:Image.open(p).convert("RGBA") for p in root.glob("*.png")}
    if "grass_0" not in tiles:
        return
    board = [
        "    gggg     ",
        "  gggsssggg  ",
        " ggggsssgggg ",
        " gggdddddggg ",
        "ggdddddddggg ",
        "gggddddddggg ",
        "gggdddgddggg ",
        " ggddggddgg  ",
        " ggggggddgg  ",
        "  gggggggg   ",
        "    gg gg    "
    ]
    decor = {
        (4,0):"pine", (6,0):"bush", (7,0):"fir", (2,1):"aspen", (3,1):"wall",
        (4,1):"wall", (5,1):"wall", (6,1):"wall", (7,1):"wall",
        (9,1):"watchtower", (10,1):"bush", (10,2):"bush_berry", (9,2):"banner_blue",
        (7,2):"crate", (8,2):"barrel", (3,3):"camp_tent", (5,3):"banner_blue",
        (6,3):"camp_tent", (5,4):"crate", (3,4):"barrel", (9,4):"cart", (10,4):"stump",
        (0,4):"pine", (1,4):"wall_y", (1,5):"wall_y", (1,6):"wall_y", (0,6):"fir",
        (3,6):"cart", (3,7):"crate", (4,7):"barrel", (5,6):"firepit",
        (1,7):"bush", (1,8):"aspen", (2,8):"bush_flower", (3,9):"mushrooms",
        (5,9):"fallen_log", (5,8):"boulder_small", (4,11):"reeds",
        (6,8):"signpost", (7,8):"pebbles", (9,8):"banner_goal", (10,8):"bush_flower",
        (10,6):"boulder", (11,6):"bush", (11,4):"pine", (7,10):"bush_berry",
        (11,9):"lilies", (1,9):"lily_pads", (11,7):"reeds", (4,8):"violets"
    }
    def world(x,y):
        return 295+(x-y)*24, 78+(x+y)*12
    bg = Image.new("RGBA", (640,360), "#29849c")
    for i in range(-2,31):
        for j in range(-1,15):
            bg.alpha_composite(tiles["water_"+str(r.randrange(4))], (j*48+(i%2)*24-17, i*12+3))
    queue = []
    for y,row in enumerate(board):
        for x,ch in enumerate(row):
            if ch==" ":
                continue
            u,v = world(x,y)
            kind = {"g":"grass","d":"dirt","s":"stone"}[ch]
            name = kind+"_"+str(r.randrange(5 if ch=="g" else 3))
            queue.append((v,u,name))
    for v,u,key in sorted(queue):
        bg.alpha_composite(tiles["bank"],(u-24,v-12))
        bg.alpha_composite(tiles[key],(u-24,v-12))
    frames = []
    for t in range(8):
        canvas = bg.copy()
        for (x,y),key in sorted(decor.items(), key=lambda pair: sum(pair[0])):
            u,v = world(x,y)
            if key in loops:
                w,h = SHEET[key].size
                p = loops[key].crop((t*w,0,(t+1)*w,h))
            else:
                p = SHEET.get(key)
                if p is None:
                    path = OUT/(key+".png")
                    if not path.exists():
                        continue
                    p = Image.open(path).convert("RGBA")
            is_water = key in ("lilies","lily_pads","reeds")
            canvas.alpha_composite(p,(u-p.width//2,v-p.height+5+9*is_water))
        frames.append(canvas.resize((1280,720),Image.Resampling.NEAREST))
    frames[0].save(ROOT/".godot/camp_sample.png")
    frames[0].save(ROOT/".godot/camp_sample.gif", save_all=True, append_images=frames[1:],
                   duration=125, loop=0, optimize=True)



def preview():
    groups = [["banner_blue","banner_red","banner_goal","camp_tent"],
              ["watchtower","wall","wall_y","crate","cart","barrel","firepit"]]
    groups = [[k for k in g if k in SHEET] for g in groups]
    groups = [g for g in groups if g]
    widths = [sum(max(50, SHEET[k].width + 3) for k in g) for g in groups]
    heights = [max(SHEET[k].height for k in g) + 11 for g in groups]
    sheet = Image.new("RGBA", (max(widths)+6, sum(heights)+11), "#91ae52")
    y = 0
    p = ImageDraw.Draw(sheet)
    for g,h,w in zip(groups, heights, widths):
        x = (sheet.width-w)//2
        y += h
        for k in g:
            im = SHEET[k]
            margin = max(50, im.width + 3)
            cx,cy = x+margin//2, y-5
            p.polygon([(cx-24,cy), (cx,cy+12), (cx+24,cy), (cx,cy-12)], "#a8ca58", "#869f3f")
            sheet.alpha_composite(im, (cx-im.width//2, y-im.height))
            x += margin
    (ROOT/".godot").mkdir(exist_ok=True)
    sheet.resize((sheet.width*4,sheet.height*4),Image.Resampling.NEAREST).save(ROOT/".godot/camp_sheet.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", action="store_true")
    args = parser.parse_args()
    flags()
    tent()
    tower()
    ancient_walls()
    supply_crates()
    barrel()
    handcart()
    firepit()
    loops = animations()
    OUT.mkdir(parents=True, exist_ok=True)
    for name,image in SHEET.items():
        save_changed(image, OUT/(name+".png"))
    (OUT/"anim").mkdir(exist_ok=True)
    for name,image in loops.items():
        save_changed(image, OUT/"anim"/(name+".png"))
    if args.preview:
        preview()
        camp_sample(loops)


if __name__ == "__main__":
    main()
