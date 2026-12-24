"""Adapt the existing work grip to the standard hand without touching the face.

Run with the exported scratch FBXs. Only vertices weighted to the right hand
are included. Distances and the pen's barrel are in bind-space centimetres.
"""
from pathlib import Path
import argparse

import bpy
from mathutils.kdtree import KDTree
import numpy as np


def points(path):
    if not bpy.app.background:
        raise RuntimeError('Use a standalone Python process with bpy and copies of the bind meshes')
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(path),use_anim=False)
    obj,=[o for o in bpy.context.scene.objects if o.type=='MESH' and len(o.data.vertices)>5000]
    transform=np.array(obj.matrix_world)

    def read(data):
        v=np.empty(len(data)*3,dtype=np.float32)
        data.foreach_get('co',v)
        return (v.reshape(-1,3)@transform[:3,:3].T+transform[:3,3])*[100,-100,100]

    keep=np.array([any(obj.vertex_groups[w.group].name=='HandR' and w.weight>.3 for w in v.groups)
                   for v in obj.data.vertices])
    rest=read(obj.data.vertices)[keep]
    grip=obj.data.shape_keys.key_blocks.get('CraftGrip')
    return rest,read(grip.data)[keep] if grip else None


def fit(folder):
    source,curled=points(folder/'river1.fbx')
    hand,_=points(folder/'VillageHale.fbx')
    tree=KDTree(len(source))
    for i,v in enumerate(source):
        tree.insert(v,i)
    tree.balance()
    # The NPC mesh has a different triangulation on the same standard body.
    # Interpolate displacements, not positions. Keep the cuff in bind space.
    moved=[]
    for v in hand:
        hits=tree.find_n(v,5)
        assert hits[0][2]<.55, (v,hits[0][2])
        weights=[1./(.00002+d*d) for _,i,d in hits]
        moved.append(np.average([curled[i]-source[i] for _,i,d in hits],0,weights=weights))
    moved=np.array(moved)
    # The index finger sits further down a pen than around a broad tool.
    # Close just the inner grip to the barrel and taper off toward the wrist.
    centre=np.array([-46.06473,5.35704,87.41709])
    axis=np.array([-.90281,.420667,.089294])
    distance=hand+moved-centre
    along=distance@axis
    radius=distance-along[:,None]*axis
    r=np.linalg.norm(radius,axis=1)
    inward=np.minimum(.93*np.maximum(r-1.04,0),np.clip(1.40-.145*along,.60,1.68))
    inward*=np.clip((8.1-r)/3.4,0,1)*np.clip((97-hand[:,2])/3,0,1)
    moved-=radius*(inward/np.maximum(r,.01))[:,None]
    mask=np.linalg.norm(moved,axis=1)>.001
    assert mask.sum()>800 and np.isfinite(moved).all()
    with (folder/'WritingHand.csv').open('x',encoding='ascii') as out:
        np.savetxt(out,np.c_[hand[mask],moved[mask]],fmt='%.6f',delimiter=',')
    print('WRITING',mask.sum(),'right hand vertices')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('study',type=Path)
    fit(parser.parse_args().study)
