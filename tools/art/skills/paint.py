"""Individual Iron Raven combat skill icons, 32×32 transparent PNG.

The existing pixel brushes and palettes come from ../icons/paint.py. This script
writes only to asset/grove/skills and, with --preview, local .godot sheets.
"""
from __future__ import annotations

import argparse
from importlib.util import module_from_spec, spec_from_file_location
from io import BytesIO
import json
from pathlib import Path
import re
import sys
from PIL import Image, ImageDraw, ImageFont

ROOT=Path(__file__).resolve().parents[3]
OUT=ROOT/"asset"/"grove"/"skills"
PREVIEW=ROOT/".godot"
sys.dont_write_bytecode=True
spec=spec_from_file_location("iron_palette",Path(__file__).resolve().parents[1]/"icons"/"paint.py")
ink=module_from_spec(spec)
spec.loader.exec_module(ink)
Icon=ink.Icon
G,B,W=ink.GOLD,ink.SILVER,ink.WOOD
R,A,J=ink.RED,ink.AMETHYST,ink.JADE
L,T,F=ink.LIGHTNING,ink.BLUE,ink.FLAME
D=ink.INK
BONE=ink.BONE
OUTPUT={}
JOBS=("captain","ranger","cleric","duelist","raider","bowman","hexer","baron")


def finish(s):
    s.finish()
    OUTPUT[s.key]=ink.SHEET[s.key]


def base(key,draw,recolor=()):
    """Reuse the weapon drawing without its keyline; add the silhouette only at the end."""
    draw()
    source=ink.SHEET[draw.__name__]
    s=Icon(key)
    pairs={color:new[i] for old,new in recolor for i,color in enumerate(old)}
    for x in range(32):
        for y in range(32):
            c=source.getpixel((x,y))
            if c[3] and c[:3]!=D:
                s.dot(pairs.get(c[:3],c[:3]),x,y)
    return s


def glint(s,x,y,c=G,size=2):
    s.shine(x,y,c,size)
    if size==3:
        s.dash(c[8],x-1,y,2)
        s.dot(c[9],x,y)


def metal_cross(s,x,y,c=J):
    s.box(c[1],x-2,y-6,x+2,y+6)
    s.box(c[1],x-6,y-2,x+6,y+2)
    s.box(c[5],x-1,y-5,x+1,y+5)
    s.box(c[5],x-5,y-1,x+5,y+1)
    s.dash(c[8],x,y-5,0,9)
    s.dash(c[8],x-5,y,9)
    s.dash(c[9],x-1,y-1,1,1)


