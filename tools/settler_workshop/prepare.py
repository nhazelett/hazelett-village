"""Fit the private Lean sculpts for the standalone creator study."""
import argparse
from pathlib import Path
from io import BytesIO
import sys
import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'animation_studio' / 'pipeline'))
from glb import Glb, encode, clean_image

def unit(a):
    return a / np.maximum(np.linalg.norm(a,axis=1,keepdims=True),1.e-12)

def norm(pos,triangles):
    triangles=np.asarray(triangles,dtype=int)
    a,b,c=pos[triangles].transpose(1,0,2)
    cross=np.cross(b-a,c-a)
    sums=np.zeros_like(pos,dtype=np.float64)
    for column in triangles.T:
        np.add.at(sums,column,cross)
    # Weld the normal of a split UV vertex without changing the UVs.
    _,index=np.unique(np.round(pos,6),axis=0,return_inverse=True)
    index=index.reshape(-1)
    welded=np.zeros_like(sums)
    np.add.at(welded,index,sums)
    return unit(welded[index])

def source(path):
    obj=Glb(path)
    doc=obj.doc
    prim=doc['meshes'][0]['primitives'][0]
    attrs={k:obj.array(i) for k,i in prim['attributes'].items()}
    ids=obj.array(prim['indices']).reshape(-1,3).astype(int)
    pos=attrs['POSITION']
    uv=attrs['TEXCOORD_0']
    texture=doc['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']
    tex=np.asarray(Image.open(BytesIO(obj.image(doc['textures'][texture]['source']))).convert('RGB'))
    ij=np.minimum((uv.clip(0,1)*[tex.shape[1],tex.shape[0]]).astype(int),[tex.shape[1]-1,tex.shape[0]-1])
    samples=tex[ij[:,1],ij[:,0]].astype(np.float32)/255.
    return obj,prim,attrs,pos,ids,uv,samples

def transfer(support,j,w):
    if isinstance(support,tuple):
        indices,coeff=map(np.asarray,support)
        assert np.min(indices)>=0 and np.max(indices)<len(j)
        assert np.allclose(coeff.sum(1),1,atol=.001)
        expanded=np.zeros((len(indices),int(j.max())+1))
        joints=j[indices].reshape(len(indices),-1)
        scores=(w[indices]*coeff[:,:,None]).reshape(len(indices),-1)
        np.add.at(expanded,(np.arange(len(indices))[:,None],joints),scores)
        sel=np.argsort(-expanded,axis=1)[:,:4]
        weight=np.maximum(0,np.take_along_axis(expanded,sel,axis=1))
        return sel,weight/weight.sum(1,keepdims=True)
    indices=np.asarray(support).reshape(-1)
    assert np.min(indices)>=0 and np.max(indices)<len(j)
    return j[indices],w[indices]

