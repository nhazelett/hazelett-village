"""Tailored clothing shells for the two 1.84 m Lean settler meshes, glTF space."""
import numpy as np

def unit(a):
    return a / np.maximum(np.linalg.norm(a,axis=1)[:,None], 1e-8)

def _shell(v,t):
    # Weld normals across texture seams. Each cut keeps its barycentric link
    # to the original rig. Shared position also makes split seams move together.
    xyz,reindex=np.unique(v.round(5),axis=0,return_inverse=True)
    reindex=reindex.ravel()
    ft=reindex[t]
    a,b,c=xyz[ft].transpose(1,0,2)
    fn=unit(np.cross(b-a,c-a))
    normals=np.zeros_like(xyz)
    for col in ft.T:
        np.add.at(normals,col,fn)
    normals=unit(normals)
    for _ in range(7):
        fn=normals[ft].mean(1)
        nnormals=normals*1.8
        for col in ft.T:
            np.add.at(nnormals,col,fn)
        normals=unit(nnormals)
    return normals[reindex]

def _crop(pos,t,fields):
    # Planes may cut both sides of one triangle. The hem is consequently
    # continuous even where the original topology is coarser than a seam.
    sides=np.array(fields).T
    tri=sides[t]
    ids=(tri.max(1)>=0).all(1)
    inside=(tri.min(1)>=0).all(1)
    pieces=[np.tile(np.eye(3),(int(inside.sum()),1))]
    src=[t[inside].repeat(3,0)]
    source=[]
    bary=[]
    for f in np.where(ids & ~inside)[0]:
        poly=[(1.,0.,0.),(0.,1.,0.),(0.,0.,1.)]
        for a,b,c in tri[f].T:
            if a>=0 and b>=0 and c>=0: continue
            nxt=[]
            prev=poly[-1]
            p=a*prev[0]+b*prev[1]+c*prev[2]
            for current in poly:
                q=a*current[0]+b*current[1]+c*current[2]
                if (p<0)!=(q<0):
                    ratio=p/(p-q)
                    nxt.append(tuple(x+(y-x)*ratio for x,y in zip(prev,current)))
                if q>=0: nxt.append(current)
                prev,p=current,q
            poly=nxt
            if len(poly)<3: break
        for i in range(2,len(poly)):
            bary.extend([poly[0],poly[i-1],poly[i]])
            source.extend([f]*3)
    if bary:
        pieces.append(np.asarray(bary))
        src.append(t[source])
    weights=np.concatenate(pieces)
    verts=np.concatenate(src)
    if not len(verts):return None
    result=np.einsum('ni,nij->nj',weights,pos[verts])
    _,pick,ids=np.unique(result.round(6),axis=0,return_index=True,return_inverse=True)
    faces=ids.reshape(-1,3)
    faces=faces[(faces!=np.roll(faces,1,1)).all(1)]
    a,b,c=result[pick][faces].transpose(1,0,2)
    faces=faces[np.linalg.norm(np.cross(b-a,c-a),axis=1)>1e-10]
    return result[pick],faces,verts[pick],weights[pick]

