# A20: build painted-expression overlays (see game/art/faces/README.md).
# usage: python3 tools/face_masks.py game/art/faces <edited pictures dir> <neutral renders dir>
# Edited pictures are <who>_<expression>.png; neutral renders are face-<who>.png
# from tests/network/face_probe.tscn. Alpha = soft region * soft change from neutral.
import sys, json, os
import numpy as np
from PIL import Image, ImageFilter
OUT=sys.argv[1]; SRC=sys.argv[2]; NEU=sys.argv[3]; RES=512
# Regions in 1024 image coords (cx, cy, rx, ry) per character
R=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'face_regions.json')))
GROUPS={'blink':['eyes'],'talk_a':['mouth'],'talk_o':['mouth'],
        'happy':['eyes','brows','mouth'],'surprised':['eyes','brows','mouth'],
        'sad':['eyes','brows','mouth'],'cross':['eyes','brows','mouth']}
yy,xx=np.mgrid[0:1024,0:1024]
def ellipse(c):
    cx,cy,rx,ry=c; d=((xx-cx)/rx)**2+((yy-cy)/ry)**2
    return np.clip((1.0-d)/0.35,0,1)  # soft edge
for who,regs in R.items():
    neu=np.asarray(Image.open(f'{NEU}/face-{who}.png').convert('RGB')).astype(np.float32)
    bg=(neu[...,0]>230)&(neu[...,1]<30)&(neu[...,2]>230)
    os.makedirs(f'{OUT}/{who}',exist_ok=True)
    for ex,groups in GROUPS.items():
        groups=R[who].get('only',{}).get(ex,groups)
        if ex in R[who].get('skip',[]): continue
        p=f'{SRC}/{who}_{ex}.png'
        if not os.path.exists(p): print('missing',who,ex); continue
        img=np.asarray(Image.open(p).convert('RGB').resize((1024,1024),Image.LANCZOS)).astype(np.float32)
        reg=np.zeros((1024,1024),np.float32)
        for g in groups:
            for c in regs[g]: reg=np.maximum(reg,ellipse(c))
        d=np.abs(img-neu).max(-1)
        d=np.asarray(Image.fromarray(d.astype(np.uint8)).filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.GaussianBlur(10))).astype(np.float32)
        a=np.clip((d-6)/18,0,1)*reg
        a[bg]=0
        rgba=np.dstack([img,a*255]).astype(np.uint8)
        im=Image.fromarray(rgba,'RGBA').resize((RES,RES),Image.LANCZOS)
        im.save(f'{OUT}/{who}/{ex}.webp',quality=90,method=6)
        # preview: composite over neutral
        prev=(neu*(1-a[...,None])+img*a[...,None]).astype(np.uint8)
        Image.fromarray(prev).resize((256,256)).save(f'{SRC}/prev_{who}_{ex}.jpg')
        Image.fromarray((a*255).astype(np.uint8)).resize((256,256)).save(f'{SRC}/mask_{who}_{ex}.jpg')
