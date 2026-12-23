"""Read approved files without saving them. Write one kit-compatible static mesh per look."""
from pathlib import Path
import sys,json,re
import bpy,numpy as np
from build_kit_shapes import Mesh,WOOD,METAL,GLOW,PLASTER,STONE,TILE,STRAW
root=Path(__file__).resolve().parents[1]
index=Path(sys.argv[1]).resolve()
out=root/'Local'/'Exteriors'
out.mkdir(parents=True,exist_ok=True)
def get(seq,k,n,dtype=np.float32):
    v=np.empty(n*len(seq),dtype)
    seq.foreach_get(k,v)
    return v.reshape(-1,n)

def pigment(m):
    if m is None: return [.57,.35,.19,.06]
    name=m.name.lower()
    rgb=np.array(m.diffuse_color[:3])
    bs=next((n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None) if m.node_tree else None
    kind=WOOD
    if bs and bs.inputs['Emission Strength'].default_value>0:
        kind=GLOW
        rgb*=.27
    elif bs and bs.inputs['Metallic'].default_value>.2:kind=METAL
    elif re.search('clay|slate|shingle|roof|tile|terracotta',name):kind=TILE
    elif re.search('rock|stone|mortar|grout|brick|granite|joint|basalt',name):kind=STONE
    elif re.search('plaster|limewash|cream|render|stucco',name):kind=PLASTER
    elif not re.search('oak|wood|timber|board|chestnut|pine|beam|cedar|spruce|plank|walnut|bark',name):kind=STRAW
    return [*np.power(np.clip(rgb,0,1),1/2.2),(32*kind+16)/255]

def build(row):
    src=index.parent.parent/row['source']
    bpy.ops.wm.open_mainfile(filepath=str(src),load_ui=False,use_scripts=False)
    scene=bpy.context.scene
    group,=[c for c in scene.collection.children if not c.name.upper().startswith('SET') and len(c.all_objects)>200]
    pieces=[o for o in group.all_objects if o.type in {'MESH','CURVE','FONT','SURFACE'} and not o.hide_render and not any(c.hide_render for c in o.users_collection)]
    # The game owns Soot, the working anvil, hammer and bellows.
    if row['lot']=='forge':
        pieces=[o for o in pieces if not any(c.name.startswith(('09 ','11 ','13 ')) for c in o.users_collection)]
    # Keep the profile bevels and omit submillimetre edges.
    for o in pieces:
        for mod in o.modifiers:
            mod.show_viewport=mod.show_render
            if mod.type=='BEVEL':
                mod.segments=1
                if mod.width<.0015:mod.show_viewport=False
        if o.type=='CURVE':
            o.data.bevel_resolution=min(o.data.bevel_resolution,1)
            o.data.resolution_u=min(o.data.resolution_u,5)
    dg=bpy.context.evaluated_depsgraph_get()
    colors={m.name:pigment(m) for m in bpy.data.materials}
    chunks=[];faces=[];total=0
    # -Y faces the street in the art files. In plot space the street is +X.
    basis=np.array([[0,-1,0],[-1,0,0],[0,0,1]],dtype='f')
    foot=next((o for o in pieces if o.name=='Footing'),None)
    print(row['look'],group.name,len(pieces),'base',list(np.round(foot.dimensions[:2],2)) if foot else '-',row['width'],row['depth'])
    for orig in pieces:
        obj=orig.evaluated_get(dg)
        mesh=obj.to_mesh()
        if not mesh:continue
        if len(mesh.polygons)==0:
            obj.to_mesh_clear();continue
        world=np.array(obj.matrix_world,dtype='f')
        A=basis@world[:3,:3]
        if abs(np.linalg.det(A))<1.e-14:
            obj.to_mesh_clear();continue
        tri=get(mesh.loop_triangles,'loops',3,np.int32)
        if np.linalg.det(A)<0:tri=tri[:,::-1]
        ind=get(mesh.loops,'vertex_index',1,np.int32).ravel()
        v=get(mesh.vertices,'co',3)[ind]
        p=(v@A.T+basis@world[:3,3])*100
        n=get(mesh.corner_normals,'vector',3)@np.linalg.inv(A)
        n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-8)
        mats=np.array([colors.get(m.name) if m else pigment(None) for m in mesh.materials] or [pigment(None)],dtype='f')
        ci=np.repeat(get(mesh.polygons,'material_index',1,np.int32).ravel(),get(mesh.polygons,'loop_total',1,np.int32).ravel())
        # Project each piece across its two broadest axes for directional grain.
        axes=np.argsort(np.ptp(v,axis=0)*np.linalg.norm(A,axis=0))[::-1][:2]
        uv=(v*np.linalg.norm(A,axis=0))[:,axes]
        chunks.append(np.column_stack((p,n,uv,mats[ci])))
        faces.append(tri+total)
        total+=len(p)
        obj.to_mesh_clear()
    pts=np.concatenate(chunks)
    assert np.isfinite(pts).all()
    faces=np.concatenate(faces)
    a,b,c=pts[faces,:3].transpose(1,0,2)
    faces=faces[np.linalg.norm(np.cross(b-a,c-a),axis=1)>.0005]
    # Weld only vertices with identical normals, material and texture coordinates.
    raw=np.ascontiguousarray(pts.round(5))
    _,idx,remap=np.unique(raw.view('V48').ravel(),return_index=True,return_inverse=True)
    raw=pts[idx]
    kit=Mesh()
    kit.points=raw[:,:3];kit.normals=raw[:,3:6];kit.uvs=raw[:,6:8];kit.colors=raw[:,8:12];kit.faces=remap.ravel()[faces]
    assert 10000<len(faces)<2000000 and np.abs(kit.points).max()<1400
    name='VillageLot_'+row['look']
    kit.glb(out/(name+'.glb'))
    print('Wrote',name,len(faces),'triangles',kit.points.min(0).round(1),kit.points.max(0).round(1),flush=True)
if __name__=='__main__':
    for row in json.loads(index.read_bytes()):
        if len(sys.argv)==2 or row['look'] in sys.argv[2:]:build(row)