def make(src,dest,sex,preview=False):
    obj,prim,a,p,tri,uv,col=source(src)
    doc=obj.doc
    assert len(doc['meshes'])==len(doc['skins'])==1 and len(doc['meshes'][0]['primitives'])==1
    data=bytearray(obj.buffer)
    for i,entry in enumerate(doc["images"]):
        view=doc["bufferViews"][entry["bufferView"]]
        image=clean_image(obj.image(i))
        at=view["byteOffset"]
        data[at:at+view["byteLength"]]=image.ljust(view["byteLength"],b"\0")
        view["byteLength"]=len(image)
    def array(values,typ,dtype=5126):
        values=np.ascontiguousarray(values,dtype={5126:'<f4',5123:'<u2',5125:'<u4'}[dtype])
        assert np.isfinite(values).all() and len(values)>0
        data.extend(b'\0'*(-len(data)%4))
        view={'buffer':0,'byteOffset':len(data),'byteLength':values.nbytes}
        data.extend(values.tobytes())
        acc={'bufferView':len(doc['bufferViews']),'type':typ,'componentType':dtype,'count':len(values)}
        if typ=='VEC3':
            acc.update(min=values.min(0).tolist(),max=values.max(0).tolist())
        doc['bufferViews'].append(view)
        doc['accessors'].append(acc)
        return len(doc['accessors'])-1
    # Unposed coordinates for skin, hair and textile masking in the shader.
    prim['attributes']['TEXCOORD_1']=array(p[:,[0,1]],'VEC2')
    prim['attributes']['COLOR_0']=array(np.column_stack([p[:,2]+.5,np.ones((len(p),2))]),'VEC3')
    mats={}
    def mat(tag):
        if tag not in mats:
            mats[tag]=len(doc['materials'])
            doc['materials'].append({'name':'Dye_'+tag.replace('#','c_'),'doubleSided':True,
                    'pbrMetallicRoughness':{'roughnessFactor':.84,'metallicFactor':0.}})
        return mats[tag]
    head=doc['skins'][0]['joints'].index(next(i for i,k in enumerate(doc['nodes']) if k.get('name')=='Head'))
    def attach(node,items):
        primitives=[]
        for item in items:
            tag,verts,indices=item[:3]
            verts=np.asarray(verts,dtype=float).reshape(-1,3)
            indices=np.asarray(indices,dtype=int).reshape(-1,3)
            assert indices.min()>=0 and indices.max()<len(verts)
            if len(item)==3:
                joints=np.tile([head,0,0,0],(len(verts),1))
                weights=np.tile([1.,0.,0.,0.],(len(verts),1))
            else:
                joints,weights=transfer(item[3],a['JOINTS_0'],a['WEIGHTS_0'])
            assert len(joints)==len(verts) and np.allclose(weights.sum(1),1,atol=.002)
            n=norm(verts,indices)
            n[np.linalg.norm(n,axis=1)<.01]=[0,1,0]
            params={'POSITION':array(verts,'VEC3'),'NORMAL':array(n,'VEC3'),
                    'JOINTS_0':array(joints,'VEC4',5123),'WEIGHTS_0':array(weights,'VEC4')}
            # A little contrast along the gathers and near the underarm.
            x,y,z=verts.T
            shade=np.full(len(x),.995)
            if tag in ['cloth','trim','trousers']:
                shade-=.042*(.5+.5*np.sin(112*x+24*np.sin(6*y)+58*z))
                shade-=.18*np.exp(-((y-1.29)/.18)**2)*np.clip((abs(x)-.12)*10,0,1)
            elif tag.startswith('hair'):
                shade-=.17*(.5+.5*np.sin(190*x-73*y+106*z))
                shade-=.18*np.clip(1-n[:,1],0,1)
            params['COLOR_0']=array(np.repeat(shade[:,None],3,axis=1),'VEC3')
            primitives.append({'attributes':params,'indices':array(indices.ravel(),'SCALAR',5125),'material':mat(tag)})
        assert primitives
        doc['scenes'][doc.get('scene',0)]['nodes'].append(len(doc['nodes']))
        doc['nodes'].append({'name':node,'mesh':len(doc['meshes']),'skin':0})
        doc['meshes'].append({'name':node,'primitives':primitives})
    if preview:
        forms={k:np.zeros_like(p) for k in ['Broad','Fine','Blink','Smile']}
        hair=wardrobe={}
    else:
        import portrait_faces,portrait_hair,portrait_clothes
        forms=portrait_faces.build(sex,p,uv,col)
        hair=portrait_hair.build(sex)
        wardrobe=portrait_clothes.build(sex,p,tri,uv,col)
    if sex=='F':
        # Tuck the hairline beneath the inner roll only when the scarf is selected.
        x,y,z=p.T
        def fade(start,end,v):
            f=np.clip((v-start)/(end-start),0.,1.)
            return f*f*(3.-2.*f)
        tuck=fade(1.719,1.749,y)*fade(.015,.06,z)
        forms["Tuck"]=np.column_stack((-x*.052*tuck,-.004*tuck,-.015*tuck))
    original=norm(p,tri)
    targets={}
    for key,delta in forms.items():
        delta=np.asarray(delta)
        assert delta.shape==p.shape and np.isfinite(delta).all() and np.abs(delta).max()<.10
        targets[key]={'POSITION':array(delta,'VEC3'),'NORMAL':array(norm(p+delta,tri)-original,'VEC3')}
    prim['targets']=list(targets.values())
    doc['meshes'][0].update(extras={'targetNames':list(targets)},weights=[0.0]*len(targets))
    info={'hair':['Original'],'outfits':['Base layers'],'beard':False}
    for tag,items in hair.items():
        if tag=='Beard':
            attach('Beard',items)
            info['beard']=True
        else:
            attach('Hair'+str(len(info['hair'])),items)
            info['hair'].append(tag)
    for tag,items in wardrobe.items():
        attach('Outfit'+str(len(info['outfits'])),items)
        info['outfits'].append(tag)
    if not preview:
        import portrait_boots, portrait_trousers
        attach('Trousers',portrait_trousers.build(sex,p,tri,uv,col))
        attach('Boots',portrait_boots.build(sex,p,tri,uv,col))
    doc['asset']['extras']['workshop']=info
    data.extend(b'\0'*(-len(data)%4))
    doc['buffers'][0]['byteLength']=len(data)
    dest.write_bytes(encode(doc,bytes(data)))
    test=Glb(dest)
    assert test.doc['animations']==doc['animations'] and test.doc['skins']==doc['skins']
    print(sex,info,[(m['name'],len(m['primitives'])) for m in doc['meshes']],dest.stat().st_size)

if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('input',type=Path)
    ap.add_argument('output',type=Path)
    ap.add_argument('--preview',action='store_true',help='Verify the unmodified source without fitting accessories.')
    args=ap.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    for sex in ['M','F']:
        make(args.input/('HV_'+sex+'_Lean.glb'),args.output/('Workshop_'+sex+'.glb'),sex,args.preview)