def captain():
    s=base("slash",ink.sword)
    # A slim transverse glint and a pale blue sweep make the fast strike read lightly.
    s.line(T[4],(6,13),(8,9),(12,6),(16,5))
    s.line(T[7],(8,11),(11,8),(14,7))
    s.dot(T[9],11,8)
    s.line(T[5],(26,17),(24,20),(20,22))
    s.dash(T[7],23,20,-2,1)
    finish(s)

    s=base("bash",ink.shield,[(T,R)])
    # A blunt ruby impact with three thrust lines in front of the boss.
    s.poly(G[4],(1,9),(7,12),(6,16),(3,18),(1,16),(4,14))
    s.line(G[9],(2,10),(7,13),(3,15))
    s.dash(G[8],6,17,-4,3)
    s.dash(R[5],1,22,4,-3)
    s.dash(G[7],2,6,4,3)
    s.oval(B[1],17,14,4)
    s.oval(B[5],17,14,3)
    s.oval(B[8],16,13,2)
    s.dot(B[9],15,12)
    s.dash(B[6],18,16,1,-1)
    glint(s,7,14,G,2)
    finish(s)

    s=Icon("cleave")
    # Orange-gold impact trail spanning the lower left of a broad, falling greatsword.
    s.poly(F[2],(2,4),(6,11),(14,19),(29,27),(20,28),(11,24),(4,16))
    s.poly(F[5],(2,5),(7,14),(15,20),(26,27),(18,25),(9,20),(4,14))
    s.line(F[8],(3,6),(6,13),(12,19),(23,25))
    s.line(G[6],(2,15),(7,21),(15,26),(22,28))
    s.dash(F[4],6,24,5,3)
    s.poly(G[2],(4,2),(13,4),(24,15),(17,23),(5,12))
    s.poly(G[5],(4,2),(12,4),(22,15),(17,21),(6,11))
    s.poly(G[7],(4,2),(13,5),(22,15),(19,18))
    s.poly(G[4],(5,4),(18,18),(16,20),(6,11))
    s.line(G[9],(4,2),(13,5),(22,14))
    s.dash(G[9],4,2,16,16)
    s.dash(G[8],6,12,10,9)
    s.line(G[3],(8,6),(12,7),(18,13))
    s.dash(G[7],9,11,6,6)
    s.line(W[1],(20,18),(28,27),w=4)
    s.dash(W[5],21,19,7,7)
    for i in range(3):
        s.dash(G[6],22+2*i,22+2*i,2,-2)
    s.oval(G[4],28,27,2)
    s.oval(G[8],28,26,1)
    s.poly(W[1],(13,24),(17,17),(24,11),(27,11),(27,15),(22,20),(16,24))
    s.line(G[5],(14,23),(18,18),(24,13),(27,12),w=3)
    s.line(G[8],(14,23),(18,17),(24,12),(27,12))
    s.oval(G[7],20,18,3)
    s.gem(20,18,R)
    glint(s,15,5,G,2)
    s.dot(G[8],21,8)
    finish(s)

    s=Icon("brace")
    # Closed blue tower shield, bright defense cross and a protective top arc.
    s.poly(T[1],(5,8),(15,3),(26,8),(25,20),(22,24),(15,30),(8,24),(5,19))
    s.poly(B[4],(5,8),(15,3),(26,8),(24,20),(22,24),(15,29),(8,23),(5,19))
    s.poly(B[7],(5,8),(15,3),(15,29),(8,22),(5,17))
    s.poly(T[2],(7,9),(15,5),(24,9),(23,19),(20,23),(15,26),(9,21))
    s.poly(T[4],(8,10),(15,6),(15,25),(9,20))
    s.poly(T[5],(9,10),(15,7),(15,15),(9,16))
    s.line(B[9],(5,13),(5,8),(15,3),(23,7))
    s.line(B[6],(26,9),(25,17),(22,23))
    s.line(L[7],(10,20),(15,24),(21,19))
    metal_cross(s,15,14,L)
    s.line(L[5],(2,15),(2,8),(7,4))
    s.line(L[6],(29,14),(29,8),(24,4))
    glint(s,22,5,L,2)
    s.dot(L[8],3,19)
    finish(s)


