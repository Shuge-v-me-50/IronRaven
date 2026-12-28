"""Hand-pixelled 32×32 skill and equipment art for the Iron Raven tactics game.

Requires Pillow. Pass --preview to save native and 6× contact sheets under .godot.
No network access, fonts, or external art are needed.
"""
from __future__ import annotations

import argparse
from io import BytesIO
from pathlib import Path
from PIL import Image, ImageColor, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT/"asset"/"grove"/"icons"
SHEET = {}


def palette(spec):
    return tuple(ImageColor.getrgb("#"+token) for token in spec.split())


INK = (9, 15, 28)
SILVER = palette("15223a 263954 3c5675 537897 749db3 95beca b9d8db d9ebeb eaf5ef fffef2")
GOLD = palette("381e32 5b2d32 87402c b15c2f d77732 ed9940 f8b94b fdd46b ffe994 fff7cd")
WOOD = palette("211628 3b202a 602e30 794139 9f5541 ba7252 ce8f5a e3af69 f4c882 ffe3a6")
RED = palette("341629 571731 811e32 ac2435 d63535 ef4f3a f97747 ff9552 ffc779 ffeda5")
BLUE = palette("111c38 193355 174773 18608f 1b7baf 299dcb 4dbee0 75d8e5 a3f0ec e9fff1")
JADE = palette("102a30 133f3a 125b45 138153 20aa62 34d27d 69e48a 98f59c c9ffc5 efffe5")
AMETHYST = palette("241839 392359 523281 7040a5 9451c8 ba6ee6 d594f8 eabaef fbd7ee fff4ec")
BONE = palette("251c36 41304b 664567 916177 a78483 c3a488 ddc298 e9d5ad f5e6c9 fff8dc")
FLAME = palette("5b1129 8f1827 af2420 d73818 f0561d ff7e21 ffa228 ffca3d ffeb73 fffed1")
LIGHTNING = palette("18215b 153884 1f57b2 3075e0 4299ee 51bffb 71e0ff a0f5ff d7ffff fffff0")


class Icon:
    def __init__(self, key):
        self.key = key
        self.im = Image.new("RGBA", (32,32))
        self.d = ImageDraw.Draw(self.im)

    def dot(self, c, x, y):
        self.d.point((x,y),c)

    def line(self, c, *points, w=1):
        self.d.line(points,c,width=w)

    def dash(self, c, x,y,dx,dy=0):
        self.line(c,(x,y),(x+dx,y+dy))

    def poly(self, c, *points):
        self.d.polygon(points, c)

    def box(self, c,x,y,u,v):
        self.d.rectangle((x,y,u,v),c)

    def oval(self, c,x,y,rx,ry=None):
        if ry is None:
            ry=rx
        self.d.ellipse((x-rx,y-ry,x+rx,y+ry), c)

    def ring(self, c,x,y,r,w=1):
        self.d.ellipse((x-r,y-r,x+r,y+r), outline=c, width=w)

    def shine(self,x,y,col=SILVER,size=2):
        self.dash(col[6], x-size,y,2*size)
        self.dash(col[7], x,y-size,0,2*size)
        self.dot(col[9],x,y)
        if size>1:
            self.dash(col[9], x,y-1,0,2)

    def gem(self,x,y,col=RED,size=2):
        self.poly(col[1],(x,y-size),(x+size,y),(x,y+size),(x-size,y))
        self.poly(col[4],(x,y-size+1),(x+size-1,y),(x,y+size-1),(x-size+1,y))
        self.dash(col[7],x-1,y,1,-1)
        self.dot(col[9],x,y-1)
        self.dot(col[6],x,y+1)

    def finish(self):
        # A one-pixel keyline hugs each silhouette, never a fixed frame.
        a = self.im.getchannel("A")
        bounds = a.getbbox()
        assert bounds[0]>=1 and bounds[1]>=1 and bounds[2]<=31 and bounds[3]<=31, (self.key,bounds)
        edge = a.filter(ImageFilter.MaxFilter(3))
        # Preserve transparent corners even when a sword tip sits at (1,1).
        for corner in ((0,0),(31,0),(31,31),(0,31)):
            edge.putpixel(corner,0)
        out = Image.new("RGBA",self.im.size)
        out.paste(INK,(0,0,32,32),edge)
        out.alpha_composite(self.im)
        SHEET[self.key] = out


