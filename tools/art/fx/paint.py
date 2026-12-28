"""Hand-keyed 80x80 impact and support spell strips for the Iron Raven battle scene.

Python 3.10+ and Pillow. Run with --preview for the full contact sheet, a GIF,
and a dry fit over the actual captain on a meadow tile background.
Coordinates in the drawing code are relative to the target's chest, y down.
"""
from __future__ import annotations

import argparse
from io import BytesIO
import math
from pathlib import Path
from random import Random
from PIL import Image, ImageColor, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT/"asset"/"grove"/"fx"
PREVIEW = ROOT/".godot"
SIZE = 80
FRAMES = 8
ART = {}


def palette(spec):
    return tuple(ImageColor.getrgb("#"+color) for color in spec.split())


ICE = palette("16274b 1e447c 3163aa 407fcd 50a9e2 71d5f4 a3ecff d2fcff ecfff9 ffffff")
GOLD = palette("4f1b31 803032 b14a28 d96a20 f48d22 f9b929 ffd858 ffeb91 fff8bf fffff6")
RED = palette("531631 891736 ae1b34 d92832 f04033 ff603c ff8b44 ffb453 ffe398 fffde0")
GREEN = palette("103a42 09534a 0b7855 119a58 19c57b 39e892 65ff9d a4ffbb d9ffce f4ffed")
BLUE = palette("10265c 164795 175abd 217add 2e9af0 49bdf8 69e5fb 93faff c6fcfd f6fffc")
VIOLET = palette("1c1035 36114d 59177e 8426b2 ac37d6 d65af0 e485ff eeb4ff f9daff fff4fc")
FIRE = palette("5c1229 8b1a28 b82419 df3418 f65a18 ff8318 ffb428 ffdf48 fff497 fffff4")
BARK = palette("23172a 40212e 61302e 7d4639 a55b36 bc7b47 d49b5d e6bc74 f9d482 fff1c4")


def clip(n, low=0, high=255):
    return min(high,max(low,round(n)))


def rgba(c, alpha=255):
    return c[:3]+(clip(alpha),)


def polar(angle, radius, origin=(0,0), squash=1.):
    a=math.radians(angle)
    return origin[0]+radius*math.cos(a),origin[1]+radius*math.sin(a)*squash


def vec(a,b,t):
    return a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t


def offset(p,x,y):
    return p[0]+x,p[1]+y


class Layer:
    """Draw at native sprite resolution. A glow is a few discrete coverage levels."""
    def __init__(self):
        self.im=Image.new("RGBA",(SIZE,SIZE))
        self.pen=ImageDraw.Draw(self.im)

    def pt(self,p):
        return (round(40+p[0]),round(40+p[1]))

    def dot(self,c,p):
        self.pen.point(self.pt(p),c)

    def line(self,c,*pts,w=1):
        self.pen.line([self.pt(p) for p in pts], c, width=max(1,round(w)))

    def poly(self,c,*pts):
        self.pen.polygon([self.pt(p) for p in pts],c)

    def oval(self,c,p,rx,ry=None):
        if ry is None:
            ry=rx
        self.pen.ellipse([self.pt(offset(p,-rx,-ry)),self.pt(offset(p,rx,ry))],c)

    def arc(self,c,p,rx,ry,a,b,w=1):
        if b < a:
            b+=360
        count=max(2,math.ceil((b-a)*max(rx,ry)/47))
        pts=[(p[0]+rx*math.cos(math.radians(a+(b-a)*i/count)),
              p[1]+ry*math.sin(math.radians(a+(b-a)*i/count))) for i in range(count+1)]
        self.line(c,*pts,w=w)

    def glow(self,p,rx,ry,pal,alpha,idx=4):
        for f,a in ((1,.16),(.81,.26),(.61,.47),(.42,.75),(.22,1)):
            self.oval(rgba(pal[idx],alpha*a),p,rx*f,ry*f)

    def spark(self,p,pal=GOLD,size=3,alpha=255,slant=0):
        if size <= 1:
            self.dot(rgba(pal[8],alpha),p)
            return
        self.line(rgba(pal[4],alpha*.75),offset(p,-size,0),offset(p,size,0))
        self.line(rgba(pal[5],alpha),offset(p,-slant,-size-1),offset(p,slant,size+1))
        if size >= 3:
            self.poly(rgba(pal[7],alpha),offset(p,-size*.56,0),offset(p,0,-size*.68),
                      offset(p,size*.56,0),offset(p,0,size*.68))
        self.line(rgba(pal[9],alpha),offset(p,0,-1),offset(p,0,1))
        if size >= 4:
            self.line(rgba(pal[9],alpha),offset(p,-1,0),offset(p,1,0))

    def shard(self,a,b,halfwidth,pal,alpha=255,hot=8):
        dx,dy=b[0]-a[0],b[1]-a[1]
        d=math.hypot(dx,dy) or 1
        nx,ny=-dy*halfwidth/d,dx*halfwidth/d
        mid=vec(a,b,.36)
        self.poly(rgba(pal[max(0,hot-4)],alpha),a,offset(mid,nx,ny),b,offset(mid,-nx,-ny))
        self.poly(rgba(pal[max(0,hot-2)],alpha),vec(a,b,.16),offset(mid,-nx,-ny),b)
        self.line(rgba(pal[hot],alpha),vec(a,b,.22),vec(a,b,.82))

    def plus(self,p,pal,size,alpha):
        cx,cy=p
        if size<=1:
            self.spark(p,pal,1,alpha)
            return
        for pad,ink in ((1,2),(0,6)):
            w=1+pad*2 if size<=3 else 3+pad*2
            self.line(rgba(pal[ink],alpha),(cx,cy-size-pad),(cx,cy+size+pad),w=w)
            self.line(rgba(pal[ink],alpha),(cx-size-pad,cy),(cx+size+pad,cy),w=w)
        self.line(rgba(pal[9],alpha),(cx,cy-size+1),(cx,cy+size-1))
        self.line(rgba(pal[9],alpha),(cx-size+1,cy),(cx+size-1,cy))

    def over(self,layer):
        self.im.alpha_composite(layer.im)

    def finish(self):
        return self.im