def ranger():
    s=base("shot",ink.arrow)
    s.dash(J[7],9,16,4,-4)
    s.dash(J[5],10,13,2,-2)
    s.dot(J[8],9,14)
    glint(s,17,5,J,1)
    finish(s)

    s=base("sight",ink.mark)
    s.oval(R[1],16,16,5)
    s.oval(R[5],16,16,4)
    s.oval(R[7],15,15,3)
    s.oval(R[3],16,16,2)
    s.dot(G[9],14,14)
    s.dot(R[9],16,16)
    s.dot(R[8],19,16)
    s.line(G[7],(4,10),(6,7),(9,5))
    s.line(G[7],(22,26),(25,24),(27,21))
    finish(s)

    s=Icon("pierce")
    # Gold horizontal arrow passes through a broken steel plate.
    s.poly(B[2],(13,3),(18,6),(21,11),(16,15),(14,11),(10,11),(9,7))
    s.poly(B[4],(13,3),(17,6),(19,11),(16,12),(13,9),(10,9))
    s.line(B[7],(10,8),(13,4),(18,7))
    s.poly(B[1],(11,18),(16,19),(19,21),(18,25),(13,28),(9,23))
    s.poly(B[4],(11,20),(15,21),(18,23),(13,27),(10,23))
    s.line(B[6],(10,23),(12,20),(17,22))
    s.line(G[5],(1,8),(7,10),(9,12))
    s.line(G[6],(1,23),(9,20))
    s.dash(G[5],19,9,4,-5)
    s.dash(G[6],20,22,4,4)
    s.poly(F[2],(1,11),(19,12),(17,8),(30,15),(17,23),(19,19),(1,20),(7,16))
    s.poly(F[5],(2,12),(21,13),(19,10),(30,15),(18,21),(21,18),(2,19),(8,16))
    s.poly(G[7],(1,14),(22,14),(21,12),(30,15),(21,19),(22,17),(2,18),(9,16))
    s.line(G[9],(2,16),(26,15))
    s.line(G[8],(20,11),(30,15),(21,19))
    s.dash(G[9],18,10,6,3)
    s.dash(G[9],9,15,12)
    s.dot(G[9],28,15)
    s.dash(F[5],4,9,4,1)
    s.dash(G[7],7,22,-4,2)
    glint(s,15,14,G,3)
    glint(s,22,22,G,1)
    finish(s)

    s=Icon("snare")
    # Violet frost crystals trap a barbed arrow in a blue coil.
    s.poly(A[2],(3,26),(6,13),(10,19),(12,8),(18,19),(23,10),(24,19),(29,16),(25,26),(14,30))
    s.poly(A[5],(4,26),(6,15),(9,23),(12,12),(16,19),(23,12),(22,24),(28,17),(24,26),(14,28))
    for x,y,dx in [(6,15,2),(12,10,2),(23,11,-3),(28,17,-5)]:
        s.poly(L[4],(x,y),(x+dx+2,24),(x+dx,27))
        s.poly(L[7],(x,y),(x+dx-2,24),(x+dx,27))
        s.dash(L[9],x,y,dx,24-y)
    s.line(A[1],(4,4),(21,22),w=5)
    s.dash(A[6],4,4,16,16)
    s.dash(A[9],4,3,15,15)
    s.poly(A[3],(2,2),(8,3),(13,8),(8,8),(8,12),(3,8))
    s.poly(A[6],(2,2),(7,3),(12,7),(7,6))
    s.dash(A[8],3,2,5,2)
    s.dash(A[5],3,5,4,4)
    s.dash(B[9],5,5,7,7)
    s.poly(L[1],(10,20),(16,16),(20,10),(25,25))
    s.poly(L[5],(12,20),(17,17),(20,12),(24,24))
    s.poly(L[8],(20,12),(18,17),(24,24))
    s.line(L[9],(13,20),(17,17),(20,12))
    s.dash(L[9],18,18,6,6)
    s.line(A[3],(6,21),(12,25),(21,25),(28,21))
    s.line(A[8],(6,20),(12,24),(21,24),(27,21))
    glint(s,23,6,L,2)
    glint(s,8,24,L,1)
    s.dot(L[8],27,10)
    finish(s)