def _block(v, normals, male):
    """Blend a tailoring block into the sculpt to bridge narrow anatomical creases."""
    x,y,z=v.T
    X=np.abs(x)
    h=[.97,1.016,1.055,1.11,1.17,1.21,1.248,1.28,1.321,1.353,1.374,1.4,1.43,1.47]
    def curve(a,b):return np.interp(y,h,a if male else b)
    width=curve([.21,.20,.19,.182,.182,.187,.199,.208,.219,.227,.230,.232,.237,.239],
                [.21,.202,.195,.179,.163,.165,.171,.174,.191,.194,.199,.201,.209,.213])
    chest=curve([.13,.121,.119,.117,.122,.126,.127,.127,.125,.125,.122,.114,.096,.076],
                [.125,.123,.124,.125,.127,.132,.141,.151,.162,.165,.159,.142,.110,.078])
    back=curve([.174,.155,.144,.13,.13,.14,.153,.163,.170,.177,.179,.178,.174,.167],
               [.17,.155,.141,.112,.098,.102,.112,.122,.129,.136,.14,.143,.145,.142])
    back=back+(.001 if male else .011)*np.exp(-((y-1.344)/.070)**2)
    middle=(chest-back)*.5
    depth=(chest+back)*.5
    nx=x/width
    nz=(z-middle)/depth
    power=2.45-.3*np.clip((y-1.04)*10.,0,1)+.4*np.clip((y-1.19)*10.,0,1)
    l=np.maximum((abs(nx)**power+abs(nz)**power)**(1./power),.01)
    target=np.stack([x/l,y,middle+(z-middle)/l],axis=-1)
    radial=unit(np.stack([np.sign(nx)*abs(nx)**(power-1)/width,np.zeros_like(y),
                          np.sign(nz)*abs(nz)**(power-1)/depth],axis=-1))
    mix=np.clip((1.43-y)*10.,0,1)*np.clip((width+.04-X)*29,0,1)
    # Trim the edge of the shaping block out under each armpit.
    mix*=np.clip((1.42-y-.8*np.maximum(X-.137,0))*16,0,1)
    mix*=np.clip((.34-X)*16,0,1)
    mix=mix[:,None]
    norms=unit((1-mix)*normals+mix*radial)
    # Cuffs roll outwards around the arm axis rather than following tendons.
    arm=unit(np.stack([np.zeros_like(y),y-(1.44 if male else 1.442),z+.049],axis=-1))
    extent=np.clip((X-.28)*10.,0,1)[:,None]
    norms=unit(norms*(1-extent)+arm*extent)
    return v+(target-v)*mix,norms

class Tailor:
    def __init__(self,sex,v,t):
        self.v=v.astype(np.float64)
        self.sex=sex
        self.index=t[(v[t,1].max(1)>.90)&(v[t,1].min(1)<1.585)&(np.abs(v[t,0]).min(1)<.60)].astype(int)
        self.normal=_shell(self.v,t.astype(int))
        self.block,self.normal=_block(self.v,self.normal,sex=='M')
        self.panels={}

    def add(self,color,v,t,skin):
        if len(t)==0:return
        v=np.asarray(v)
        t=np.asarray(t)
        self.panels.setdefault(color,[]).append((v,t,skin))

    def sew(self,color,distance,*fields):
        if np.ndim(distance)==1: distance=distance[:,None]
        # Turn in the top edges where the neck joins the collar.
        x,y,z=self.v.T
        end=np.clip((1.553+.13*np.abs(x)-y)*49.,0.,1.)[:,None]
        clipped=_crop(self.block+self.normal*(.005+(distance-.005)*end),self.index,fields)
        if clipped is None: return
        verts,faces,keys,weights=clipped
        self.add(color,verts,faces,(keys,weights))

    def project(self,x,y):
        a,b,c=self.v[self.index].transpose(1,0,2)
        b=b-a
        c=c-a
        cross=b[:,0]*c[:,1]-b[:,1]*c[:,0]
        valid=cross>1e-10
        dx=x-a[:,0]
        dy=y-a[:,1]
        den=np.where(valid,cross,1.)
        s=(dx*c[:,1]-dy*c[:,0])/den
        t=(dy*b[:,0]-dx*b[:,1])/den
        valid &= np.minimum(np.minimum(s,t),1-s-t)>-1e-5
        z=np.where(valid,a[:,2]+s*b[:,2]+t*c[:,2],-99.)
        ix=int(z.argmax())
        if z[ix]<-.11:raise ValueError('Uncovered attachment point',(x,y))
        w=np.array([1-s[ix]-t[ix],s[ix],t[ix]])
        return w@self.block[self.index[ix]],self.index[ix],w

    def pin(self,x,y,d,r,color,shape=(1.,1.,.44),steps=12):
        anchor,j,w=self.project(x,y)
        vs=[[0.,0.,1.]]
        ts=[]
        for k in range(1,6):
            angle=np.pi*k/6.
            ring=len(vs)
            for i in range(steps):
                th=i*np.pi*2./steps
                vs.append([np.cos(th)*np.sin(angle),np.sin(th)*np.sin(angle),np.cos(angle)])
                a=ring+i
                b=ring+(i+1)%steps
                if k==1:ts.append((0,a,b))
                else: ts.extend([(a-steps,a,b),(a-steps,b,b-steps)])
        for i in range(steps):
            ts.append((len(vs),ring+(i+1)%steps,ring+i))
        vs.append([0.,0.,-1.])
        vs=np.asarray(vs)*r*np.array(shape)+anchor+np.array([0.,0.,d])
        self.add(color,vs,np.asarray(ts),(np.tile(j,(len(vs),1)),np.tile(w,(len(vs),1))))

    def finish(self):
        pieces=[]
        for color,panels in self.panels.items():
            verts,faces,keys,weights=[],[],[],[]
            start=0
            for v,t,(j,w) in panels:
                verts.append(v)
                faces.append(t+start)
                keys.append(j)
                weights.append(w)
                start+=len(v)
            pieces.append((color,np.concatenate(verts).astype('f4'),np.concatenate(faces).astype('i4'),
                           (np.concatenate(keys).astype('i4'),np.concatenate(weights).astype('f4'))))
        self.panels={}
        return pieces

