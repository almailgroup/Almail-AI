"""grade.py <flag big|small> <outdir>: finishing touches, like a photographer's, then JPEG."""
import sys,os
import numpy as np
from PIL import Image,ImageFilter
suf='_big' if sys.argv[1]=='big' else '';out=sys.argv[2];os.makedirs(out,exist_ok=True)
names=dict(kuwait='kuwait',christmas='christmas',stars='stars',rain='rain',ocean='ocean',desert='desert',forest='fireflies',rose='rose')
rng=np.random.default_rng(1)
def lum(a): return (a*[.2126,.7152,.0722]).sum(-1,keepdims=True)
def sat(a,k): l=lum(a);return np.clip(l+(a-l)*k,0,1)
def save(a,n): Image.fromarray((np.clip(a,0,1)*255+rng.uniform(-.5,.5,a.shape)).round().clip(0,255).astype(np.uint8)).save(f'{out}/{n}.jpg',quality=88,subsampling=0,optimize=True)
for n,k in names.items():
    for day in (0,1):
        f=f'out/{n}{"_day" if day else ""}{suf}.png'
        if not os.path.exists(f): continue
        im=Image.open(f).convert('RGB');a=np.asarray(im).astype(np.float32)/255;H,W=a.shape[:2];y=np.linspace(0,1,H)[:,None,None];x=np.linspace(0,1,W)[None,:,None]
        # A soft bloom around lights.
        b=np.asarray(Image.fromarray((np.clip((a-.55)/.45,0,1)*a*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(H/110))).astype(np.float32)/255
        a=1-(1-a)*(1-b*(.35 if not day else .15))
        if n=='stars' and not day:
            # Thousands of faint stars, thickest along the Milky Way.
            sky=np.zeros((H,W),np.float32);L=lum(np.asarray(im.filter(ImageFilter.GaussianBlur(H/60))).astype(np.float32)/255)[...,0];m=3400
            ys=rng.integers(0,int(H*.52),m*8);xs=rng.integers(0,W,m*8);keep=rng.uniform(0,1,m*8)<np.clip(.012+L[ys,xs]*.9,0,1)
            raw=lum(a)[...,0];keep&=(raw[ys,xs]>.028)&((a[ys,xs,2]-a[ys,xs,0])>-.02)
            top=np.array([np.argmax((a[:int(H*.6),c].sum(-1)<.075)) or int(H*.6) for c in range(W)]);keep&=ys<top[xs]-H*.012
            layer=np.zeros((H,W,3),np.float32)
            for yy,xx in zip(ys[keep],xs[keep]):
                p=rng.uniform()**5;r=.55+1.1*p;c=np.array([[1,.86,.76],[1,1,1],[.76,.86,1]][rng.integers(3)]);v=.22+.78*p
                for dy in range(-3,4):
                    for dx in range(-3,4):
                        if 0<=yy+dy<H and 0<=xx+dx<W: layer[yy+dy,xx+dx]+=c*v*np.exp(-(dx*dx+dy*dy)/(r*r*(H/2048)**2+.05))
            a=1-(1-a)*(1-np.clip(layer,0,1))
        if day:
            a=sat(a,{'rain':2.0,'forest':1.5,'stars':1.35}.get(n,1.18));a=.30+.70*np.clip(a*{'christmas':1.16,'rain':1.10,'rose':1.10}.get(n,1),0,1)**.88
        else:
            a=sat(a,1.08)
            if n in('forest',): a*=(1-.50*(1-y)**.8)*np.array([.60,.74,.68]);a=sat(a,1.05)
            if n=='ocean': a=a**1.18*np.array([.86,.92,1.05])
            if n=='desert': a=a**1.12
            if n=='rain': a=sat(a,1.25)
            # The brightest parts are held back, so white words stay readable.
            l=lum(a);a=a*np.where(l>.42,(.42+(l-.42)*.62)/np.maximum(l,1e-4),1)
            v=1-.30*np.clip(np.hypot((x-.5)/.75,(y-.5)/.75)-.45,0,1)**1.5;a=a*v
        save(a,f'{k}-{"light" if day else "dark"}')