def cleric():
    s=base("spark",ink.sun)
    # Four narrow rays brighten the central sunburst.
    for side in (-1,1):
        s.dash(G[9],16+side*3,16+side*3,side*2,side*2)
        s.dash(G[9],16+side*3,16-side*3,side*2,-side*2)
        s.dot(G[7],16+side*7,15)
        s.dot(G[8],16+side*7,16)
    s.oval(G[9],16,16,3)
    s.dot(B[9],16,16)
    finish(s)

    s=base("mend",ink.heal)
    # One drop has just risen from the stopper.
    s.oval(J[2],5,6,3)
    s.oval(J[5],5,6,2)
    s.dash(J[8],4,6,1,-1)
    s.dot(J[9],4,5)
    s.dot(J[7],8,3)
    glint(s,26,7,J,3)
    s.dot(J[7],22,12)
    finish(s)

    s=Icon("ward")
    # Paired ivory feathers, a halo, and a luminous emerald escutcheon.
    for side in (-1,1):
        def p(x,y):
            return (16+side*x,y)
        s.poly(B[2],p(4,12),p(10,10),p(14,6),p(14,14),p(13,18),p(9,22),p(6,23))
        for j in range(3):
            y=7+5*j
            span=14-j
            s.poly(B[5+j],p(5,y+5),p(span-3,y+3),p(span,y),p(span-1,y+4),p(7,y+8))
            s.line(B[9],p(5,y+5),p(span-2,y+2),p(span,y))
            s.line(B[4],p(6,y+7),p(span-2,y+5),p(span-1,y+3))
    s.oval(G[4],16,5,9,3)
    s.oval(G[7],16,4,8,2)
    s.oval((0,0,0,0),16,5,6,1)
    s.dash(G[9],12,3,6)
    s.poly(T[0],(7,11),(16,7),(25,11),(24,20),(21,25),(16,30),(10,25),(8,20))
    s.poly(G[5],(7,11),(16,7),(25,11),(23,20),(21,24),(16,29),(10,24),(8,20))
    s.poly(T[3],(9,12),(16,9),(23,12),(21,20),(16,26),(11,20))
    s.poly(T[5],(9,12),(16,9),(16,26),(11,20))
    s.poly(J[6],(11,13),(16,10),(19,12),(16,17),(12,16))
    s.line(G[9],(8,17),(7,11),(16,7),(22,10))
    s.line(G[8],(8,18),(10,23),(16,28))
    s.poly(J[1],(16,10),(18,15),(22,16),(18,18),(16,23),(14,18),(10,16),(14,15))
    s.poly(J[7],(16,10),(17,15),(22,16),(17,17),(16,23),(15,17),(10,16),(15,15))
    s.dash(J[9],16,13,0,6)
    s.dash(J[9],13,16,6)
    glint(s,9,6,G,1)
    finish(s)

    s=Icon("flare")
    # Rose-violet brand with four enclosing strokes and a brilliant spear of light.
    for k in range(4):
        def uv(dx,dy):
            for _ in range(k):
                dx,dy=-dy,dx
            return 16+dx,16+dy
        s.line(A[2],uv(-11,-5),uv(-11,-9),uv(-9,-11),uv(-5,-11),w=3)
        s.line(A[5],uv(-11,-5),uv(-11,-9),uv(-9,-11),uv(-5,-11))
        s.line(A[8],uv(-11,-8),uv(-8,-11))
        s.dot(G[7],*uv(-7,-7))
        s.line(A[3],uv(-5,-5),uv(-9,-9))
        s.line(A[7],uv(-5,-5),uv(-7,-7))
    s.oval(A[1],16,16,8)
    s.ring(A[4],16,16,8)
    s.ring(A[6],16,16,7)
    s.poly(A[4],(16,1),(21,11),(30,16),(21,21),(16,30),(11,21),(2,16),(11,11))
    s.poly(A[7],(16,1),(19,13),(30,16),(19,19),(16,30),(13,19),(2,16),(13,13))
    s.poly(A[8],(16,4),(18,13),(27,16),(18,19),(16,27),(13,19),(5,16),(13,13))
    s.dash(A[9],16,2,0,25)
    s.dash(A[9],3,16,24)
    s.oval(G[5],16,16,4)
    s.gem(16,16,G,4)
    s.dash(G[9],15,14,2)
    s.dot(G[9],14,15)
    finish(s)