def sword():
    s = Icon("sword")
    b,g,w = SILVER,GOLD,WOOD
    # Tang and elongated, double-bevelled blade.
    s.poly(b[1],(8,19),(22,5),(29,2),(27,10),(13,24))
    s.poly(b[4],(10,18),(23,5),(29,2),(26,10),(14,22))
    s.poly(b[7],(9,19),(22,6),(28,3),(20,13),(12,22))
    s.poly(b[3],(13,21),(28,4),(26,10),(14,22))
    s.poly(b[5],(17,18),(27,5),(24,11),(21,14))
    s.dash(b[8],10,18,12,-12)
    s.line(b[9],(12,16),(22,6),(29,2))
    s.dash(b[6],17,11,2,2)
    s.dash(b[9],19,11,1,1)
    s.dash(b[9],22,8,1,1)
    s.dash(b[9],13,20,15,-17)
    s.dash(b[6],15,21,11,-11)
    s.dash(b[2],13,21,8,-8)
    s.line(b[8],(25,11),(27,9),(28,5))
    s.line(b[1],(10,18),(11,20),(14,21))
    s.line(g[3],(10,17),(12,19),(14,20))
    # Braided grip and the two swept quillons.
    s.line(w[1],(4,27),(11,20),w=5)
    s.line(w[4],(4,27),(11,20),w=3)
    s.dash(w[6],4,26,5,-5)
    for i in (0,2,4):
        s.dash(g[5],4+i,25-i,2,2)
        s.dot(g[7],4+i,25-i)
    s.poly(g[1],(3,16),(5,14),(9,15),(17,23),(18,27),(16,29),(13,24),(6,19))
    s.poly(g[4],(4,16),(6,15),(9,16),(16,23),(17,27),(13,23),(7,19))
    s.line(g[7],(4,16),(7,16),(11,19),(15,23),(16,26))
    s.line(g[9],(5,15),(8,15),(10,17))
    s.dash(g[8],14,22,2,2)
    s.dot(g[9],17,26)
    s.oval(g[1],10,21,3)
    s.oval(g[6],10,20,3)
    s.gem(10,20,BLUE)
    s.dot(g[9],8,18)
    s.poly(g[3],(2,26),(5,26),(7,28),(4,30),(2,29))
    s.line(g[8],(2,27),(4,26),(6,28))
    s.dot(g[6],3,29)
    s.shine(17,7,BLUE)
    s.dot(BLUE[7],24,16)
    s.shine(26,14,BLUE,1)
    s.finish()


def shield():
    s = Icon("shield")
    p,g,b = BLUE,GOLD,SILVER
    # A blue enamel kite shield. Motion rays remain outside the raised rim.
    s.poly(RED[4],(2,6),(10,10),(7,13))
    s.dash(GOLD[7],2,6,5,4)
    s.poly(GOLD[5],(1,16),(8,14),(8,17))
    s.dash(g[9],2,16,4,-1)
    s.dash(g[5],4,22,3,-3)
    s.poly(g[1],(6,7),(13,5),(18,2),(23,5),(29,6),(29,15),(26,22),(18,30),(10,25),(6,17))
    s.poly(g[5],(6,7),(14,5),(18,2),(24,5),(28,6),(28,15),(25,22),(18,29),(10,23),(6,16))
    s.poly(g[7],(6,7),(14,5),(18,2),(18,28),(10,22),(6,16))
    s.line(g[9],(6,11),(6,7),(12,6),(18,2))
    s.line(g[8],(18,3),(24,6),(28,6))
    s.line(g[4],(28,8),(28,15),(24,23),(18,28))
    s.line(g[6],(7,17),(10,22),(17,28))
    s.poly(p[0],(8,9),(14,7),(18,5),(22,7),(26,8),(26,15),(23,21),(18,26),(12,22),(8,16))
    s.poly(p[4],(9,10),(18,6),(18,25),(12,20),(9,16))
    s.poly(p[2],(18,6),(25,9),(25,14),(22,20),(18,25))
    s.poly(p[5],(10,10),(17,7),(17,17),(10,15))
    s.poly(p[3],(18,7),(24,9),(24,12),(18,16))
    s.line(p[6],(9,11),(13,10),(16,8))
    s.line(p[3],(11,16),(14,20),(18,23))
    s.dash(g[3],18,6,0,18)
    s.dash(g[7],17,6,0,18)
    s.oval(b[1],17,15,5)
    s.oval(g[4],17,14,5)
    s.oval(g[7],17,13,4)
    s.oval(b[1],17,14,3)
    s.gem(17,14,BLUE,3)
    s.dash(g[9],14,11,2,-1)
    for x,y in [(7,9),(27,8),(8,17),(26,17),(18,27),(18,4)]:
        s.dot(g[2],x,y)
        s.dot(g[9],x,y-1)
    s.shine(9,6,g)
    s.finish()


