"""Faceted solid modelling in metres and Godot's Y-up socket coordinates."""
import math
from palette import atlas_uv

def add(a,b): return tuple(x+y for x,y in zip(a,b))
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def scale(a,s): return tuple(x*s for x in a)
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def unit(a): return scale(a,1/math.sqrt(dot(a,a)))
def mix(a,b,t): return add(a,scale(sub(b,a),t))

class Model:
    def __init__(self):
        self.faces = []

    def face(self, pts, color, uv=None):
        if uv is None:
            uv = [(0,0),(1,0),(1,1),(0,1)][:len(pts)]
        self.faces.append((list(pts),[atlas_uv(color,*p) for p in uv],color in ("glass","light","coals")))

    def rings(self,rings,colors,cap,coords):
        n = len(coords)
        # Rings are ordered counterclockwise when seen from the positive axis.
        self.face(rings[0][::-1],cap,coords[::-1])
        for start,end in zip(rings,rings[1:]):
            for i in range(n):
                j = (i+1)%n
                self.face([start[i],start[j],end[j],end[i]],colors[i%len(colors)],[(0,0),(0,1),(1,1),(1,0)])
        self.face(rings[-1],cap,coords)

    def beam(self,a,b,width,height,color="chestnut",cap="end",sides=0,taper=1,twist=0,bow=0):
        axis = unit(sub(b,a))
        guide = (0,1,0) if abs(axis[1])<.93 else (0,0,-1)
        u = unit(cross(guide,axis))
        v = cross(axis,u)
        if sides:
            xy=[(math.cos(t*math.tau/sides+twist),math.sin(t*math.tau/sides+twist)) for t in range(sides)]
        else:
            xy=[(-.78,-1),(.78,-1),(1,-.76),(1,.76),(.78,1),(-.78,1),(-1,.76),(-1,-.76)]
        rings=[]
        for t,f in ([(0,1),(.54,1.025),(1,taper)] if bow else [(0,1),(1,taper)]):
            p=add(mix(a,b,t),scale(v,bow if t==.54 else 0))
            rings.append([add(p,add(scale(u,x*width*.5*f),scale(v,y*height*.5*f))) for x,y in xy])
        self.rings(rings,[color] if isinstance(color,str) else color,cap,[(x*.5+.5,y*.5+.5) for x,y in xy])

    def slab(self,c,size,color,pitch=0):
        # Flat six-faced board. Grain runs along its longest edge.
        x,y,z=(s*.5 for s in size)
        pts=[(-x,-y,-z),(x,-y,-z),(x,y,-z),(-x,y,-z),(-x,-y,z),(x,-y,z),(x,y,z),(-x,y,z)]
        cs,sn=math.cos(pitch),math.sin(pitch)
        pts=[add(c,(i,j*cs-k*sn,j*sn+k*cs)) for i,j,k in pts]
        for inds in [(3,2,1,0),(4,5,6,7),(0,1,5,4),(7,6,2,3),(4,7,3,0),(1,2,6,5)]:
            p=[pts[i] for i in inds]
            longest=sub(p[1],p[0]); other=sub(p[2],p[1])
            uv=[(0,0),(1,0),(1,1),(0,1)] if dot(longest,longest)>=dot(other,other) else [(0,0),(0,1),(1,1),(1,0)]
            self.face(p,color,uv)

    def stone(self,c,dimensions,seed,color="stone"):
        from random import Random
        rnd=Random(seed)
        rings=[]
        n=7
        for y,r in [(-.48,.68),(-.08,1),(.34,.85),(.50,.46)]:
            ring=[]
            for i in range(n):
                angle=i*math.tau/n+.13*seed
                rad=r*rnd.uniform(.93,1.06)
                ring.append(add(c,(math.cos(angle)*rad*dimensions[0]*.5,(y+rnd.uniform(-.035,.035))*dimensions[1],-math.sin(angle)*rad*dimensions[2]*.5)))
            rings.append(ring)
        self.rings(rings,[color],color,[(.5+.48*math.cos(i*math.tau/n),.5+.48*math.sin(i*math.tau/n)) for i in range(n)])

    def hinge(self,start,x):
        for i in range(start,len(self.faces)):
            pts,uv,glow=self.faces[i]
            self.faces[i]=([(x-z,y,px-x) for px,y,z in pts],uv,glow)