def duelist():
    s=base("cut",ink.dagger)
    s.line(A[4],(2,18),(5,15),(11,13))
    s.line(A[7],(3,16),(8,13))
    s.dash(A[6],3,12,6,-4)
    s.dash(A[8],6,10,3,-2)
    s.line(A[4],(14,27),(19,25),(23,23))
    s.dot(A[9],19,25)
    finish(s)

    s=Icon("pursue")
    # Forward-canted duelling blade, with two racing gold chevrons.
    for x in (3,9):
        s.poly(F[3],(x,3),(x+7,10),(x+5,14),(x+2,11),(x+3,9))
        s.line(G[7],(x,3),(x+6,10),(x+4,13))
        s.dash(G[9],x+1,5,4,4)
        s.dash(G[6],x+2,24,-1,4)
    s.poly(R[2],(2,21),(10,19),(16,23),(9,23),(4,26))
    s.poly(R[5],(2,21),(9,20),(14,22),(7,22),(5,24))
    s.line(G[5],(4,20),(11,20),(14,21))
    s.line(W[0],(3,21),(12,18),w=4)
    s.line(W[5],(3,21),(12,18),w=2)
    s.dash(G[8],3,20,8,-3)
    s.oval(G[4],3,21,2)
    s.oval(G[7],3,20,1)
    s.poly(B[1],(11,14),(20,13),(25,10),(30,5),(28,13),(23,18),(17,21),(12,22))
    s.poly(B[5],(11,15),(20,14),(26,11),(30,5),(27,14),(22,18),(14,21))
    s.poly(B[8],(12,15),(20,14),(27,10),(30,5),(26,13),(21,16),(13,18))
    s.poly(T[3],(14,18),(23,15),(28,11),(24,16),(19,19),(15,19))
    s.line(B[9],(13,15),(20,14),(26,11),(30,5))
    s.line(B[9],(15,20),(23,17),(27,13))
    s.dash(B[7],20,16,4,-2)
    s.poly(G[2],(8,11),(12,12),(15,17),(16,24),(13,26),(12,20))
    s.poly(G[5],(8,11),(12,13),(15,18),(14,24),(12,18))
    s.line(G[8],(8,11),(12,12),(15,18),(15,23))
    s.oval(G[6],12,17,3)
    s.gem(12,17,R)
    s.line(G[5],(19,23),(25,20),(28,17))
    s.dash(G[8],23,21,3,-2)
    glint(s,24,7,G,1)
    finish(s)

    s=Icon("rend")
    # Three glowing tears become broader toward the point of impact.
    for a,b,c,d in [(3,22,17,2),(5,30,25,2),(13,30,30,8)]:
        x=a+(c-a)//2
        y=b-(b-d)//2
        s.poly(R[1],(a,b),(a+1,y+3),(x-3,y-3),(c,d),(x+3,y+1),(x,y+5))
        s.poly(R[4],(a,b),(a+2,y+3),(x-2,y-3),(c,d),(x+2,y),(x-2,y+5))
        s.poly(F[6],(a,b),(x-2,y-1),(c,d),(x,y+1))
        s.line(F[9],(a+1,b-3),(x-1,y-1),(c-1,d+2))
        s.dash(F[7],a+3,b-3,3,-4)
    s.line(R[5],(2,14),(3,10),(10,4))
    s.dash(F[7],5,9,2,-2)
    s.dash(R[4],23,26,5,-6)
    s.dot(G[8],27,20)
    s.dot(F[7],5,24)
    s.dot(F[7],11,29)
    s.dot(F[8],24,13)
    glint(s,21,11,F,1)
    finish(s)

    s=Icon("flurry")
    # Two chased scimitars rotating in opposite arcs, one warm and one cool.
    for mirror in (0,1):
        def p(x,y):
            return (31-x,31-y) if mirror else (x,y)
        def line(c,*pts,w=1):
            s.line(c,*[p(x,y) for x,y in pts],w=w)
        def poly(c,*pts):
            s.poly(c,*[p(x,y) for x,y in pts])
        col=T if mirror else J
        poly(col[1],(3,18),(2,12),(5,6),(12,2),(19,2),(25,6),(28,11),(21,8),(15,8),(9,12),(7,18))
        poly(col[4],(3,17),(3,12),(6,6),(13,3),(18,3),(24,6),(28,11),(22,7),(15,7),(9,11),(6,17))
        poly(col[7],(3,16),(3,12),(6,7),(13,3),(18,3),(24,6),(13,5),(7,9))
        line(col[9],(3,14),(4,10),(7,6),(13,3),(18,3),(24,6),(28,11))
        line(col[6],(5,15),(9,10),(15,7),(19,7))
        line(W[1],(5,16),(8,22),w=3)
        line(G[6],(5,16),(8,22))
        line(G[3],(1,17),(9,14),w=3)
        line(G[8],(1,16),(9,13))
        s.gem(*p(5,15),G,2)
        line(col[6],(15,10),(20,10),(23,12))
    glint(s,16,16,J,3)
    finish(s)