def arrow():
    s = Icon("arrow")
    w,g,b = WOOD,GOLD,SILVER
    # Drawn bowstring and recurved shoulders, with carved gold endcaps.
    s.line(b[4],(3,4),(7,24),(28,28))
    s.line(b[7],(3,4),(6,20))
    s.dash(b[7],7,24,15,3)
    s.poly(w[1],(2,2),(7,5),(13,5),(18,9),(23,14),(26,18),(27,24),(30,28),
           (27,27),(24,23),(22,18),(15,13),(10,9),(5,7))
    s.poly(w[4],(3,3),(9,6),(14,6),(19,10),(24,16),(26,20),(27,24),(29,27),
           (26,25),(23,18),(16,12),(11,9),(5,6))
    s.line(w[6],(3,3),(8,6),(13,6),(17,9),(24,16),(26,23))
    s.line(g[8],(6,5),(11,5),(15,7))
    s.line(g[7],(24,16),(26,19),(26,22))
    s.dash(w[3],9,7,4,2)
    s.dash(w[3],23,16,1,5)
    s.dash(g[6],7,5,-1,2)
    s.dash(g[8],3,3,2,2)
    s.dash(g[8],26,24,3,3)
    s.dash(g[5],27,24,-2,2)
    s.line(w[1],(14,9),(21,16),w=5)
    s.line(w[4],(14,9),(21,16),w=3)
    for x,y in [(14,9),(16,11),(18,13),(20,15)]:
        s.dash(g[7],x+1,y-1,-2,2)
        s.dot(g[9],x+1,y-1)
    # Shaft, feather vanes and the barbed head.
    s.line(w[1],(3,28),(26,5),w=3)
    s.dash(g[6],3,28,23,-23)
    s.dash(g[9],4,26,21,-21)
    s.poly(JADE[2],(2,29),(3,23),(9,17),(9,23),(14,23),(9,28))
    s.poly(JADE[5],(3,28),(3,23),(8,18),(8,23))
    s.line(JADE[7],(3,26),(3,23),(7,19))
    s.line(JADE[6],(5,27),(9,26),(12,23))
    s.dash(w[1],2,29,8,-8)
    s.dash(g[7],3,29,7,-7)
    s.dash(b[8],2,29,2,-2)
    s.poly(b[1],(19,5),(30,1),(27,13),(24,10),(21,10),(22,7))
    s.poly(b[6],(19,5),(30,1),(23,8))
    s.poly(b[3],(30,1),(26,12),(23,8))
    s.dash(g[6],21,10,2,-2)
    s.dash(g[9],21,9,1,-1)
    s.line(b[9],(20,5),(26,3),(30,1),(23,8))
    s.dash(b[6],28,6,-1,4)
    s.dot(b[9],21,5)
    s.shine(16,20,JADE,1)
    s.dash(JADE[6],13,18,2,-2)
    s.finish()


def mark():
    s = Icon("mark")
    r,g = RED,GOLD
    s.ring(r[2],16,16,12,3)
    s.ring(r[5],16,15,11,2)
    s.ring(r[6],16,15,11)
    s.ring(r[3],16,16,9)
    s.line(g[7],(5,13),(7,9),(11,6),(15,4))
    s.dash(g[9],7,9,3,-3)
    s.dash(r[7],23,7,3,4)
    s.dash(r[7],8,23,3,2)
    s.dash(g[6],23,24,3,-4)
    # Clear each cardinal break for the raised pointers.
    s.box((0,0,0,0),13,2,19,10)
    s.box((0,0,0,0),13,21,19,29)
    s.box((0,0,0,0),2,13,10,19)
    s.box((0,0,0,0),22,13,29,19)
    for side in range(4):
        def uv(a,b):
            for _ in range(side):
                a,b = -b,a
            return 16+a,16+b
        s.poly(r[3],uv(-1,-14),uv(1,-14),uv(2,-8),uv(0,-5),uv(-2,-8))
        s.poly(r[6],uv(0,-14),uv(1,-9),uv(0,-6),uv(-1,-9))
        s.line(g[8],uv(-1,-13),uv(-1,-9),uv(0,-7))
        s.line(g[9],uv(0,-14),uv(0,-11))
        s.line(r[6],uv(-11,-11),uv(-9,-9))
        s.dot(g[8],*uv(-12,-12))
    s.oval(r[1],16,16,4)
    s.oval(r[4],16,16,3)
    s.oval(r[6],16,16,2)
    s.oval(g[8],16,16,1)
    s.dot(g[9],15,15)
    s.finish()