def sweep(s,points,t0,t1,width,pal,alpha,highlight=9):
    """A tapered crescent follows the exact cubic path of a keyed weapon swing."""
    if t1<=t0 or alpha<=0 or width<=0:
        return
    a,b,c,d=points
    def curve(t):
        ab,bc,cd=vec(a,b,t),vec(b,c,t),vec(c,d,t)
        return vec(vec(ab,bc,t),vec(bc,cd,t),t)
    count=max(6,round(70*(t1-t0)))
    def edge(i,scale):
        u=i/count
        t=t0+(t1-t0)*u
        p=curve(t)
        p1,p2=curve(t-.001),curve(t+.001)
        dx,dy=p2[0]-p1[0],p2[1]-p1[1]
        length=math.hypot(dx,dy) or 1
        w=width*math.sin(math.pi*u)**.78*(.62+.82*u)*scale
        return offset(p,-dy/length*w,dx/length*w)
    for l,r,index,brightness in [(-1,1,3,.60),(-.8,.8,5,.92),(-.65,.3,7,1),(-.48,.09,9,1)]:
        path=[edge(i,l) for i in range(count+1)]+[edge(i,r) for i in range(count,-1,-1)]
        s.poly(rgba(pal[min(highlight,index)],alpha*brightness),*path)
    s.line(rgba(pal[highlight],alpha),*[edge(i,-.63) for i in range(count//4,count+1)])


def flight(s,k,angles,pal,*,start=2,radii=(28,34),gravity=0,center=(0,0),seed=47):
    r=Random(seed)
    for angle in angles:
        speed=r.uniform(*radii)
        delay=r.choice([0,0,0,1])
        age=k-start-delay
        bright=r.choice([7,8,9])
        if age<0 or age>5:
            continue
        life=age/5
        distance=speed*(.13+.87*(1-(1-life)**2.2))
        total=8.5*(1-life)+1
        a=polar(angle, max(0,distance-total),center)
        b=polar(angle,distance,center)
        a,b=offset(a,0,gravity*life*life),offset(b,0,gravity*life*life)
        alpha=[255,255,239,194,135,72][age]
        if max(abs(b[0]),abs(b[1]))>37:
            continue
        if age<4:
            s.shard(a,b,max(.55,1.6-1.2*life),pal,alpha,bright)
        else:
            s.dot(rgba(pal[bright-1],alpha),b)
        if age in (1,2,3,4) and (angle%3):
            s.dot(rgba(pal[5],alpha*.8),offset(a,1,-1))


def flash(s,p,pal,k,angles,scale=1):
    """Pigment shifts from orange rim to a white core and peels away in two frames."""
    if k<0 or k>2:
        return
    gain=[1,.74,.48][k]*scale
    inner=[0,4,9][k]*scale
    opacity=[255,213,128][k]
    for angle,length in angles:
        end=length*gain + inner
        s.shard(polar(angle,inner,p),polar(angle,end,p),gain*2.8,pal,opacity,9)
    if k==0:
        s.oval(pal[7],p,5*scale)
        s.oval(pal[9],p,3.3*scale)
        s.spark(p,pal,8*scale,255)


def slash(k):
    s=Layer()
    p=[(-15,-34),(-17,-10),(8,12),(36,8)]
    early=[0,0,0,.14,.36,.61,.77,.94][k]
    late=[.13,.43,.81,1,1,1,1,1][k]
    strength=[3,6,7,6,4,2,1,.5][k]
    alpha=[166,236,255,248,194,133,91,46][k]
    if k in (1,2,3,4):
        s.glow((0,0),24,17,ICE,[0,64,220,126,63][k])
    for dx,dy,pal in [(-7,5,BLUE),(1,-5,ICE)]:
        shifted=[offset(a,dx,dy) for a in p]
        sweep(s,shifted,early+.03,late-.16,strength*.19,pal,alpha*.72)
    sweep(s,[(-21,-26),(-18,0),(-3,15),(31,17)],
          max(0,early-.14),late-.13,strength*.38,BLUE,alpha*.9,7)
    sweep(s,p,early,late,strength,ICE,alpha)
    if k<=3:
        s.spark([(-14,-25),(-5,-6),(19,8),(32,8)][k],ICE,[2,3,4,2][k],alpha)
    flash(s,(0,0),GOLD,k-2,[(-79,14),(-27,12),(97,16),(148,13)],.95)
    flight(s,k,[-165,-118,-95,-69,-31,-17,5,53,71,101,128,158],GOLD,gravity=5)
    if k in (3,4,5):
        s.spark((19+k,-17+2*k),GOLD,6-k,239-(k-3)*55)
        s.spark((-19-k,8+k),ICE,6-k,232-(k-3)*40)
    return s.finish()


def crush(k):
    s=Layer()
    a=[92,174,255,253,228,173,113,56][k]
    if k<=1:
        for angle in [-158,-105,-21,63,122]:
            s.shard(polar(angle,15-5*k),polar(angle,8-6*k),1.3,GOLD,a,7)
        s.spark((0,0),GOLD,2+2*k,a)
        return s.finish()
    j=k-2
    s.glow((0,1),[20,30,32,31,29,25][j],[20,26,25,23,22,20][j],GOLD,a*.82)
    r=[8,15,20,24,27,28][j]
    for angle in [0,62,119,184,237,301]:
        span=[55,51,42,32,21,11][j]
        s.arc(rgba(RED[4],a*.86),(0,1),r+1,(r+1)*.78,angle+j*3,angle+span+j*3,3 if j<3 else 2)
        s.arc(rgba(GOLD[6],a),(0,0),r,r*.78,angle+j*3,angle+span+j*3,2 if j<3 else 1)
        s.arc(rgba(GOLD[8],a),(0,0),r-1,(r-1)*.78,angle+6+j*3,angle+span+j*3)
    if j<3:
        rays=[(-164,24),(-132,15),(-109,27),(-78,14),(-46,25),(-18,12),
              (6,28),(37,16),(69,24),(100,12),(132,24),(159,14)]
        for rad,col in [(1,3),(.83,5),(.64,7),(.4,9)]:
            pts=[]
            for angle,length in rays:
                pts.append(polar(angle,length*rad*(.86+j*.11),squash=.91))
                pts.append(polar(angle+11,(8-j)*rad))
            if j==0:
                s.poly(GOLD[col],*pts)
        flash(s,(0,0),GOLD,j,rays)
    flight(s,k,[-171,-144,-117,-72,-36,-12,13,38,63,95,116,135,153],GOLD,
           radii=(27,36),gravity=4)
    for angle in [-157,-110,-57,20,54,118,172]:
        p=polar(angle,18+j*3.3)
        if j in (1,2,3):
            s.shard(offset(p,-1,2),offset(p,2,-1),1.7,RED,a,6)
        if j in (2,3,4):
            s.spark(p,GOLD,5-j,a)
    return s.finish()


def pierce(k):
    s=Layer()
    if k<=1:
        front=[-16,1][k]
        s.shard((-37,2),(front,0),2.2,GOLD,[166,242][k],9)
        s.line(rgba(GOLD[6],161),(-31,-3),(front-5,-3))
        s.line(rgba(ICE[7],163),(-35,5),(front-14,4))
        s.spark((front,0),GOLD,k+2,[180,248][k])
        return s.finish()
    j=k-2
    a=[255,251,199,145,92,50][j]
    if j < 4:
        s.glow((0,0),[24,29,25,17][j],14,GOLD,a*.78)
    r=[4,6,8,10,12,14][j]
    for x in [0,6]:
        s.arc(rgba(GOLD[5],a*.79),(x+3*j-2,0),r,r*1.73,118+j*5,237-j*6,2 if not j else 1)
        s.arc(rgba(GOLD[8],a),(x+3*j-2,0),r+1,r*1.7,136+j*4,220-4*j)
    s.shard(([-31,-19,-7,6,16,27][j],1),([17,27,32,34,35,36][j],-1),
            [3.6,3,1.8,1,.7,.5][j],GOLD,a)
    if j<3:
        s.shard((-14+6*j,-3),(13+7*j,-6),1.2,ICE,a,9)
        s.shard((-10+7*j,4),(15+7*j,6),1.1,GOLD,a,8)
    flash(s,(1,0),GOLD,j,[(-85,15),(-44,21),(-23,18),(15,20),(36,16),(82,13),(150,12),(-130,11)],.84)
    flight(s,k,[-138,-112,-84,-51,-35,-22,-9,5,16,30,49,68,128,153],GOLD,radii=(23,35),seed=42,gravity=3)
    if j in (1,2,3,4):
        s.spark((18+j*2,-8-j),GOLD,5-j,a)
        s.spark((11+j,13+j),ICE,4-j,a)
    return s.finish()


def combo(k):
    s=Layer()
    cuts=[([(-35,10),(-8,12),(17,-7),(17,-33)],0),
          ([(-18,-32),(-19,-9),(8,14),(35,12)],2)]
    if k in (1,2,3,4):
        s.glow((0,0),21,22,RED,173 if k in (2,4) else 96)
    for idx,(curve,delay) in enumerate(cuts):
        j=k-delay
        if j<0 or j>5:
            continue
        start=[0,0,0,.26,.51,.82][j]
        end=[.20,.53,.88,1,1,1][j]
        width=[2,5,7,5,2,1][j]
        a=[154,238,255,226,170,70][j]
        # Two narrow crimson streamers peel away from the swept gold edge.
        trail=[(-32,19),(-6,26),(21,-5),(21,-27)] if idx==0 else [(-26,-28),(-22,1),(-1,18),(35,22)]
        fine=[offset(p,-2,5) for p in trail]
        sweep(s,trail,max(0,start-.22),end-.12,width*.52,RED,a,5)
        sweep(s,fine,max(0,start-.27),end-.17,width*.21,RED,a*.92,6)
        sweep(s,curve,start,end,width,GOLD,a)
        flash(s,(0,0),GOLD,j-2,[(-90,15),(-12,18),(83,14),(173,15)],.81)
    flight(s,k,[-125,-68,-29,11,65,107,151,178],RED,radii=(24,32),gravity=5)
    flight(s,k,[-144,-95,-51,-18,27,51,83,135],GOLD,start=4,radii=(23,34),gravity=2)
    return s.finish()


def ring(s,y,radius,pal,alpha,turn,*,tilt=.4,coverage=1,slices=4):
    """A segmented elliptical spell ring, with bright traveling leading edges."""
    for k in range(slices):
        angle=turn+360*k/slices
        length=(360/slices-5)*coverage
        if length<2:
            continue
        front=angle+length
        s.arc(rgba(pal[2],alpha*.79),(0,y+1),radius,radius*tilt,angle,front,3 if coverage>.65 else 2)
        s.arc(rgba(pal[5],alpha),(0,y),radius,radius*tilt,angle,front,2 if coverage>.6 else 1)
        s.arc(rgba(pal[7],alpha),(0,y),radius,radius*tilt,angle+length*.36,front)
        s.arc(rgba(pal[9],alpha),(0,y),radius,radius*tilt,front-length*.22,front)
        tip=polar(front,radius,(0,y),tilt)
        s.dot(rgba(pal[9],alpha),offset(tip,0,-1))


def heal(k):
    s=Layer()
    power=[.28,.65,.92,1,.92,.78,.55,.20][k]
    radius=[10,15,19,22,23,24,25,26][k]
    turn=-88+31*k
    coverage=[.33,.64,.91,1,.81,.57,.34,.12][k]
    s.glow((0,11-k*2),22,26,GREEN,133*power,4)
    s.glow((0,12),radius+6,11,GREEN,177*power,5)
    # Two green-gold concentric circles about the target's feet.
    ring(s,13,radius,GREEN,255*power,turn,coverage=coverage)
    ring(s,13,radius-5,GREEN,188*power,-turn,coverage=coverage*.87,tilt=.39,slices=3)
    for d in range(0,360,60):
        x,y=polar(d+turn,radius,(0,13),.4)
        if k in (1,2,3,4,5):
            h=3+((d//60+k*3)%4)*2
            s.line(rgba(GREEN[5],80*power),(x,y-2),(x,y-h))
            s.line(rgba(GREEN[8],144*power),(x,y),(x,y-3))
    # A rising ribbon catches a few highlights behind the cross.
    if k in range(1,7):
        y=15-(k-1)*6
        r=16+k
        for j in (0,1):
            a=turn+180*j
            pts=[]
            for i in range(24):
                t=i/23
                x,z=polar(a+115*t,r,squash=.32)
                pts.append((x,y+z-t*7))
            s.line(rgba(GREEN[4],120*power),*pts,w=2)
            s.line(rgba(GREEN[8],211*power),*pts[8:])
            s.spark(pts[-1],GREEN,2,220*power)
    # Crosses climb in independent lanes, blinking out at the top.
    for x,start,ys,h,size,phase in [
        (-13,0,9,37,3,.3),(11,1,12,39,4,.7),(1,1,11,28,5,1.2),(-21,2,7,29,2,2),
        (20,3,7,27,3,1.9),(-9,2,15,31,2,.6),(7,3,17,28,2,1.2)
    ]:
        age=k-start
        if age<0 or age>6:
            continue
        t=age/6
        p=(x+2*math.sin(k*.71+phase),ys-h*t)
        size=max(1,round(size*[.4,.8,1,1,.91,.65,.35][age]))
        s.plus(p,GREEN,size,min(1,power*1.35)*[108,229,255,252,218,164,66][age])
    for j in range(12):
        age=(j+k)%7
        if age>4:
            continue
        a=j*137+k*13
        x,y=polar(a,13+(j*17)%13,(0,9-5*age),.42)
        s.spark((x,y),GREEN,1+int(age==2),power*[136,180,236,194,121][age])
    return s.finish()


def ward(k):
    s=Layer()
    gain=[.16,.48,.95,1,.85,.61,.36,.14][k]
    span=[.45,.72,.93,1,1.03,1.11,1.23,1.32][k]
    a=255*gain
    r=20*span
    center=(0,-1)
    s.glow(center,31,31,BLUE,70*gain,4)
    hexagon=[polar(i,r,center,1.12) for i in (-90,-30,30,90,150,210)]
    if k in range(1,6):
        glass=Layer()
        glass.poly(rgba(BLUE[3],38*gain),*hexagon)
        for i in range(6):
            v=hexagon[i]
            w=hexagon[(i+1)%6]
            glass.poly(rgba(BLUE[5],(127 if i%2 else 75)*gain),v,w,vec(center,w,.81),vec(center,v,.81))
        s.over(glass)
    # Luminous hexagon splits into six escaping segments in the outgoing frames.
    for i in range(6):
        v=hexagon[i]
        w=hexagon[(i+1)%6]
        coverage=[.2,.63,.91,1,.94,.74,.47,.2][k]
        first,last=vec(v,w,(1-coverage)*.5),vec(v,w,1-(1-coverage)*.5)
        s.line(rgba(BLUE[3],a*.86),first,last,w=4)
        s.line(rgba(BLUE[6],a),first,last,w=2)
        s.line(rgba(BLUE[9],a),vec(first,last,.3),last)
        s.line(rgba(BLUE[5],a*.93),vec(center,first,.79),vec(center,last,.79))
        if k in range(1,6):
            s.spark(v,BLUE,2+int((i+k)%3==0),a)
    # Small glass kite with a gold crest.
    if k<6:
        scale=span
        def q(x,y):
            return x*scale,y*scale-1
        shield=[q(0,-12),q(10,-8),q(9,2),q(6,7),q(0,13),q(-6,7),q(-9,2),q(-10,-8)]
        glass=Layer()
        glass.poly(rgba(BLUE[1],62*gain),*shield)
        glass.poly(rgba(BLUE[5],54*gain),q(0,-11),q(-9,-8),q(-8,2),q(-5,6),q(0,12))
        glass.line(rgba(BLUE[4],a*.75),*shield,shield[0],w=3)
        glass.line(rgba(BLUE[8],a),*shield,shield[0])
        glass.line(rgba(BLUE[9],a),q(-9,0),q(-10,-8),q(0,-12))
        glass.line(rgba(GOLD[7],a),q(0,-7),q(0,8))
        glass.line(rgba(GOLD[9],a),q(-5,-1),q(0,-6),q(5,-1),q(0,4),q(-5,-1))
        s.over(glass)
        if k in (2,3):
            s.spark(q(0,-1),BLUE,3,a)
    for j in range(10):
        angle=j*36-15+4*k
        d=r+4+((j*5+3*k)%7)
        p=polar(angle,d,center)
        if j%2:
            s.spark(p,BLUE,2 if j%3 else 3,a*.9)
        else:
            s.shard(polar(angle,d-4,center),p,.9,BLUE,a*.78)
    if 2<=k<=5:
        s.spark((-14+7*(k-2),-11-2*(k-2)),BLUE,4,a)
    return s.finish()


def hex_spell(k):
    s=Layer()
    pal=VIOLET
    gain=[.28,.63,.91,1,.92,.75,.52,.22][k]
    a=255*gain
    r=[10,14,19,21,22,24,26,27][k]
    turn=25*k
    s.glow((0,0),31,28,pal,113*gain)
    ring(s,13,r,pal,a,turn,coverage=[.22,.51,.74,.96,.79,.55,.39,.16][k])
    # Floating dark shards and curling purple trails.
    for j in range(5):
        angle=j*72+turn
        size=r+2+(j%2)*4
        cx,cy=polar(angle,size,squash=.90)
        for d in range(14):
            t=1-d/14
            x,y=polar(angle-46*t,size-6*t,squash=.90)
            s.dot(rgba(pal[5],a*(1-t)),(x,y))
        s.poly(rgba(pal[0],a),(cx,cy-4),(cx+3,cy),(cx,cy+4),(cx-3,cy))
        s.line(rgba(pal[5],a),(cx-3,cy),(cx,cy-4),(cx+3,cy))
        s.line(rgba(pal[8],a),(cx-1,cy),(cx,cy-2))
    # Four severed orbital segments surrounding the runic eye.
    if k>=1:
        for d in (-42,48,138,228):
            start=d-turn*.7
            end=start+min(72,15+80*gain)
            s.arc(rgba(pal[1],a*.92),(0,-3),r*.78,r*.78,start,end,3)
            s.arc(rgba(pal[5],a),(0,-3),r*.78,r*.78,start,end)
            s.arc(rgba(pal[7],a),(0,-3),r*.68,r*.68,start+10,end-20)
            p=polar(start,r*.78,(0,-3))
            s.spark(p,pal,2,a)
    if k in range(1,7):
        # An eye drawn as a separate layer so translucent, empty areas reveal the unit.
        glyph=Layer()
        h=[0,1,3,6,5,4,2,0][k]
        y=-3
        eye=[(-11,y),(-5,y-h),(5,y-h),(11,y),(5,y+h),(-5,y+h),(-11,y)]
        glyph.poly(rgba(pal[0],168*gain),*eye)
        glyph.line(rgba(pal[2],a),*eye,w=3)
        glyph.line(rgba(pal[7],a),*eye)
        glyph.poly(rgba(pal[4],a),(0,y-h),(4,y),(0,y+h),(-4,y))
        glyph.line(rgba(pal[9],a),(0,y-h),(0,y+h))
        for sign in (-1,1):
            glyph.line(rgba(pal[6],a),(-5,y+sign*(h+3)),(0,y+sign*(h+8)),(5,y+sign*(h+3)))
            glyph.dot(rgba(pal[9],a),(0,y+sign*(h+8)))
        s.over(glyph)
    for j in range(17):
        x,y=polar(j*137-21*k,r+(j%5),squash=.86)
        y-=((j*10+k*3)%9)
        s.spark((x,y),pal,2 if (j+k)%5==0 else 1,a)
    return s.finish()


def flare(k):
    s=Layer()
    gain=[.27,.67,1,1,.88,.67,.37,.15][k]
    a=255*gain
    top=-37
    bottom=[-24,-10,5,16,18,18,19,20][k]
    width=[2,4,6,8,6,4,2,1][k]
    s.glow((0,bottom-3),22,min(16,35+bottom),GOLD,gain*173)
    for offset_x,scale in [(-14,.18),(11,.23),(-8,.34),(17,.15)]:
        h=(bottom-top)*(.53+.46*math.sin(offset_x*3+k*.7)**2)
        top_y=-35+max(k-3,0)*5+(offset_x%3)
        base=min(bottom,top_y+h)
        s.shard((offset_x+2,top_y),(offset_x,base),max(.55,width*scale),GOLD,a*.68,7)
    # Column tapers from a bright core at impact, fading at the top of the cell.
    for dy in range(top,bottom+1):
        z=(dy-top)/(bottom-top)
        factor=min(1,max(0,(dy-top)/9))*min(1,(dy+40)/8)
        w=width*(.5+.5*z)
        for edge,col,power in ((1.9,4,.33),(1.3,6,.54),(.75,7,.71),(.43,9,1)):
            s.line(rgba(GOLD[col],a*factor*power),(-w*edge,dy),(w*edge,dy))
    if k>=2:
        radius=[8,14,20,24,26,28][k-2]
        ring(s,14,radius,GOLD,a,k*13,tilt=.36,coverage=[.50,.92,1,.78,.50,.23][k-2])
    c=(0,[-25,-12,0,1,3,4,3,2][k])
    size=[3,5,12,15,11,8,4,2][k]
    for angle in [0,90,180,270]:
        d=size*(1.37 if angle%180==0 else 1)
        s.shard(c,polar(angle,d,c),max(1,d*.16),GOLD,a,9)
    s.spark(c,GOLD,size*.73,a)
    if k in (2,3,4):
        for angle in (45,135,225,315):
            s.shard(c,polar(angle,size*.78,c),1.5,GOLD,a,8)
    for j in range(13):
        x=(j*7)%43-21
        y=-30+(j*31+k*6)%48
        if abs(x)<width+2 and y<bottom:
            continue
        s.spark((x,y),GOLD,1+int((j+k)%3==0),a*.91)
    return s.finish()



def tongue(s,foot,height,width,lean,pal,power,waver=0):
    """A billowing flame with distinct red rim, orange belly, and yellow lick."""
    x,y=foot
    def p(dx,dy,scale):
        return x+lean*dy*scale + dx*width*scale,y-dy*height*scale
    for scale,index,alpha in [(1,2,.91),(.91,4,1),(.76,5,1),(.60,7,1),(.37,8,1)]:
        side=waver*(1.1-scale)
        shape=[(-.06,-.03),(-.72,.06),(-1,.22),(-.9,.42),(-.68,.53),(-.71,.74),
               (-.25,.59),(-.13+side,.76),(-.19+side,.86),(.06,1),
               (.35+side,.84),(.47+side,.69),(.29,.50),(.65,.56),(.75,.67),
               (.74,.50),(.89,.34),(.99,.21),(.71,.08),(.35,0)]
        s.poly(rgba(pal[index],alpha*power),*[p(dx,dy,scale) for dx,dy in shape])
    if height>=10:
        s.line(rgba(pal[9],power),p(-.23,.10,.78),p(0,.19,.77),p(.07,.30,.78))


def flame(k):
    s=Layer()
    power=[.43,.76,1,1,.91,.73,.50,.23][k]
    a=255*power
    if k<2:
        s.glow((0,0),11+5*k,11+5*k,FIRE,a*.91)
        for j in range(6):
            angle=j*60+23*k
            s.shard(polar(angle,15-5*k),polar(angle,8-5*k),2,FIRE,a,7)
        tongue(s,(0,5),10+6*k,4+2*k,2-4*k,FIRE,a,.5)
        s.spark((0,0),GOLD,3+3*k,a)
        return s.finish()
    j=k-2
    s.glow((0,-1),[22,32,34,34,32,28][j],[20,32,30,28,25,20][j],FIRE,a*.80,4)
    radius=[8,15,21,25,28,30][j]
    ring(s,10,radius,FIRE,a,26*k,tilt=.36,coverage=[.54,.96,.68,.47,.29,.14][j])
    # The central blast dissipates quickly. Outlying tongues rise into an open ring.
    if j<4:
        tongue(s,(-1,[8,7,1,-7][j]),[23,36,29,19][j],[10,11,7,4][j],
               [-2,3,-3,3][j],FIRE,a,[-.2,.58,-.5,.35][j])
    for sign in (-1,1):
        odd=sign>0
        h=([17,26,24,16,11,5] if odd else [14,23,22,17,8,4])[j]
        w=[6,8,8,6,4,2][j]
        x=sign*[8,12,16,20,23,25][j]
        y=[8,8,6,1,-6,-12][j]+int(odd)*2
        tongue(s,(x,y),h,w,sign*[4,8,6,4,0,2][j],FIRE,a,sign*.67)
        if j>=1:
            foot=(sign*[10,12,19,25,27,29][j],[8,12,11,9,3,-1][j]+int(odd))
            tongue(s,foot,[5,12,13,10,6,3][j],[4,6,6,4,3,1][j],sign*[0,8,6,4,3,1][j],FIRE,a*.91)
    if j==0:
        flash(s,(0,0),GOLD,0,[(-147,19),(-95,22),(-25,21),(14,22),(90,15),(156,20)])
    if j==1:
        tongue(s,(3,9),15,8,-6,FIRE,232)
        s.spark((-2,-2),GOLD,6,254)
    if j>=2:
        for i in range(4):
            x=(-1 if i%2 else 1)*(7+i*3)
            y=-12-(j-2)*4-i*2
            s.shard((x,y+5-j),(x+2,y-1),max(.6,2-j*.25),FIRE,a,7)
    flight(s,k,[-167,-143,-122,-102,-71,-46,-20,7,29,60,112,146],FIRE,radii=(23,34),gravity=1,seed=591)
    for i in range(12):
        if (i+j)%3==1:
            continue
        z=(i*3+7*j)%34
        x=((i*23+2*j)%49)-24
        y=6-z
        s.line(rgba(FIRE[6],a),(x,y),(x+1,y-2))
        s.dot(rgba(FIRE[8],a),(x+1,y-2))
    return s.finish()



def arrow():
    im=Image.new("RGBA",(28,9))
    d=ImageDraw.Draw(im)
    d.line((1,4,25,4), BARK[1], width=3)
    d.line((2,4,21,4), BARK[6])
    d.line((9,3,19,3), BARK[8])
    d.polygon([(0,1),(6,1),(10,4),(6,7),(0,7),(3,4)],BLUE[0])
    d.polygon([(1,2),(5,2),(9,4),(5,4)],BLUE[6])
    d.polygon([(1,6),(5,6),(8,4),(5,4)],BLUE[3])
    d.line((1,1,5,1),BLUE[8])
    d.line((3,4,9,4),BARK[5])
    d.polygon([(18,0),(27,4),(18,8),(20,5),(20,3)],ICE[0])
    d.polygon([(19,1),(26,4),(21,4)],ICE[8])
    d.polygon([(19,7),(26,4),(21,4)],ICE[4])
    d.line((21,4,27,4),ICE[9])
    d.line((19,1,21,3),ICE[5])
    d.line((21,2,24,3),ICE[9])
    d.line((20,6,23,5),ICE[6])
    d.line((3,1,5,3),BLUE[4])
    d.line((4,6,6,5),BLUE[5])
    for x in (10,17):
        d.line((x,3,x,5),GOLD[4])
        d.point((x,3),GOLD[8])
    return im


def board_preview():
    # Optional dry fit. The character itself stays out of the exported FX.
    source=ROOT/"asset/iron/cast/captain.png"
    if not source.is_file():
        return
    actor=Image.open(source).convert("RGBA")
    actor.thumbnail((38,38),Image.Resampling.LANCZOS)
    tiles=[Image.open(p).convert("RGBA") for p in sorted((OUT.parent/"tiles").glob("grass_*.png"))]
    if not tiles:
        return
    meadow=Image.new("RGBA",(240,240),"#a0c367")
    for row in range(-1,20):
        for col in range(-1,6):
            tile=tiles[(row*7+col*3)%len(tiles)]
            meadow.alpha_composite(tile,(48*col+24*(row%2),12*row))
    contact=Image.new("RGBA",(80*8,80*len(ART)))
    fit=[]
    for k in range(FRAMES):
        page=meadow.copy()
        pen=ImageDraw.Draw(page)
        for j,strip in enumerate(ART.values()):
            x,y=40+80*(j%3),40+80*(j//3)
            pen.ellipse((x-13,y+10,x+13,y+20),"#69864d")
            pen.ellipse((x-10,y+12,x+10,y+18),"#3b5947")
            page.alpha_composite(actor,(x-actor.width//2,y+16-actor.height))
            frame=strip.crop((k*SIZE,0,(k+1)*SIZE,SIZE))
            page.alpha_composite(frame,(x-40,y-40))
            contact.alpha_composite(page.crop((x-40,y-40,x+40,y+40)),(80*k,80*j))
        fit.append(page.resize((720,720),Image.Resampling.NEAREST))
    fit[0].save(PREVIEW/"fx_cast.gif",save_all=True,append_images=fit[1:],duration=[60]*7+[220],loop=0)
    fit[3].save(PREVIEW/"fx_impact.png")
    contact.resize((contact.width*2,contact.height*2),Image.Resampling.NEAREST).save(PREVIEW/"fx_test.png")


def preview():
    PREVIEW.mkdir(exist_ok=True)
    all_frames=Image.new("RGBA",(8*SIZE,len(ART)*SIZE),"#172940")
    frames=[]
    for row,(name,strip) in enumerate(ART.items()):
        all_frames.alpha_composite(strip,(0,row*SIZE))
    all_frames.resize((all_frames.width*2,all_frames.height*2),Image.Resampling.NEAREST).save(PREVIEW/"fx_sheet.png")
    for k in range(FRAMES):
        page=Image.new("RGBA",(3*SIZE,3*SIZE),"#172940")
        for j,strip in enumerate(ART.values()):
            page.alpha_composite(strip.crop((SIZE*k,0,SIZE*(k+1),SIZE)),(SIZE*(j%3),SIZE*(j//3)))
        frames.append(page.resize((720,720),Image.Resampling.NEAREST))
    frames[0].save(PREVIEW/"fx_preview.gif", save_all=True, append_images=frames[1:],loop=0,duration=[60]*7+[200],optimize=True)
    board_preview()


def save(image,path):
    stream=BytesIO()
    image.save(stream,format="PNG",optimize=True)
    if not path.exists() or path.read_bytes()!=stream.getvalue():
        path.write_bytes(stream.getvalue())


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview",action="store_true")
    args=parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    for fn in (slash,crush,pierce,heal,ward,hex_spell,flare,flame,combo):
        strip=Image.new("RGBA",(SIZE*FRAMES,SIZE))
        seen=set()
        energy=[]
        for k in range(FRAMES):
            frame=fn(k)
            # End on a thin afterglow, even when the combo's second hit lands late.
            gain=([1]*6+[.76,.31] if fn==combo else [1]*6+[.92,.66])[k]
            if gain < 1:
                frame.putalpha(frame.getchannel("A").point(lambda v: round(v*gain)))
            energy.append(sum(n*v for n,v in frame.getchannel("A").getcolors()))
            bounds=frame.getbbox()
            assert bounds and bounds[0]>0 and bounds[1]>0 and bounds[2]<SIZE and bounds[3]<SIZE, (fn,k,bounds)
            seen.add(frame.tobytes())
            strip.alpha_composite(frame,(SIZE*k,0))
        assert len(seen)==FRAMES, f"Duplicate pose in {fn.__name__}"
        assert 2<=energy.index(max(energy))<=4, f"Check impact timing of {fn.__name__}"
        assert energy[-1]<max(energy)*.14, f"Check fade of {fn.__name__}"
        name=fn.__name__.removesuffix("_spell")
        ART[name]=strip
        save(strip,OUT/(name+".png"))
    save(arrow(),OUT/"arrow.png")
    if args.preview:
        preview()


if __name__=="__main__":
    main()