def build(sex,positions,triangles,uv,colors):
    tailor=Tailor(sex, np.asarray(positions),np.asarray(triangles).reshape(-1,3))
    x,y,z=tailor.v.T
    X=np.abs(x)
    m=sex=='M'
    leather='#73432b'
    seam='#44271e'
    gold='#edb45b'
    russet='#ab683b'
    cream='#efd9ad'
    flax='#c59d6c'
    deep='#47332a'
    # Shape the neckline deeper on the front, and follow the shoulder seam.
    neck_slope=np.clip((z+.043)*8.,-.70,.7)
    neck=1.533+.32*np.minimum(X,.093)-.064*neck_slope-y+.32*np.maximum(X-.115,0.)
    belt=y-1.017-.010*np.cos(x*16.+.38)+.009*x
    front=z+.016
    dimples=.0023*np.sin(42*x+11*y)*np.sin(41*y+18*z)
    out={}
    for vest in (True,False):
        cuff=(.433 if vest else .505)+(.008 if m else -.01)-X+(.038*(y-1.45))
        shirt=cream if vest else 'cloth'
        grain=dimples+.002*np.sin(103*x-16*y)*np.clip((X-.235)*12,0,1)
        puff=.010+grain+.007*np.exp(-((cuff-.052)*40)**2)
        jersey=neck if vest else np.minimum(neck,1.501+.47*X-y)
        tailor.sew(shirt,puff,cuff,jersey,belt+.013)
        tailor.sew(flax if vest else 'trim',.016+.005*np.sin(cuff*90.),cuff,.041-cuff)
        tailor.sew(cream if vest else leather,.019,cuff-.005,.012-cuff)
        tailor.sew(cream if vest else leather,.020,cuff-.031,.039-cuff)
        if vest:
            # Linen collar, leather-bound, two-color tailored vest.
            _collar(tailor,False,m)
            arm=(.218 if m else .204)-X+.016*np.sin((y-1.41)*17.)
            opening=np.maximum(X-.375*(y-1.281),-.049-front)
            hem=belt+.042-.047*np.minimum(1.,np.abs(X-.079)/.128)
            torso=(arm,opening,neck,hem)
            tailor.sew('cloth',.021+dimples,*torso)
            tailor.sew('trim',.024+dimples, .014-arm, *torso)
            tailor.sew('trim',.024+dimples, .011-hem, *torso)
            tailor.sew(leather,.023+dimples, front,.013-X,*torso)
            # Lapels follow the placket up to the jaw, with a small notch.
            for sign in [-1.,1.]:
                lapel=x*sign-.375*(y-1.281)
                width=.007+.037*np.clip((y-1.281)*7.,0,1)-.017*np.clip(1.-abs(y-1.413)*52.,0.,1.)
                tailor.sew('trim',.027+dimples,lapel,width-lapel,front,y-1.281,1.477-y-.46*lapel)
                tailor.sew(gold,.0285+dimples,lapel-.005,.009-lapel,front,y-1.285,1.451-y)
                px=sign*x-.108
                py=y-1.149+px*.23
                tailor.sew(leather,.024+dimples,.042-px,.042+px,py,.015-py,front)
                tailor.sew('trim',.027+dimples,.042-px,.042+px,py-.011,.015-py,front)
            for yy in [1.095,1.147,1.199,1.251]:
                tailor.pin(0.,yy,.026,.013,deep)
                tailor.pin(0.,yy,.032,.009,gold)
        else:
            _scarf(tailor,x,y,z,X,belt,front,dimples,m,neck)
        tailor.sew(seam,.028+dimples,belt+.022,.035-belt)
        tailor.sew(leather,.030+dimples,belt+.019,.032-belt)
        tailor.sew(russet,.031+dimples,belt-.022,.026-belt)
        bx=x+.026
        for f in [bx-.032,-bx-.032,belt-.022,-belt-.009]:
            tailor.sew(gold,.035+dimples,front,bx+.041,.041-bx,belt+.017,.03-belt,f)
        tailor.pin(-.025,1.034,.036,.008,gold,shape=(2.85,.45,.7))
        for xx in [.057,.092,.127]:
            yy=1.024+.010*np.cos(xx*16.+.38)-.009*xx
            tailor.pin(xx,yy,.031,.005,seam,steps=8)
        out['Hearth vest' if vest else 'Trail scarf']=tailor.finish()
    return out

