"""Fitted work boots for the two Hazelett Lean glTF rest poses."""
import numpy as np

def _sources(points, positions, side):
    # Use the three nearest original skin samples on the same leg.
    src=np.flatnonzero((positions[:,0]*side>0)&(positions[:,1]<.34))
    def chunk(p):
        d=((positions[src][None]-p[:,None])**2).sum(axis=-1)
        ids=np.argpartition(d,2,axis=1)[:,:3]
        weights=1/(np.take_along_axis(d,ids,axis=1)+1e-5)
        return src[ids],weights/weights.sum(axis=1,keepdims=True)
    output=[chunk(points[i:i+128]) for i in range(0,len(points),128)]
    return np.vstack([i for i,w in output]).astype(np.int32),np.vstack([w for i,w in output]).astype(np.float32)

def build(sex,positions,triangles,uv,colors):
    if sex not in ('M','F'):
        raise ValueError(sex)
    female=sex=='F'
    leather,sole,trim,belt,brass='#6a402c','#302422','#a66a3d','#462e26','#c79855'
    groups={}
    n=36
    theta=np.arange(n)*np.pi*2/n
    def cycle(y,back,front,width,exponent=2.15,shift=0):
        def curve(a):
            return np.sign(a)*np.abs(a)**(2/exponent)
        sy=np.sin(theta)
        cz=curve(np.cos(theta))
        current_width=width*(1+.082*cz) if y<70 else width
        z=(front+back)/2+(front-back)/2*cz
        x=curve(sy)*current_width+shift
        if y<65:
            x-=np.maximum(cz-.56,0)**2*54
        if female:
            x*=.946
            z=(z+62)*.941-66 + np.maximum(z-90,0)*.112
            x+=np.clip((z+73)*.20,0,55)*np.clip(1-(y-40)/100,0,1)+110 - np.maximum(z-100,0)*.14
        else:
            x+=108
        if y<=63:
            a=np.maximum(0.,(z-121)/(66 if female else 74))
            z-=a**2 * (7.1 if female else 8.6)
        return np.stack((x, np.full(n,y), z),axis=1)
    def mesh(mat,rings,loop=False):
        rings=np.array(rings,dtype=float)
        count,k=rings.shape[:2]
        p=rings.reshape(-1,3)
        faces=[]
        for j in range(count if loop else count-1):
            for i in range(k):
                a=j*k+i
                b=j*k+(i+1)%k
                c=(a+k)%len(p)
                d=(b+k)%len(p)
                faces.extend([(a,b,c),(b,d,c)])
        if not loop:
            for i in range(1,k-1):
                faces.extend([(0,i+1,i),(len(p)-k,len(p)-k+i,len(p)-k+i+1)])
        faces=np.array(faces,np.int32)
        a,b,c=p[faces].transpose(1,0,2)
        if np.sum(np.cross(a,b)*c)<0:
            faces=faces[:,[0,2,1]]
        groups.setdefault(mat,[]).append((p,faces))
    def profile(mat,spec,loop=False):
        mesh(mat,[cycle(*r) for r in spec],loop)
    # Rounded boot last with more volume across the forefoot.
    profile(sole,[(-.9,-110,143,72,3.32),(.3,-121,165,77,3.42),
                  (3.5,-129,182,79,3.45),(8,-136,189,79,3.45),
                  (13,-140,195,79,3.45),(18,-138,193,77,3.4)])
    profile(trim,[(12,-138,193,75,3.4),(13,-141,196,80,3.45),(18,-141,196,80,3.45),(20,-136,191,75,3.4)],True)
    profile(leather,[(14,-136,191,75,3.4),(22,-137,192,76,3.42),(37,-137,191,75,3.35),
                     (48,-136,185,73,3.21),(56,-134,168,70,3.12),(63,-133,133,66,2.98),
                     (75,-130,102,63,2.9),(86,-127,77,59,2.8),(99,-122,52,57,2.65),
                     (117,-121,26,55,2.5),(143,-120,7,54),(162,-121,3,53),(194,-123,4,55),
                     (224,-128,5,62),(252,-132,8,69),(270,-132,10,72)])
    # Folded leather and welt.
    profile(trim,[(232,-125,4,58),(233,-138,14,74),(237,-142,16,77),(268,-146,20,82),(275,-143,18,80),(276,-124,3,65),(267,-121,0,60)],True)
    profile(belt,[(238,-139,14,75),(239,-143,19,79),(244,-144,20,80),(245,-140,15,76)],True)
    profile(belt,[(139,-118,6,52),(141,-124,11,58),(162,-125,9,58),(164,-119,3,51)],True)
    # Raised brass buckle on the outward quarter.
    anchor=cycle(152,-126,11,58)[6]
    along=np.array([.53,0,-.848])
    up=np.array([0,1,0])
    out=np.array([.848,0,.53])
    def buckle(w,h,d):
        return np.asarray([anchor+along*a*w+up*b*h+out*d for a,b in [
            (-1,-.7),(-.78,-1),(.78,-1),(1,-.7),(1,.7),(.78,1),(-.78,1),(-1,.7)]])
    mesh(brass,[buckle(19,14,-3),buckle(19,14,3),buckle(16,12,5),buckle(13,9,5),buckle(13,9,-2)],True)
    result=[]
    for mat,parts in groups.items():
        vertices=[];faces=[];indices=[];weights=[]
        start=0
        for side in (-1,1):
            for p,t in parts:
                v=(p*[side*.001,.001,.001]).astype(np.float32)
                a,b=_sources(v,positions,side)
                vertices.append(v);indices.append(a);weights.append(b)
                faces.append(start+(t if side>0 else t[:,[0,2,1]]))
                start+=len(v)
        result.append((mat,np.vstack(vertices),np.vstack(faces),(np.vstack(indices),np.vstack(weights))))
    return result