def foes():
    s=base("chop",ink.axe)
    s.line(R[4],(3,22),(9,18),(12,14))
    s.line(G[6],(5,21),(8,19))
    s.dash(G[6],18,29,4,-1)
    s.dot(G[8],23,28)
    glint(s,4,10,B,1)
    finish(s)

    s=Icon("sunder")
    # A central fire-red crack leaves two pieces of blue iron armour.
    s.poly(B[1],(3,6),(15,8),(15,13),(10,16),(14,20),(11,24),(6,19),(3,14))
    s.poly(B[4],(4,7),(13,9),(14,12),(8,15),(12,20),(10,22),(6,18),(4,13))
    s.poly(B[7],(4,7),(12,10),(12,12),(8,14),(6,15))
    s.line(B[9],(3,6),(14,9))
    s.line(B[6],(3,10),(5,16),(10,22))
    s.line(B[2],(5,12),(9,12),(12,11))
    s.oval(G[6],7,10,1)
    s.dot(G[9],7,9)
    s.poly(B[1],(20,8),(28,5),(29,13),(26,21),(18,26),(19,20),(16,18),(22,13))
    s.poly(B[3],(21,9),(27,7),(27,14),(25,19),(20,24),(21,20),(18,19),(24,12))
    s.poly(B[5],(20,9),(27,6),(27,12),(23,13))
    s.line(B[7],(20,8),(28,5),(28,12))
    s.line(B[5],(28,15),(26,20),(19,25))
    s.line(B[2],(21,18),(24,16),(26,13))
    s.dot(G[7],25,9)
    s.poly(R[3],(17,1),(23,2),(17,12),(21,12),(15,18),(19,20),(11,30),(14,19),(10,16),(15,13))
    s.poly(F[6],(17,2),(21,2),(16,12),(19,13),(14,17),(17,19),(12,27),(15,19),(12,16),(16,13))
    s.line(G[9],(19,3),(15,13),(18,13),(13,16),(16,19),(12,27))
    s.dash(R[5],2,20,4,3)
    s.dash(G[7],3,22,2,2)
    s.dash(R[6],24,24,4,-3)
    s.dot(G[7],29,20)
    glint(s,17,13,F,2)
    finish(s)

    s=Icon("pin")
    # Red-fletched pinning arrow driven into a distended, rimmed bullseye.
    s.oval(B[1],15,23,13,6)
    s.oval(B[4],15,22,13,6)
    s.oval(BONE[7],15,21,12,5)
    s.oval(R[4],15,21,10,4)
    s.oval(BONE[7],15,21,7,3)
    s.oval(R[5],15,21,4,2)
    s.dash(B[6],5,26,7,2)
    s.dash(B[3],13,27,9)
    s.line(BONE[9],(4,20),(8,17),(13,16))
    s.poly(B[1],(10,13),(17,15),(21,18),(13,23))
    s.poly(B[5],(12,15),(16,16),(19,18),(13,22))
    s.poly(B[8],(12,14),(16,16),(13,22))
    s.line(W[0],(15,18),(25,4),w=5)
    s.line(W[5],(15,18),(25,4),w=3)
    s.dash(G[8],14,18,10,-14)
    s.poly(R[2],(21,10),(20,5),(25,1),(26,5),(30,5),(25,11))
    s.poly(R[5],(21,9),(21,5),(25,1),(25,5))
    s.poly(R[4],(22,10),(26,6),(29,6),(25,10))
    s.dash(R[8],21,5,4,-4)
    s.dash(G[8],22,9,4,-5)
    s.dash(G[5],17,12,3,2)
    s.dash(G[6],16,13,3,2)
    s.line(G[5],(4,10),(8,13))
    s.line(G[8],(7,7),(10,12))
    glint(s,14,21,G,2)
    finish(s)

    s=base("hex",ink.skull)
    s.line(A[6],(2,14),(2,9),(5,12))
    s.dash(A[6],24,12,3,-5)
    s.dot(A[9],22,5)
    s.poly(A[2],(13,12),(15,10),(18,12),(16,15))
    s.line(A[7],(13,12),(15,10),(18,12),(16,15),(13,12))
    s.dot(A[8],16,12)
    s.dot(A[9],11,18)
    s.dot(A[9],21,18)
    finish(s)

    s=Icon("cinder")
    # Three distinct falling fireballs in one advancing front.
    for x,y,r in [(5,14,4),(24,22,4),(12,23,6)]:
        s.poly(F[2],(x-r,y),(x-r+1,y-6),(x+1,y-8),(x+5,y-13),(x+4,y-7),
               (x+6,y-8),(x+r,y),(x+1,y+r))
        s.oval(F[3],x,y,r)
        s.poly(F[5],(x-r+1,y),(x,y-7),(x+4,y-11),(x+3,y-5),(x+5,y-6),(x+2,y+2))
        s.oval(F[6],x,y,r-1)
        s.oval(F[8],x,y+1,r-2)
        s.oval(F[9],x-1,y+1,max(1,r-3))
        s.dash(F[7],x-1,y-4,4,-5)
    s.dash(R[5],20,2,-2,6)
    s.dash(F[7],23,2,-4,9)
    s.dot(F[9],18,10)
    s.dot(G[8],4,5)
    s.dot(F[6],28,6)
    glint(s,21,29,F,1)
    finish(s)