def heal():
    s = Icon("heal")
    j,p,g = JADE, SILVER,GOLD
    s.poly(p[2],(11,6),(20,6),(21,10),(25,14),(27,19),(26,24),(22,28),
           (18,30),(13,30),(8,28),(5,24),(4,19),(6,15),(11,10))
    s.poly(j[0],(12,7),(19,7),(20,11),(25,16),(26,21),(24,25),(20,28),
           (12,28),(7,25),(5,20),(7,15),(11,12))
    s.poly(j[2],(12,8),(19,8),(19,11),(24,16),(7,16),(11,12))
    s.poly(j[3],(6,17),(12,18),(19,15),(25,16),(25,22),(22,26),
           (19,28),(12,28),(7,24))
    s.poly(j[5],(7,18),(12,18),(19,16),(24,16),(22,22),(19,25),(12,25),(8,23))
    s.line(j[7],(6,17),(12,17),(18,15),(23,15))
    s.dash(j[8],18,15,3)
    s.line(j[6],(8,24),(12,27),(17,27))
    s.line(p[6],(11,9),(11,11),(7,15),(5,19),(5,22),(8,26))
    s.line(p[8],(6,23),(5,20),(7,15),(11,11))
    s.line(p[4],(21,11),(25,15),(27,20),(26,23))
    s.line(p[5],(23,27),(19,29),(14,29))
    s.dash(j[8],9,14,3,-2)
    s.dot(p[9],7,18)
    s.dot(p[9],7,19)
    # Wide brass lip and the stopper.
    s.box(WOOD[1],11,2,20,7)
    s.box(WOOD[5],12,2,19,5)
    s.dash(WOOD[7],12,2,6)
    s.dash(WOOD[3],17,3,0,2)
    s.box(g[2],9,6,22,9)
    s.box(g[5],10,6,21,8)
    s.dash(g[8],10,6,10)
    s.dash(g[7],11,7,3)
    s.dash(g[4],18,7,2)
    s.dot(g[9],12,6)
    # Strong white cross.
    for c,x0,y0 in [(j[2],16,22),(j[9],15,20)]:
        s.box(c,x0-1,y0-5,x0+1,y0+5)
        s.box(c,x0-5,y0-1,x0+5,y0+1)
    s.shine(26,8,j)
    s.dot(j[6],24,4)
    s.shine(5,9,j,1)
    s.finish()


def sun():
    s = Icon("sun")
    g=GOLD
    for side in range(4):
        def uv(x,y):
            for _ in range(side):
                x,y=-y,x
            return x+16,y+16
        def poly(c,*points):
            s.poly(g[c],*[uv(a,b) for a,b in points])
        poly(4,(-2,-8),(-1,-12),(0,-14),(2,-8))
        poly(7,(-2,-8),(0,-14),(0,-8))
        s.line(g[9],uv(0,-14),uv(0,-11))
        poly(4,(-8,-4),(-11,-11),(-4,-8))
        poly(6,(-8,-5),(-11,-11),(-6,-6))
        s.line(g[8],uv(-10,-10),uv(-6,-6))
        s.line(g[6],uv(-11,-4),uv(-12,-5))
        s.dot(g[9],*uv(-12,-5))
    s.oval(g[2],16,16,9)
    s.oval(g[5],16,16,8)
    s.ring(g[7],16,16,8)
    s.ring(g[9],15,15,7)
    s.oval(g[3],16,16,6)
    s.oval(g[5],15,15,5)
    s.oval(g[7],15,15,4)
    s.poly(g[8],(8,16),(13,13),(16,8),(19,13),(24,16),(19,19),(16,24),(13,19))
    s.box(g[9],15,10,17,22)
    s.box(g[9],10,15,22,17)
    s.dot(SILVER[9],16,16)
    s.finish()


def dagger():
    s = Icon("dagger")
    p,g,b = AMETHYST,GOLD,SILVER
    # A hooked blade with its point leading downward. Iridescent back edge.
    s.poly(p[1],(3,29),(5,20),(8,15),(16,7),(23,14),(16,21),(9,26))
    s.poly(p[4],(3,29),(6,20),(10,15),(17,9),(21,14),(15,21),(10,24))
    s.poly(p[7],(3,29),(7,19),(15,11),(18,12),(11,20))
    s.poly(b[4],(4,28),(11,20),(18,12),(21,15),(15,21),(9,26))
    s.poly(p[3],(7,25),(16,16),(19,15),(14,21))
    s.line(p[9],(3,29),(6,20),(9,16),(15,10))
    s.line(p[8],(4,28),(11,20),(18,13))
    s.line(b[7],(6,27),(13,23),(20,16))
    s.dash(p[6],12,19,3,-3)
    s.dash(b[9],10,16,1,1)
    s.dash(b[9],12,14,1,1)
    s.dash(p[4],6,23,3,-4)
    # Blackened leather hilt with two asymmetric gold hooks.
    s.line(WOOD[1],(19,12),(27,4),w=5)
    s.line(p[3],(19,12),(27,4),w=3)
    s.dash(p[5],20,10,6,-6)
    for i in (0,2,4):
        s.dash(g[5],21+i,8-i,2,2)
        s.dot(g[7],21+i,8-i)
    s.poly(g[1],(11,6),(17,7),(24,14),(25,20),(21,23),(21,19),(16,13),(11,10))
    s.poly(g[4],(11,6),(16,7),(23,14),(24,20),(22,21),(22,18),(16,12),(12,10))
    s.line(g[7],(11,6),(15,8),(17,8),(23,14),(24,18),(22,21))
    s.line(g[9],(11,6),(13,9),(17,10))
    s.dash(g[8],21,14,1,3)
    s.dash(g[3],14,10,2,1)
    s.oval(g[7],18,13,3)
    s.gem(18,13,p)
    s.oval(g[5],27,4,3)
    s.oval(g[7],26,3,2)
    s.gem(27,4,p)
    s.shine(7,13,p)
    s.shine(18,24,p,1)
    s.dot(p[6],15,27)
    s.finish()