def _scarf(tailor,x,y,z,X,belt,front,dimples,m,neck):
    # A cross-body satchel strap under the folded hood.
    harness=x+(y-1.274)*.68
    strap=(harness+.032,.032-harness,belt-.031,neck,.215-X)
    tailor.sew('#402b23',.015+dimples,*strap)
    tailor.sew('#8e5030',.017+dimples,.028-harness,.028+harness,*strap)
    for sign in [-1,1]:
        tailor.sew('#d2a15f',.019+dimples,.023-sign*harness,sign*harness-.020,*strap)
    for yy in [1.211,1.236]:
        tailor.pin(-(yy-1.274)*.68,yy,.021,.006,'#edb45b')
    # Layered kerchief. The asymmetrical folds narrow at a brass pin.
    drape=np.minimum(np.abs(x-.032),.175)
    fall=1.304+.74*drape+.074*np.clip((-z+.06)*5.,0.,1.)
    hem=y-fall
    width=(.236 if m else .217)-X+.008*np.cos(22.*y)
    edge=1.538+.23*X-y
    linen=.25*np.sin(68*hem-3*x)
    tailor.sew('#50322b',.025,hem,edge-.011,width)
    tailor.sew('trim',.030+.004*linen,hem-.006,edge,width-.004)
    tailor.sew('#ecc487',.037,hem-.018,.024-hem,edge,width-.004)
    _collar(tailor,True,m)
    # Brass leaf clasp with inset enamel.
    for d,r,mat in [(.045,.032,'#643c24'),(.057,.029,'#e7aa4d'),(.063,.021,'#704528'),(.069,.017,'#2b806d')]:
        tailor.pin(-.112,1.437,d,r,mat,shape=(.85,1.,.33))
    tailor.pin(-.116,1.444,.075,.0036,'#f8e7b7')