def baron():
    s=Icon("crush")
    # A steel war hammer with gold sleeve and leather grip.
    s.line(W[0],(4,27),(21,9),w=6)
    s.line(W[4],(4,27),(21,9),w=4)
    s.dash(W[7],5,25,13,-14)
    for i in (0,2,4,6):
        s.dash(G[4],4+i,24-i,3,3)
        s.dot(G[7],4+i,24-i)
    s.oval(G[4],4,27,3)
    s.oval(G[7],3,26,2)
    s.dot(G[9],2,25)
    s.poly(B[1],(7,9),(14,1),(19,3),(29,13),(30,18),(24,24),(18,23),(8,14))
    s.poly(B[3],(8,9),(14,2),(19,4),(28,13),(29,18),(23,23),(19,22),(9,14))
    s.poly(B[6],(8,9),(14,2),(19,4),(28,13),(22,19),(18,17))
    s.poly(B[4],(11,10),(18,4),(27,13),(21,18))
    s.poly(B[7],(8,9),(14,2),(18,3),(12,11))
    s.poly(B[4],(8,9),(12,11),(11,15),(9,14))
    s.poly(B[3],(14,2),(19,3),(17,5))
    s.poly(B[5],(19,20),(27,12),(29,18),(23,23))
    s.line(B[9],(8,9),(14,2),(18,3))
    s.line(B[8],(20,18),(27,12),(28,14))
    s.line(B[1],(10,13),(18,5),(24,10),(16,18),(10,13))
    s.line(G[5],(12,15),(20,6),(24,10),(17,19),(12,15))
    s.line(G[8],(12,14),(20,6),(24,10))
    s.oval(G[4],18,12,3)
    s.gem(18,12,T)
    s.dot(G[8],21,9)
    s.line(B[2],(20,19),(20,21),(23,23))
    s.dash(B[8],23,19,4,-4)
    s.dash(B[9],22,18,3,-3)
    s.dash(T[6],7,4,-4,6)
    s.dash(T[4],8,2,-2,2)
    glint(s,25,9,T,2)
    finish(s)

    s=Icon("punish")
    # Crown of judgment over a tiny skull. A red vertical sword cuts through its brow.
    s.poly(R[2],(2,6),(9,10),(11,4),(16,9),(21,4),(23,10),(30,6),(25,19),(17,29),(8,24))
    s.poly(R[5],(2,6),(10,11),(11,6),(16,11),(21,6),(22,12),(30,6),(24,17),(17,25),(9,22))
    s.poly(R[3],(3,8),(9,10),(16,17),(23,10),(29,8),(22,21),(16,28),(10,21))
    s.poly(G[4],(6,9),(12,13),(16,6),(21,13),(26,8),(23,17),(9,17))
    s.line(G[8],(6,9),(12,13),(16,7),(21,13),(26,8))
    s.oval(BONE[0],16,19,9,7)
    s.oval(BONE[5],16,19,8,6)
    s.oval(BONE[7],15,18,7,5)
    s.box(BONE[2],12,22,20,27)
    s.box(BONE[6],12,22,19,26)
    s.poly(BONE[0],(9,17),(14,19),(14,21),(11,22),(9,21))
    s.poly(BONE[0],(18,19),(23,17),(22,21),(19,22),(18,21))
    s.dash(R[6],11,20,2)
    s.dash(R[6],19,20,2)
    s.dot(R[9],12,20)
    s.dot(R[9],20,20)
    for x in (13,16,19):
        s.dash(BONE[1],x,24,0,2)
    s.poly(R[1],(13,6),(19,6),(18,16),(16,22),(14,16))
    s.poly(R[5],(14,6),(18,6),(17,17),(16,20),(15,16))
    s.dash(G[8],16,7,0,12)
    s.dash(G[4],10,6,12)
    s.dash(G[7],11,5,10)
    s.box(G[5],15,2,17,5)
    s.gem(16,4,G,2)
    s.line(R[5],(3,17),(5,23),(9,26))
    s.line(R[6],(29,17),(26,23),(22,27))
    s.dash(G[6],6,22,2,2)
    s.dash(G[6],26,22,-2,2)
    finish(s)

    s=Icon("quake")
    # Split stone slabs lift on opposite sides of a blue shockwave.
    s.poly(B[1],(2,14),(11,15),(16,19),(21,14),(29,14),(30,23),(18,29),(11,28),(2,23))
    s.poly(B[3],(2,18),(10,18),(15,23),(22,17),(29,17),(29,22),(18,27),(11,26),(2,22))
    s.poly(B[5],(2,16),(9,15),(14,21),(9,22),(2,20))
    s.poly(B[6],(18,21),(24,14),(29,15),(29,19),(23,22))
    s.line(B[8],(3,16),(9,15),(13,20))
    s.line(B[8],(20,20),(25,15),(29,15))
    s.line(B[1],(5,21),(9,21),(11,28))
    s.line(B[1],(27,20),(22,21),(20,27))
    s.line(T[4],(9,19),(13,20),(12,24),(16,25),(16,29))
    s.line(L[8],(10,19),(14,21),(13,24),(17,25),(16,29))
    s.line(T[4],(23,18),(18,21),(20,23),(17,26))
    s.line(L[8],(22,18),(17,21),(19,23),(16,25))
    s.poly(L[2],(12,2),(20,2),(19,11),(26,8),(17,22),(6,8),(13,11))
    s.poly(L[5],(13,2),(19,2),(18,14),(24,10),(17,21),(8,10),(14,14))
    s.poly(L[8],(15,2),(17,2),(17,16),(21,13),(17,20),(11,13),(15,16))
    s.dash(L[9],16,2,0,17)
    s.poly(B[4],(2,8),(6,6),(8,10),(5,13),(2,11))
    s.poly(B[7],(2,8),(6,6),(7,8),(4,10))
    s.poly(B[4],(23,3),(28,4),(28,8),(24,8))
    s.dash(B[8],23,3,4,1)
    s.dash(T[5],11,6,-1,-3)
    glint(s,16,19,L,2)
    finish(s)