def bolt():
    s = Icon("bolt")
    t=LIGHTNING
    s.poly(t[1],(15,2),(28,2),(19,12),(27,11),(6,30),(12,18),(4,19))
    s.poly(t[3],(15,2),(27,2),(17,13),(26,12),(7,29),(14,17),(5,18))
    s.poly(t[6],(16,2),(24,2),(15,14),(24,13),(8,28),(15,16),(7,17))
    s.poly(t[9],(18,2),(22,2),(13,15),(21,14),(9,27),(16,16),(9,16))
    s.line(t[8],(15,2),(9,11),(5,18))
    s.dash(t[5],19,10,6,-7)
    s.dash(t[6],18,20,7,-7)
    s.dash(t[8],11,26,5,-5)
    s.line(t[5],(11,3),(6,8),(8,8),(3,14))
    s.dash(t[8],8,6,-2,2)
    s.line(t[5],(27,16),(24,21),(26,20),(20,27))
    s.dash(t[8],26,20,-3,3)
    s.dash(t[5],22,10,4,-3)
    s.shine(5,23,t,2)
    s.shine(27,8,t,1)
    s.dot(t[8],18,26)
    s.finish()


def axe():
    s = Icon("axe")
    b,g,w = SILVER,GOLD,WOOD
    s.line(w[1],(3,28),(25,6),w=5)
    s.line(w[4],(3,28),(25,6),w=3)
    s.dash(w[6],3,27,20,-20)
    s.dash(w[7],10,20,6,-6)
    for x in (4,6,8,10):
        s.dash(w[2],x,29-x,3,3)
        s.dash(g[5],x,29-x,1,1)
    s.poly(g[3],(2,26),(5,27),(7,29),(4,30),(2,29))
    s.line(g[7],(2,26),(4,27),(6,29))
    s.dot(g[9],2,27)
    # First blade. Heavy forged iron face and a broad icy bevel.
    s.poly(b[1],(3,13),(3,8),(6,4),(10,2),(14,1),(15,5),(19,8),(17,13),(12,12),(8,14),(5,18))
    s.poly(b[6],(3,12),(4,7),(8,3),(14,1),(14,4),(10,5),(6,9),(5,16))
    s.line(b[9],(3,13),(3,9),(5,6),(8,3),(13,1))
    s.poly(b[3],(5,14),(7,8),(11,5),(14,4),(18,8),(15,12),(10,12))
    s.poly(b[4],(6,12),(9,7),(14,5),(16,7),(12,8))
    s.line(b[8],(5,16),(6,9),(11,5),(14,4))
    s.dash(b[7],6,8,3,-3)
    s.line(g[5],(9,11),(10,9),(13,7),(16,9))
    s.dash(g[8],11,8,2,-1)
    # Second blade, a longer bearded hook.
    s.poly(b[1],(20,9),(24,13),(27,14),(30,13),(29,20),(26,24),(21,27),
           (15,28),(12,25),(16,24),(18,21),(18,17),(15,14))
    s.poly(b[5],(21,11),(24,14),(29,14),(28,20),(24,25),(19,27),
           (15,27),(13,25),(18,24),(19,21),(18,16),(16,14))
    s.poly(b[3],(21,11),(25,15),(27,15),(25,20),(21,23),(16,25),
           (19,21),(18,16),(16,14))
    s.poly(b[4],(20,13),(24,16),(23,19),(20,21),(19,18))
    s.line(b[7],(14,25),(18,26),(24,23),(27,19),(29,14))
    s.line(b[9],(16,27),(21,26),(25,24),(28,20),(29,15))
    s.dash(b[5],23,23,1,1)
    s.dash(b[5],25,21,1,1)
    s.line(g[4],(20,21),(22,20),(24,17),(21,14))
    s.dash(g[7],22,19,1,-2)
    # Gold socket and square-faced ruby.
    s.poly(g[2],(12,10),(18,4),(26,12),(21,18))
    s.poly(g[5],(13,10),(18,5),(25,12),(20,17))
    s.line(g[8],(13,10),(18,5),(25,12),(20,17))
    s.line(g[6],(13,10),(20,17))
    s.dash(g[9],14,9,4,-4)
    s.gem(19,11,RED,3)
    s.dash(g[8],22,6,3,3)
    s.shine(26,4,g,1)
    s.finish()


