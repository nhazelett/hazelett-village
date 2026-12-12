"""Cut a common ring below the chin. Match the neck, never scale a face."""
import numpy as np

DONORS = ('Lean', 'Muscular', 'Large')
OFFSETS = {'M': [(0,0,0), (0,-5,-1), (0,-12,37)],
           'F': [(0,0,0), (0,-5,4), (0,0,-4)]}
# Millimetres after eye-line registration. Each pupil retains its own position.
# Last three values are lip corner X, lip corner Y and central brow height.
LANDMARKS = {
    'M': [(32.2,1698.4,32.,1698.2,28.5,1634.5,1713.4),
          (33.2,1698.1,31.2,1699.2,30.,1634.5,1711.5),
          (31.1,1698.8,30.9,1699.,29.,1637.6,1713.)],
    'F': [(34.2,1701.4,34.6,1702.2,27.,1633.5,1720.5),
          (35.1,1701.9,33.9,1702.2,30.,1634.9,1720.8),
          (33.6,1701.6,33.6,1701.4,29.,1635.9,1720.2)]}


def ease(a,b,x):
    u=np.clip((x-a)/(b-a),0.,1.)
    return u*u*(3.-2.*u)


def angle(p,center):
    return np.arctan2(p[...,0]-center[0],p[...,2]-center[2])


class Section:
    """Clip triangles once. Retain UV chart edges and their interpolated normals."""
    def __init__(self,src,shift,h,upper):
        _,_,a,p,tri,uv,_=src
        self.p=p.astype(float)+shift
        self.h=h
        self.upper=upper
        self.adapt=bool(np.any(shift))
        self.raw=np.column_stack((self.p,uv,a['NORMAL']))
        d=self.p[:,1]-h
        keep=d>0 if upper else d<0
        self.inside=np.flatnonzero(keep)
        self.tri=tri[keep[tri].all(1)]
        self.cuts=[]
        samples={}
        for t in tri[keep[tri].any(1) & ~keep[tri].all(1)]:
            # Cyclic [intersection into kept region, kept vertex/vertices, exit].
            start=next(i for i in range(3) if keep[t[i]] and not keep[t[i-1]])
            x,y,z=np.roll(t,-start)
            def edge(i,j):
                i,j=sorted((i,j))
                w=d[i]/(d[i]-d[j])
                r=self.raw[i]*(1-w)+self.raw[j]*w
                r[1]=h
                samples[tuple(r[:3])]=r
                return r
            self.cuts.append((edge(z,x),[x,y] if keep[y] else [x],
                              edge(y,z) if keep[y] else edge(x,y)))
        ring=np.array(list(samples.values()))
        self.center=(ring[:,:3].min(0)+ring[:,:3].max(0))*.5
        self.angles=angle(ring,self.center)
        self.ring=ring
        assert len(self.angles)==len(self.cuts), 'Open or disconnected collar'

    def sample(self,theta):
        return np.column_stack([np.interp(theta,self.angles,c,period=2*np.pi)
                                for c in self.ring.T])

    def mesh(self,base,theta):
        rows=self.raw[self.inside].copy()
        if self.upper and self.adapt:
            # Only adapt the transition between the neck cut and underside
            # of the jaw. Stop before the chin, even for a low chin.
            p=rows[:,:3]
            u=angle(p,self.center)
            diff=base.sample(u)[:,:3]-self.sample(u)[:,:3]
            depth=ease(.005,.058,p[:,2])
            high=self.h+(.047 if self.h<1.57 else .040)
            fit=1.-ease(self.h,high-(high-self.h-.011)*depth,p[:,1])
            p+=diff*fit[:,None]
            # Ease thicker necks into the sides of the reference throat.
            # Keep the jaw and front of the chin clear of the transition.
            x,y,z=p.T.copy()
            # Narrow only the nape behind the jaw, below the ears. The
            # naturally heavier necks otherwise form a shelf on a Lean torso.
            male=self.h<1.57
            band=ease(self.h,self.h+.022,y)*(1.-ease(1.603,1.646,y))
            side=1.-ease(-.026,0.,z)
            width=.070 if male else .052
            p[:,0]-=np.sign(x)*np.maximum(0.,abs(x)-width+.004)*.92*band*side
            back=ease(self.h,self.h+.017,y)*(1.-ease(1.589,1.614,y))
            p[:,2]+=np.maximum(0.,-.087-z)*.21*back*side
        # Insert the union of the four sets of cut points in each boundary.
        # Equal ring, weights and normals on both sides, independent textures.
        ring=base.sample(theta)
        remap=np.full(len(self.p),-1)
        remap[self.inside]=np.arange(len(rows))
        tris=list(remap[self.tri])
        extra=[]
        for left,kept,right in self.cuts:
            start,stop=angle(np.array([left,right]),self.center)
            span=(stop-start+np.pi)%(2*np.pi)-np.pi
            t=((theta-start+np.pi)%(2*np.pi)-np.pi)/span
            ids=np.flatnonzero((t>=-1e-8)&(t<=1.+1e-8))
            ids=ids[np.argsort(t[ids])]
            assert len(ids)>=2 and abs(t[ids[0]])<1.e-6 and abs(1-t[ids[-1]])<1.e-6
            m=len(rows)+len(extra)
            segment=left[None,:]+t[ids,None]*(right-left)[None,:]
            segment[:,:3]=ring[ids,:3]
            segment[:,5:]=ring[ids,5:]
            extra.extend(segment)
            k=remap[kept]
            for j in range(m,m+len(ids)-1):
                tris.append([j,k[0],j+1])
            if len(k)==2:
                tris.append([k[0],k[1],m+len(ids)-1])
        values=np.vstack((rows,np.asarray(extra)))
        return values[:,:3],values[:,3:5],values[:,5:],np.asarray(tris)


def split(sex,sources):
    h=1.56235 if sex=='M' else 1.57335
    base=Section(sources[0],np.zeros(3),h,False)
    sections=[Section(src,np.array(mm)/1000.,h,True)
              for src,mm in zip(sources,OFFSETS[sex],strict=True)]
    theta=np.unique(np.concatenate([s.angles for s in [base]+sections]))
    return base,sections,theta
