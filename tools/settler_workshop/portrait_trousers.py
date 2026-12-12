"""Tailored full-length breeches for the two 1.84 m Lean character studies."""
import numpy as np


def _fade(a,b,x):
    t=np.clip((x-a)/(b-a),0.,1.)
    return t*t*(3.-2.*t)


def build(sex,positions,triangles,uv,colors):
    """Fit a sewn shell using the source rig link at every vertex."""
    male=sex=='M'
    body=np.asarray(positions,np.float64)
    tri=np.asarray(triangles,dtype=np.int64).reshape(-1,3)
    height=body[tri,1]
    tri=tri[(height.min(1)<1.001)&(height.max(1)>.251)]
    # Join texture seams and retain an exact vertex-to-rig map.
    ids,faces=np.unique(tri.reshape(-1),return_inverse=True)
    _,pick,reindex=np.unique(body[ids].round(6),axis=0,return_index=True,return_inverse=True)
    src=ids[pick]
    p=body[src]
    faces=reindex.ravel()[faces.ravel()].reshape(-1,3)
    faces=faces[(faces!=np.roll(faces,1,axis=1)).all(1)]
    x,y,z=p.T
    ax=np.abs(x)
    sign=np.sign(x)
    # Tailoring stations from cuff to upper thigh. Dimensions include
    # clearance for the knees and the old flared edge of the shorts.
    if male:
        rows=[
         [140,106,-60,43,55],[205,106,-62,51,58],[250,105,-62,65,67],
         [295,104,-61,78,77],[350,107,-61,88,86],[400,114,-60,85,87],
         [440,114,-51,83,91],[466,112,-39,85,93],[488,110,-30,88,96],
         [515,110,-23,92,100],[550,114,-20,101,111],[575,119,-20,107,122],
         [602,124,-21,113,128],[630,126,-21,116,130],[666,126,-20,118,130],
         [705,125,-19,120,129],[745,122,-19,120,130],[800,116,-18,120,131]]
    else:
        rows=[
         [140,107,-62,41,47],[205,110,-67,48,52],[250,110,-69,61,63],
         [295,107,-69,74,76],[350,108,-69,82,84],[390,110,-66,83,86],
         [440,112,-59,79,84],[465,111,-52,77,85],[490,109,-41,76,87],
         [520,105,-32,76,87],[555,103,-25,78,88],[600,104,-20,84,92],
         [650,109,-18,91,101],[700,109,-17,101,111],[750,109,-14,107,119],
         [790,109,-11,110,126],[825,109,-12,111,126],[860,108,-16,113,125]]
    data=np.asarray(rows)*.001
    cx,cz,rx,rz=[np.interp(y,data[:,0],a) for a in data.T[1:]]
    # Break the straight taper into two relaxed compression folds.
    angle=np.arctan2((ax-cx)/rx,(z-cz)/rz)
    level=y+.013*np.sin(angle+.6)+.006*np.sin(2.*angle)
    tuck=.005*np.exp(-((level-.442)/.017)**2)+.004*np.exp(-((level-.49)/.019)**2)
    tuck+=.003*np.exp(-((level-.304)/.015)**2)
    rx+=tuck
    rz+=tuck
    vx=np.sin(angle)
    vz=np.cos(angle)
    radial=np.column_stack([sign*vx,np.zeros_like(y),vz])
    leg=np.column_stack([sign*np.maximum(.001,cx+rx*vx),y,cz+rz*vz])
    clearance=.003+.005*_fade(.20,.32,y)
    projection=np.sum((leg-p)*radial,axis=1)
    leg+=radial*np.maximum(clearance-projection,0)[:,None]
    # Use softened surface normals around the seat and inseam to preserve
    # the sculpted fork of the original mesh through hip rotation.
    def unit(v):
        return v/np.maximum(np.linalg.norm(v,axis=1,keepdims=True),1.e-10)
    a,b,c=p[faces].transpose(1,0,2)
    fn=unit(np.cross(b-a,c-a))
    def sum_edges(values):
        out=np.zeros_like(p)
        for q in faces.T:
            np.add.at(out,q,values)
        return out
    n=unit(sum_edges(fn))
    for _ in range(7):
        n=unit(n*1.5+sum_edges(n[faces].mean(axis=1)))
    ease=.007+.003*_fade(.83,.95,y)
    seat=p+n*ease[:,None]
    mix=_fade(.675,.770,y) if male else _fade(.765,.842,y)
    # Blend the inside of the leg earlier to leave a narrow crotch gap.
    mix=np.maximum(mix,_fade(.690 if male else .730,.765 if male else .805,y)*_fade(.075,.015,ax))
    result=leg+(seat-leg)*mix[:,None]
    # Envelope of the waistband. Hide the original drawstring and pockets.
    center=-.026
    ww=np.interp(y,[.867,.92,.967,1.015],[.236,.224,.213,.197])
    depth=np.interp(y,[.867,.92,.967,1.015],[.157,.161,.159,.147])
    s=np.maximum((np.abs(x/ww)**2.35+np.abs((z-center)/depth)**2.35)**(1./2.35),.1)
    belt=np.column_stack([x/s,y,center+(z-center)/s])
    result+=(belt-result)*_fade(.85 if male else .89,.97,y)[:,None]
    # Relax the folded edge of the old shorts without changing skin indices.
    relaxation=.20+.57*np.exp(-((y-(.625 if male else .807))/.033)**2)
    relaxation*=1.-_fade(.925,1.005,y)
    count=np.maximum(np.bincount(faces.ravel(),minlength=len(p)),1)
    for _ in range(6):
        center=sum_edges(result[faces].mean(axis=1))/count[:,None]
        result+=(center-result)*relaxation[:,None]
    # Reproject the relaxed hem to a single smooth section. Otherwise the
    # dense double fold of the old shorts leaves a visible horizontal welt.
    xx,yy,zz=result.T
    xc,zc,wx,wz=[np.interp(yy,data[:,0],a) for a in data.T[1:]]
    if male:
        zone=_fade(.533,.583,yy)*_fade(.723,.663,yy)
        wx+=.002
        wz+=.002
    else:
        zone=_fade(.720,.777,yy)*_fade(.874,.819,yy)
        wx+=.003
        wz+=.006
    zone*=_fade(.014,.053,np.abs(xx))
    theta=np.arctan2((np.abs(xx)-xc)/wx,(zz-zc)/wz)
    envelope=np.column_stack([sign*(xc+wx*np.sin(theta)),yy,zc+wz*np.cos(theta)])
    result+=(envelope-result)*zone[:,None]
    if not male:
        # Carry the female hip around the front corner beneath the belt.
        slack=.011*_fade(.856,.962,y)*_fade(1.035,.997,y)*_fade(.120,.182,ax)
        result[:,0]+=slack*sign
        result[:,2]+=.004*_fade(.855,.966,y)*_fade(.018,.054,z)
    result[:,1]=np.clip(result[:,1],.245,1.015)
    collar=_fade(.316,.250,y)[:,None]
    result+=((p+radial*.002)-result)*collar
    result[:,1]=np.maximum(result[:,1],.245)
    return [('trousers',result.astype(np.float32),faces,src)]