def skull():
    s = Icon("skull")
    b,p=BONE,AMETHYST
    # Purple soul flame offset behind the cranium.
    s.poly(p[2],(8,27),(3,23),(4,16),(1,8),(6,12),(6,5),(11,10),
           (12,4),(15,7),(20,1),(21,8),(26,4),(25,12),(30,8),(28,17),(29,21),(24,27))
    s.poly(p[5],(6,24),(5,18),(3,12),(7,15),(7,8),(11,11),(14,6),
           (16,10),(20,3),(21,11),(25,7),(24,14),(29,10),(26,18),(28,22),(22,26))
    s.line(p[7],(6,22),(6,18),(4,15))
    s.line(p[7],(26,17),(28,13))
    s.poly(b[0],(5,14),(8,9),(12,6),(20,6),(25,10),(27,15),(25,20),
           (26,23),(22,25),(21,29),(11,29),(9,25),(6,24),(7,20))
    s.poly(b[4],(6,14),(9,9),(13,7),(19,7),(24,10),(26,15),(24,19),
           (25,22),(21,24),(20,28),(12,28),(10,24),(7,23),(8,19))
    s.poly(b[7],(6,14),(9,10),(13,7),(19,7),(23,10),(24,14),(23,18),
           (20,21),(16,24),(10,21),(7,18))
    s.poly(b[8],(7,14),(9,10),(14,7),(18,7),(20,10),(18,13),(16,16),
           (13,15),(9,14))
    s.line(b[9],(7,13),(10,9),(14,7),(18,7))
    s.line(b[4],(18,7),(16,10),(18,11),(16,14))
    s.dash(b[5],14,9,2,1)
    s.poly(b[0],(8,15),(14,17),(14,20),(11,22),(8,20))
    s.poly(b[0],(18,17),(24,14),(24,19),(22,21),(18,20))
    s.line(p[5],(9,17),(13,19),(10,19))
    s.line(p[5],(19,19),(23,16),(21,19))
    s.dot(p[8],11,18)
    s.dot(p[8],21,18)
    s.dash(b[9],9,14,5,2)
    s.dash(b[7],18,16,5,-3)
    s.poly(b[0],(16,19),(14,23),(17,23))
    s.line(b[6],(8,22),(12,23),(13,25))
    s.line(b[5],(23,21),(20,23),(19,24))
    s.dash(b[1],11,26,10)
    for x in (12,15,18):
        s.dash(b[2],x+2,24,0,4)
        s.box(b[7],x,24,x+1,25)
        s.dash(b[9],x,24,1)
        s.dash(b[5],x,27,1)
    s.shine(5,6,p,1)
    s.dot(p[7],24,3)
    s.finish()


def fire():
    s = Icon("fire")
    f = FLAME
    s.poly(f[1],(2,18),(7,13),(6,9),(14,9),(21,2),(20,8),(28,3),
           (24,12),(30,10),(28,16),(24,19),(25,22),(19,23),(18,27),(13,30),
           (7,29),(3,26))
    s.poly(f[3],(2,20),(6,15),(9,14),(8,10),(14,11),(20,4),(19,9),(27,4),
           (22,14),(29,11),(25,17),(21,19),(24,21),(17,23),(16,27),(11,29),
           (6,28),(3,25))
    s.poly(f[5],(3,21),(8,16),(13,15),(11,12),(16,12),(20,10),(25,6),
           (20,16),(25,14),(21,18),(18,20),(20,21),(16,22),(14,26),(10,28),(5,26))
    s.poly(f[6],(4,21),(10,16),(15,16),(20,12),(17,18),(21,17),(16,20),
           (13,25),(10,27),(6,26))
    s.oval(f[7],10,22,6)
    s.oval(f[8],10,22,5)
    s.poly(f[8],(10,21),(18,15),(14,21))
    s.oval(f[9],9,23,3)
    s.line(f[9],(7,21),(11,19),(15,18),(12,21))
    s.dash(f[3],5,19,3,-3)
    s.dash(f[6],4,24,2,3)
    s.dash(f[8],14,25,2,-3)
    s.dash(f[7],17,13,3,-2)
    s.dash(f[6],23,16,3,-2)
    s.dash(f[4],4,13,2,-2)
    s.dash(f[6],11,7,3,-3)
    s.dot(f[8],14,4)
    s.dash(f[4],22,25,3,-2)
    s.dot(f[7],26,22)
    s.shine(27,18,f,1)
    s.dot(f[7],29,6)
    s.dot(f[5],4,9)
    s.finish()


