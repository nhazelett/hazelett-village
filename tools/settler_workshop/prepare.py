"""Fit six intact heads to the two private Lean rigs for the standalone creator study."""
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

def make(src,dest,sex,detail=None):
    import heads, portrait_faces, portrait_hair, portrait_clothes, portrait_boots, portrait_trousers
    sources=[source(src.parent/f'HV_{sex}_{k}.glb') for k in heads.DONORS]
    obj,prim,a,p,tri,uv,col=sources[0]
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
    neck=doc['skins'][0]['joints'].index(next(i for i,k in enumerate(doc['nodes']) if k.get('name')=='neck_01'))
    base,sections,theta=heads.split(sex,sources)

    def texture(donor,slot):
        # Copy only the required maps. Higher resolution albedo can be
        # supplied without inflating the other maps or changing the UVs.
        from copy import deepcopy
        material=deepcopy(donor.doc['materials'][0])
        material['name']=f'Skin{slot}'
        pbr=material['pbrMetallicRoughness']
        pbr.pop('metallicRoughnessTexture',None)
        pbr['metallicFactor']=0.
        for key,entry in [('color',pbr['baseColorTexture']),('bump',material['normalTexture'])]:
            if slot==0 and (not detail or key=='bump'):
                continue
            original=donor
            if key=='color' and detail:
                original=Glb(detail/f'HV_{sex}_{heads.DONORS[slot]}.glb')
                raw=original.doc['meshes'][0]['primitives'][0]['attributes']
                assert np.array_equal(original.array(raw['TEXCOORD_0']),sources[slot][5])
            tex=original.doc['textures'][entry['index']]
            image=original.doc['images'][tex['source']]
            payload=clean_image(original.image(tex['source']))
            data.extend(b'\0'*(-len(data)%4))
            doc['bufferViews'].append(dict(buffer=0,byteOffset=len(data),byteLength=len(payload)))
            data.extend(payload)
            doc['images'].append(dict(bufferView=len(doc['bufferViews'])-1,mimeType=image['mimeType']))
            entry['index']=len(doc['textures'])
            doc['textures'].append(dict(source=len(doc['images'])-1))
        doc['materials'].append(material)
        return len(doc['materials'])-1

    def surface(section,slot,material):
        v,coords,ns,t=section.mesh(base,theta)
        # Evaluate the same neck weights on both rims. The entire chin and
        # face travel with the head, including the underside of the jaw.
        blend=heads.ease(base.h,1.613-(.030*heads.ease(.005,.055,v[:,2])),v[:,1])
        fraction=.44+.56*blend
        ji=np.tile([head,neck,0,0],(len(v),1))
        w=np.zeros((len(v),4))
        w[:,0]=fraction
        w[:,1]=1.-fraction
        if not section.upper:
            ids=section.inside
            count=len(ids)
            near=heads.ease(base.h-.023,base.h,v[:count,1])[:,None]
            ji[:count],w[:count]=transfer((np.column_stack((ids,len(p)+np.arange(count))),
                np.hstack((1.-near,near))),np.vstack((a['JOINTS_0'],ji[:count])),
                np.vstack((a['WEIGHTS_0'],w[:count])))
        geom=norm(v,t)
        # Take fine skin detail from the original normals. At the neck
        # transition fade to the fitted surface and then the common rim.
        band=heads.ease(0,.008,abs(v[:,1]-base.h))*(1-heads.ease(.019,.050,abs(v[:,1]-base.h)))
        n=unit(ns+(geom-ns)*band[:,None])
        if section.upper:
            # Soften lighting across coarse facial facets while retaining the
            # original positions, UVs and skin detail. UV seams share a normal.
            _,index=np.unique(np.round(v,6),axis=0,return_inverse=True)
            index=index.reshape(-1)
            for _ in range(2):
                smooth=np.zeros_like(n)
                for k in range(3):
                    np.add.at(smooth,index[t[:,k]],n[t[:,(k+1)%3]]+n[t[:,(k+2)%3]])
                strength=heads.ease(.001,.009,v[:,1]-base.h)*(.29+.44*(1.-heads.ease(1.607,1.644,v[:,1])))
                n=unit(n+(unit(smooth[index])-n)*strength[:,None])
        attrs={'POSITION':array(v,'VEC3'),'NORMAL':array(n,'VEC3'),
               'TEXCOORD_0':array(coords,'VEC2'),
               'TEXCOORD_1':array(v[:,[0,1]],'VEC2'),
               'COLOR_0':array(np.column_stack([v[:,2]+.5,np.ones((len(v),2))]),'VEC3'),
               'JOINTS_0':array(ji,'VEC4',5123),'WEIGHTS_0':array(w,'VEC4')}
        result={'attributes':attrs,'indices':array(t.ravel(),'SCALAR',5125),'material':material}
        if not section.upper:
            prim.update(result)
            return
        forms=portrait_faces.build(sex,slot,v)
        result['targets']=[{'POSITION':array(d,'VEC3'),'NORMAL':array(norm(v+d,t)-geom,'VEC3')}
                           for d in forms.values()]
        name=f'Head{slot}'
        doc['scenes'][doc.get('scene',0)]['nodes'].append(len(doc['nodes']))
        doc['nodes'].append({'name':name,'mesh':len(doc['meshes']),'skin':0})
        doc['meshes'].append(dict(name=name,primitives=[result],
                                  extras={'targetNames':list(forms)},weights=[0.]*len(forms)))

    doc['meshes'][0]['name']='Torso'
    surface(base,0,0)
    info={'hair':['Original'],'outfits':['Base layers'],'beard':sex=='M','heads':[]}
    for i,section in enumerate(sections):
        material=texture(sources[i][0],i) if i or detail else 0
        surface(section,i,material)
        info['heads'].append({'offset':(np.array(heads.OFFSETS[sex][i])/1000).tolist(),
                              'pupils':(np.array(heads.LANDMARKS[sex][i][:4])/1000).tolist()})
        hair=portrait_hair.fit(sex,i,section.p,sections[0].p)
        for tag,items in hair.items():
            if tag=='Beard':
                attach(f'Beard{i}',items)
            else:
                if i==0: info['hair'].append(tag)
                attach(f'Hair{info["hair"].index(tag)}For{i}',items)
    wardrobe=portrait_clothes.build(sex,p,tri,uv,col)
    for tag,items in wardrobe.items():
        attach('Outfit'+str(len(info['outfits'])),items)
        info['outfits'].append(tag)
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
    ap.add_argument('--detail',type=Path,help='Matching high-resolution source rigs for portrait textures.')
    args=ap.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    for sex in ['M','F']:
        make(args.input/('HV_'+sex+'_Lean.glb'),args.output/('Workshop_'+sex+'.glb'),sex,args.detail)
