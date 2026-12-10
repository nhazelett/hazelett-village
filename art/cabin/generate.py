"""Run with blender --background --python art/cabin/generate.py (or pass -- DIRECTORY)."""
from pathlib import Path
import sys
import math
ROOT=Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT))
import bpy
from palette import write_palette
from meshkit import Model
import cabin as c
import clearing as v

def make_models():
    definitions={
        "floor":c.floor, "wall":lambda m:c.logwall(m,"wall"), "doorway":lambda m:c.logwall(m,"doorway"),
        "door":lambda m:c.door(m,False), "door_open":lambda m:c.door(m,True), "window":lambda m:c.logwall(m,"window"),
        "roof":c.roof, "flat_roof":c.flat_roof, "garden_bed":c.garden_bed, "ridge":c.ridge, "pillar":c.pillar, "stairs":c.stairs, "fence":c.fence_gate,
        "gate":lambda m:c.fence_gate(m,True), "gate_open":lambda m:c.fence_gate(m,True,True),
        "bench":c.bench, "wood_crate":lambda m:c.crate(m,.96,.78,.76,False),
        "lantern":lambda m:v.lantern(m,False), "hanging_lantern":lambda m:v.lantern(m,True),
        "request_board":v.notice_board, "stockpile":lambda m:c.crate(m,1.16,.86,.9,True),
        "supply_log":lambda m:m.beam((0,0,-.26),(0,0,.26),.17,.17,c.BARK,sides=8),
        "supply_stone":lambda m:m.stone((0,0,0),(.205,.175,.208),11,"granite"), "campfire":v.hearth, "flame":v.flame}
    definitions.update({"log_free_end":c.wall_end, "log_corner":c.saddle_corner})
    for kind in ("wall","doorway","window"):
        for suffix,left,right in [("_left",True,False),("_right",False,True),("_both",True,True)]:
            definitions[kind+suffix] = lambda m,k=kind,l=left,r=right: c.logwall(m,k,l,r)
    for name,build in definitions.items():
        model=Model()
        build(model)
        triangles=sum(len(face)-2 for face,_,_ in model.faces)
        if triangles >= 1000: raise ValueError(f"{name}: {triangles} triangles")
        print(f"CABIN_MESH {name} {triangles}")
        yield name,model

def material(name,img,glow):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    bsdf=nodes.get("Principled BSDF")
    texture=nodes.new("ShaderNodeTexImage")
    texture.image=img
    mat.node_tree.links.new(texture.outputs["Color"],bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value=.88
    if glow:
        socket=bsdf.inputs.get("Emission Color") or bsdf.inputs["Emission"]
        mat.node_tree.links.new(texture.outputs["Color"],socket)
        bsdf.inputs["Emission Strength"].default_value=.42
    return mat

def export(out):
    out.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path=out/"palette.png"
    write_palette(path)
    atlas=bpy.data.images.load(str(path))
    mats=[material("Village palette",atlas,False),material("Lamplight",atlas,True)]
    for name,model in make_models():
        verts=[]; indices=[]; lookup={}
        for face,_,_ in model.faces:
            polygon=[]
            for x,y,z in face:
                co=(x,-z,y)
                if co not in lookup:
                    lookup[co]=len(verts); verts.append(co)
                polygon.append(lookup[co])
            indices.append(polygon)
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata(verts,[],indices)
        mesh.update()
        obj=bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
        for mat in mats: mesh.materials.append(mat)
        uv=mesh.uv_layers.new(name="Palette")
        for poly,(_,coords,glow) in zip(mesh.polygons,model.faces):
            poly.material_index=int(glow)
            for loop,coordinate in zip(poly.loop_indices,coords):
                uv.data[loop].uv=coordinate
    atlas.pack()
    bpy.ops.wm.save_as_mainfile(filepath=str(out/"cabin-kit.blend"),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(out/"cabin-kit.glb"),export_format="GLB",export_yup=True,export_cameras=False,export_lights=False,export_animations=False)

if __name__=="__main__":
    if "--" in sys.argv:
        export(Path(sys.argv[sys.argv.index("--")+1]).resolve())
    else:
        export(ROOT)
        target=ROOT.parents[1]/"game"/"art"/"cabin"/"cabin-kit.glb"
        target.parent.mkdir(parents=True,exist_ok=True)
        (ROOT/"cabin-kit.glb").replace(target)