def load_jobs():
    data={}
    for job in JOBS:
        entry=(ROOT/"data"/"jobs"/(job+".tres")).read_text(encoding="utf-8")
        title=re.search(r'(?m)^name\s*=\s*"([^"]+)"',entry)[1]
        skills=json.loads(re.search(r'(?m)^skills\s*=\s*Array\[String\]\((\[.*?\])\)',entry)[1])
        data[title]=skills
    return data


def preview():
    PREVIEW.mkdir(exist_ok=True)
    font_path=next((ROOT/"asset/font").glob("unifont*.otf"))
    groups=load_jobs()
    groups={title:ids for title,ids in groups.items() if any(k in OUTPUT for k in ids)}
    for size in (28,32,51):
        cell=size+10
        title_width=66
        canvas=Image.new("RGBA",(title_width+cell*4+8,cell*len(groups)+8),"#111f34")
        draw=ImageDraw.Draw(canvas)
        font=ImageFont.truetype(str(font_path),16)
        for row,(title,keys) in enumerate(groups.items()):
            y=4+row*cell
            draw.text((8,y+cell//2),title,fill="#e4d5ad",font=font,anchor="lm")
            for i,key in enumerate(keys):
                if key not in OUTPUT:
                    continue
                x=title_width+i*cell
                canvas.alpha_composite(OUTPUT[key].resize((size,size),Image.Resampling.NEAREST),(x+5,y+5))
        canvas.save(PREVIEW/("skills_"+str(size)+".png"))
        if size==32:
            canvas.save(PREVIEW/"skills_native.png")
            canvas.resize((canvas.width*4,canvas.height*4),Image.Resampling.NEAREST).save(PREVIEW/"skills_sheet.png")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview",action="store_true")
    args=parser.parse_args()
    captain()
    ranger()
    cleric()
    duelist()
    foes()
    baron()
    assert len(OUTPUT)==24
    assert len({image.tobytes() for image in OUTPUT.values()})==len(OUTPUT)
    for name,image in OUTPUT.items():
        assert image.size==(32,32) and image.mode=="RGBA"
        assert all(not image.getpixel(pt)[3] for pt in [(0,0),(0,31),(31,0),(31,31)])
        assert len(image.getchannel("A").getcolors())==2
    OUT.mkdir(parents=True,exist_ok=True)
    for name,im in OUTPUT.items():
        stream=BytesIO()
        im.save(stream,format="PNG",optimize=True)
        path=OUT/(name+".png")
        if not path.exists() or path.read_bytes()!=stream.getvalue():
            path.write_bytes(stream.getvalue())
    if args.preview:
        preview()


if __name__=="__main__":
    main()