def star():
    s = Icon("star")
    p=AMETHYST
    for i in range(4):
        def uv(x,y):
            for _ in range(i):
                x,y=-y,x
            return 16+x,16+y
        s.poly(p[2],uv(-5,-4),uv(0,-14),uv(5,-4),uv(0,0))
        s.poly(p[4],uv(-4,-4),uv(0,-14),uv(4,-4),uv(0,0))
        s.poly(p[7],uv(-4,-4),uv(0,-14),uv(0,0))
        s.poly(p[5],uv(0,0),uv(0,-14),uv(2,-5))
        s.line(p[8],uv(0,-14),uv(-3,-5),uv(-4,-4))
        s.line(p[9],uv(0,-12),uv(0,-3))
        s.line(p[3],uv(-10,-10),uv(-6,-6))
        s.line(p[6],uv(-9,-9),uv(-7,-7))
        s.dot(p[9],*uv(-10,-10))
    s.poly(p[7],(8,16),(13,13),(16,8),(19,13),(24,16),(19,19),(16,24),(13,19))
    s.poly(p[9],(10,16),(15,14),(16,9),(17,14),(22,16),(17,18),(16,23),(15,18))
    s.shine(8,5,BLUE,2)
    s.shine(25,25,BLUE,2)
    s.shine(25,6,BLUE,1)
    s.shine(6,24,BLUE,1)
    s.finish()



def crossed_blade(s, mirror=False):
    b,g,w = SILVER,GOLD,WOOD
    def p(x,y):
        return (31-x if mirror else x,y)
    def poly(c,*pts):
        s.poly(c,*[p(x,y) for x,y in pts])
    def line(c,*pts,w=1):
        s.line(c,*[p(x,y) for x,y in pts],w=w)
    poly(INK,(7,20),(23,4),(30,1),(28,9),(12,25))
    poly(b[2],(8,20),(23,5),(29,2),(27,9),(12,24))
    poly(b[6],(9,20),(23,6),(29,2),(12,22))
    line(b[9],(9,20),(23,6),(29,2))
    line(b[8],(11,21),(28,4))
    line(b[4],(13,22),(26,9))
    line(b[6],(17,17),(21,13))
    line(w[1],(4,27),(10,21),w=4)
    line(w[4],(4,27),(10,21),w=2)
    for i in (0,2,4):
        line(g[6],(5+i,25-i),(6+i,26-i))
    poly(g[2],(4,16),(7,16),(15,24),(15,28),(12,24),(7,20),(4,19))
    poly(g[5],(4,16),(7,17),(14,24),(14,26),(10,22),(5,19))
    line(g[8],(4,16),(7,17),(14,24))
    s.oval(g[7],*p(10,21),2)
    s.oval(BLUE[3],*p(10,21),1)
    s.dot(BLUE[8],*p(10,20))
    s.oval(g[4],*p(4,27),2)
    s.oval(g[7],*p(3,26),1)
    s.dot(g[9],*p(3,26))


def weapon():
    s = Icon("weapon")
    crossed_blade(s,True)
    crossed_blade(s)
    s.shine(16,6,GOLD)
    s.finish()


def armor():
    s = Icon("armor")
    g,b,p = GOLD,SILVER,BLUE
    # Two articulated pauldrons around a hollow standing collar.
    s.poly(b[1],(8,4),(13,2),(19,2),(24,4),(24,12),(8,12))
    s.poly(b[4],(9,4),(14,2),(19,2),(23,4),(21,12),(10,12))
    s.oval(b[0],16,5,6,2)
    s.dash(b[8],13,2,6)
    s.line(g[5],(10,5),(16,8),(22,5))
    s.line(g[8],(10,4),(16,7),(22,4))
    for sign in (-1,1):
        def p0(x,y):
            return 16+sign*x,y
        def poly(c,*pts):
            s.poly(c,*[p0(x,y) for x,y in pts])
        def line(c,*pts,w=1):
            s.line(c,*[p0(x,y) for x,y in pts],w=w)
        inc = int(sign<0)
        poly(p[0],(6,8),(9,6),(13,9),(14,16),(9,18),(6,15))
        poly(p[2+inc],(7,9),(12,8),(13,15),(10,17),(7,14))
        line(g[5+inc],(9,17),(14,15))
        poly(b[1],(6,6),(9,4),(13,6),(14,11),(10,14),(6,12))
        poly(b[3+inc],(6,7),(9,5),(12,6),(14,10),(10,12),(6,11))
        poly(b[5+inc],(7,6),(10,5),(12,7),(9,9),(7,8))
        line(b[7+inc],(7,6),(10,5),(13,8))
        line(g[5+inc],(8,12),(10,13),(14,11))
        line(g[8+inc],(10,12),(14,10))
        # Flared tassets and plated skirt.
        poly(b[1],(0,18),(7,18),(10,26),(3,29),(0,29))
        poly(b[3+inc],(0,20),(7,20),(9,25),(4,28),(0,28))
        line(b[2],(0,25),(8,22))
        line(b[5+inc],(0,26),(8,23))
        line(g[5+inc],(0,29),(9,26))
        line(g[8],(4,27),(8,25))
        # Curved breastplate, with separate polished planes around the raised spine.
        poly(b[0],(0,8),(6,5),(9,8),(10,15),(8,20),(0,24))
        poly(b[3+inc],(0,9),(6,6),(8,8),(9,14),(7,19),(0,23))
        poly(b[4+inc],(0,10),(6,8),(8,10),(8,14),(0,18))
        poly(b[5+inc],(1,11),(6,9),(7,11),(6,13),(1,15))
        line(b[7+inc],(2,12),(6,10),(7,11))
        line(b[6+inc],(2,16),(7,14))
        line(b[1+inc],(0,18),(8,15))
        line(g[5+inc],(0,10),(7,7))
        line(g[7+inc],(0,9),(6,6))
        line(g[5+inc],(0,23),(8,19))
        line(g[7+inc],(2,21),(7,19))
    s.line(b[7],(15,11),(15,20),(16,22))
    s.dash(b[3],16,13,0,6)
    s.oval(g[5],16,10,3)
    s.gem(16,10,RED,2)
    s.box(WOOD[1],9,22,23,24)
    s.dash(WOOD[4],10,23,12)
    s.box(g[6],14,22,18,25)
    s.box(WOOD[1],15,23,17,24)
    s.dash(g[8],14,22,3)
    s.dash(g[6],15,23,1)
    s.shine(6,6,b,1)
    s.finish()


