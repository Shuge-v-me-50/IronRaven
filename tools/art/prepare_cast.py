"""从 artwork 的两张原始角色图集重建棋子、肖像、徽记和主界面。全程离线。"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont
import numpy as np

OUT=Path(__file__).resolve().parents[2]/"asset"/"iron"
NAMES="captain ranger cleric duelist raider bowman hexer baron".split()
L=Image.Resampling.LANCZOS

def pieces():
    folder=OUT.parents[1]/"artwork"
    src=Image.open(folder/"pieces.png").convert("RGBA")
    heads=Image.open(folder/"faces.png").convert("RGB")
    (OUT/"minis").mkdir(exist_ok=True,parents=True)
    (OUT/"cast").mkdir(exist_ok=True,parents=True)
    (OUT/"faces").mkdir(exist_ok=True,parents=True)
    for i, name in enumerate(NAMES):
        x=([0,435,887,1320,1774] if i<4 else [0,450,862,1298,1774])
        art=src.crop((x[i%4],(i//4)*444,x[i%4+1],(i//4+1)*444))
        a=np.asarray(art).copy()
        a[:,:,3]=np.clip((a[:,:,3].astype(float)-56)*1.44,0,255)
        art=Image.fromarray(a)
        art=art.crop(art.getbbox())
        # The same drawing is also used in the unit inspector at larger size.
        h=228
        icon=art.resize((round(art.width*h/art.height),h),L)
        icon=icon.filter(ImageFilter.UnsharpMask(1.6,125,5))
        icon.save(OUT/"cast"/(name+".png"),optimize=True)
        h=[74,70,72,70,70,70,74,84][i]
        mini=icon.resize((round(icon.width*h/icon.height),h),L)
        mini=mini.filter(ImageFilter.UnsharpMask(1.2,120,5))
        mini.putalpha(mini.getchannel("A").point(lambda v: max(0,min(255,int((v-75)*2.5)))))
        mini.save(OUT/"minis"/(name+".png"))
        u,v=round(heads.width*(i%4)/4),round(heads.height*(i//4)/2)
        head=heads.crop((u+4,v+4,u+439,v+439))
        head.resize((304,304),L).save(OUT/"faces"/(name+".png"))

def scenery():
    ui=OUT/"ui"
    im=Image.open(ui/"valley.png").convert("RGB")
    w,h=1800,1012
    out=Image.new("RGBA",(w,h),"#0b171d")
    art=im.resize((int(im.width*h/im.height),h),L)
    out.alpha_composite(art.convert("RGBA"),(w-art.width,0))
    y,x=np.mgrid[0:h,0:w]
    mask=.018+.96/(1+np.exp((x/w-.413)*15))
    mask=np.maximum(mask,.89*np.clip((y/h-.72)/.28,0,1)**2)
    out.paste(Image.new("RGBA",(w,h),"#091820"),(0,0),Image.fromarray(np.uint8(mask*255)))
    out.convert("RGB").save(ui/"home.jpg",quality=96,subsampling=0)
    out=Image.new("RGBA",(768,432))
    rng=np.random.default_rng(20261227)
    water=[Image.open(OUT.parent/"grove"/"tiles"/f"water_{n}.png").convert("RGBA") for n in range(4)]
    for y in range(-1,38):
        for x in range(-1,17):
            out.alpha_composite(water[rng.integers(4)],(x*48+(y%2)*24,y*12))
    out.convert("RGB").save(ui/"surface.png")
    h,w=405,720
    y,x=np.mgrid[:h,:w]
    a=((x-w/2)/(.51*w))**2+((y-h/2)/(.54*h))**2
    alpha=np.clip((a-.18)*.66,0,.83)**1.35
    v=Image.new("RGBA",(w,h),"#041a25")
    v.putalpha(Image.fromarray(np.uint8(255*alpha)))
    v.save(ui/"vignette.png")


def logo():
    ui=OUT/"ui"
    ui.mkdir(exist_ok=True,parents=True)
    n=512
    em=Image.new("RGBA",(n,n))
    d=ImageDraw.Draw(em)
    def poly(vertices, color):
        d.polygon([(x*4,y*4) for (x,y) in vertices], fill=color)
    gold="#ecc57d"
    bright="#ffe6b0"
    brass="#ba8441"
    dark="#132329"
    for sign in (1,-1):
        def wing(points, col):
            poly([(64+sign*x,y) for x,y in points],col)
        wing([(3,72),(23,36),(61,13),(55,34),(17,63)],gold)
        wing([(9,74),(32,52),(55,38),(48,56),(17,76)],gold)
        wing([(13,80),(47,62),(39,77),(20,84)],brass)
        wing([(4,51),(23,36),(61,13),(50,25),(25,41)],bright)
        wing([(4,83),(18,89),(10,111),(4,99)],brass)
        wing([(0,2),(19,21),(16,24),(0,8)],gold)
        wing([(0,126),(34,92),(29,93),(0,120)],gold)
        wing([(0,9),(4,18),(0,23)],bright)
    poly([(48,76),(45,59),(51,45),(47,44),(58,33),(68,30),(77,33),(90,46),(76,45),(68,48),(74,58),(81,66),(75,80),(64,98)],dark)
    poly([(48,72),(49,55),(54,43),(51,43),(60,35),(68,33),(76,36),(87,44),(73,42),(65,47),(69,54),(77,64),(73,75),(64,92)],gold)
    poly([(48,72),(51,54),(58,46),(62,57),(64,92)],brass)
    poly([(58,40),(66,36),(74,38),(67,43)],dark)
    poly([(67,39),(71,39),(67,41)],bright)
    poly([(64,22),(68,28),(64,30),(60,28)],bright)
    poly([(64,94),(68,102),(64,113),(60,102)],bright)
    em.resize((192,192),L).save(ui/"raven.png")
    ico=Image.new("RGBA",em.size,"#13222a")
    ico.alpha_composite(em)
    ico.resize((256,256),L).save(ui/"icon.png")
    # Outline and worn foil. Only the rasterized title ships with the project.
    font=ImageFont.truetype('C:/Windows/Fonts/NotoSerifSC-VF.ttf',284)
    font.set_variation_by_name('Black')
    mask=Image.new("L",(1270,350))
    d=ImageDraw.Draw(mask)
    for i,c in enumerate("铁鸦战记"):
        d.text((170+310*i,155),c,font=font,fill=255,anchor="mm")
    mask=mask.crop(mask.getbbox())
    rng=np.random.default_rng(2)
    data=np.array(mask)
    h,w=data.shape
    grad=np.zeros((h,w,4),dtype='uint8')
    for i,x in enumerate([[255,255,243,254,238,189],[227,243,203,222,187,129],[164,212,146,163,111,58]]):
        grad[:,:,i]=np.clip(np.interp(np.arange(h),[0,h*.16,h*.46,h*.49,h*.80,h-1],x)[:,None]+rng.normal(0,9,(h,w)),0,255)
    grad[:,:,3]=data
    grad[data==0,:3]=0
    Image.fromarray(grad).save(ui/"logotype.png")
if __name__=="__main__":
    pieces()
    scenery()
    logo()