def _collar(tailor, scarf, male):
    # A rolled fabric edge follows regular rings around the neck. Interpolate
    # skin weights from a common upper-chest loop to avoid pinching when the
    # shoulders rotate down from bind pose. All lengths are glTF metres.
    n=64
    theta=np.arange(n)*np.pi*2/n
    s=np.sin(theta)
    c=np.cos(theta)
    side=s*s
    back=np.maximum(-c,0)
    front=np.maximum(c,0)
    right=s*front
    zbase=-.043 if male else -.041
    v=tailor.v
    # Sample a ring slightly inside the shoulder (not the upper arm).
    keep=np.flatnonzero((v[:,1]>1.465)&(v[:,1]<1.524)&(abs(v[:,0])<.160))
    anchors=np.column_stack([.118*s,1.496+.013*side,zbase+.107*c])
    near=((anchors[:,None]-v[keep])**2).sum(2)
    ix=np.argpartition(near,3,axis=1)[:,:3]
    nodes=keep[ix]
    W=1./(.0001+np.take_along_axis(near,ix,axis=1))
    W/=W.sum(1,keepdims=True)

    if scarf:
        # Inward facing fold, rim, first ripple, overlapping lower roll.
        ring=[
           (.054,.054,1.526,.019,.009,0.),
           (.080,.078,1.548,.009,.010,.006),
           (.105,.110,1.547,.014,.015,.008),
           (.120,.133,1.535,.025,.012,.011),
           (.131,.149,1.511,.043,.010,.013),
           (.123,.145,1.508,.044,.009,.012),
           (.138,.159,1.505,.048,.004,.008),
           (.153,.174,1.487,.060,.005,-.008),
           (.160,.178,1.482,.063,.005,-.011),
           (.166,.180,1.473,.069,.003,-.014),
           (.165,.171,1.467,.072,.004,-.014),
           (.150,.143,1.465,.073,.003,-.012)]
        colors=['trim']*11
        colors[7]='#f1ca82'
    else:
        ring=[
           (.051,.052,1.504,.039,.018,0.),
           (.074,.084,1.511,.039,.020,0.),
           (.085,.101,1.512,.040,.022,0.),
           (.096,.119,1.502,.047,.021,0.),
           (.108,.132,1.489,.053,.024,0.),
           (.108,.134,1.483,.058,.023,0.),
           (.108,.124,1.480,.058,.022,0.),
           (.101,.114,1.478,.058,.022,0.)]
        colors=['#d3ac73','#efd9ad','#efd9ad','#efd9ad','#c59d6c','#efd9ad','#efd9ad']
    rows=[]
    for i,(rx,rz,y,h,b,twist) in enumerate(ring):
        mix=i/(len(ring)-1.)
        # The V and asymmetric compression are cut into the design,
        # independent of triangle density on the source shirt.
        depth=rz+mix*((.008 if male else .030)*front+(.021 if male else .001)*back)
        height=y+h*side+b*back+twist*right
        if not scarf:
            depth-=.054*back**2
            height-=.017*front**9+.016*back
        else:
            height+=.004*np.sin(theta*3.+.85)*mix+.016*side+.008*back
        rows.append(np.column_stack([rx*s,height,zbase+depth*c]))
    bottom=np.arange(n)
    q=(bottom+1)%n
    faces=np.vstack([np.column_stack([bottom,bottom+n,q]),np.column_stack([bottom+n,q+n,q])])
    # Contiguous color runs share vertices for smooth normals around seams.
    start=0
    while start<len(colors):
        end=start+1
        while end<len(colors) and colors[end]==colors[start]:end+=1
        count=end-start
        tailor.add(colors[start],np.vstack(rows[start:end+1]),np.vstack([faces+k*n for k in range(count)]),
                   (np.tile(nodes,(count+1,1)),np.tile(W,(count+1,1))))
        start=end