def charm():
    s = Icon("charm")
    g,j = GOLD,JADE
    # Braided chain with raised links.
    for sign in (-1,1):
        for i in range(5):
            x,y = 16+sign*(12-2*i),3+2*i
            s.oval(g[3], x,y,2)
            s.oval(g[5], x,y-1,1)
            s.dot(g[9],x-1,y-1)
            s.dot(g[1],x,y)
            s.dash(g[8], x+1,y,0,1)
    s.oval(g[2],16,10,4)
    s.ring(g[7],16,10,3,2)
    s.dash(g[9],14,8,2,-1)
    s.oval(g[0],16,10,1)
    # The locket's gold bezel is chamfered into a point.
    s.poly(g[2],(16,10),(21,12),(24,17),(24,22),(21,26),(16,30),(10,26),(7,21),(8,16),(12,12))
    s.poly(g[5],(16,10),(21,13),(23,17),(23,22),(16,29),(9,23),(8,18),(11,13))
    s.poly(g[7],(16,10),(21,13),(23,17),(21,22),(16,28),(10,24),(8,19),(11,13))
    s.line(g[9],(9,21),(8,18),(11,13),(16,10),(19,12))
    s.line(g[4],(22,15),(23,21),(16,28))
    s.poly(j[0],(16,12),(21,15),(22,20),(20,23),(16,27),(11,23),(10,18),(12,15))
    s.poly(j[4],(16,13),(20,15),(21,20),(19,23),(16,26),(12,22),(11,18),(13,15))
    s.poly(j[6],(16,13),(20,15),(18,18),(13,18),(12,16))
    s.poly(j[2],(18,18),(20,15),(21,20),(16,26))
    s.poly(j[5],(14,18),(18,18),(16,25))
    s.poly(j[3],(12,19),(14,18),(16,25),(12,22))
    s.line(j[7],(12,20),(11,18),(14,15),(17,14))
    s.dash(j[8],13,17,2,-2)
    s.dash(j[6],19,22,-2,2)
    s.dot(j[9],16,19)
    s.shine(13,16,j)
    s.shine(24,22,g,1)
    s.dot(g[8],16,29)
    s.finish()



def preview():
    root = ROOT/".godot"
    root.mkdir(exist_ok=True)
    rows=(len(SHEET)+4)//5
    canvas=Image.new("RGBA",(240,rows*44+4),"#111f34")
    for i,im in enumerate(SHEET.values()):
        canvas.alpha_composite(im,(8+48*(i%5),8+44*(i//5)))
    canvas.save(root/"icons_native.png")
    canvas.resize((canvas.width*6,canvas.height*6),Image.Resampling.NEAREST).save(root/"icons_sheet.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview",action="store_true")
    args=parser.parse_args()
    for func in [sword,shield,arrow,mark,heal,sun,dagger,bolt,axe,skull,fire,star,weapon,armor,charm]:
        func()
    OUT.mkdir(parents=True,exist_ok=True)
    for name,im in SHEET.items():
        stream=BytesIO()
        im.save(stream,format="PNG",optimize=True)
        path=OUT/(name+".png")
        if not path.exists() or path.read_bytes()!=stream.getvalue():
            path.write_bytes(stream.getvalue())
    if args.preview:
        preview()


if __name__=="__main__":
    main()
