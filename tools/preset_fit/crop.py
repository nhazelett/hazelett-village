from pathlib import Path
import json,bpy,bmesh
from mathutils import Matrix,Vector
from math import radians


def under_hat(base, row):
    src=base/(row["id"]+".glb")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src))
    ob=next(o for o in bpy.context.scene.objects if o.type=='MESH')
    bm=bmesh.new()
    bm.from_mesh(ob.data)
    pitch=Matrix.Rotation(radians(row["rotation_degrees"][0]),3,'X')
    offset=Vector(row["offset"])
    scale=row['scale']
    # Work in Godot head space. In Blender the face points towards -Y.
    for v in bm.verts:
        x,y,z=v.co
        v.co=pitch@Vector((x,z,-y))*scale+offset
    bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(0,.142,0),plane_no=(0,1,0),clear_outer=True)
    for v in bm.verts:
        x,y,z=v.co
        taper=min(1,max(0,(y+.06)/.19))
        r=.103/max(.103,(x*x+(z+.009)**2)**.5)
        factor=1-(1-r)*taper
        x,y,z=pitch.inverted()@(Vector((x*factor,y,(z+.009)*factor-.009))-offset)/scale
        v.co=(x,-z,y)
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    print(row['id'],len(ob.data.polygons))
    bpy.ops.export_scene.gltf(filepath=str(base/(row["id"]+"_underhat.glb")),export_format='GLB',export_animations=False,export_image_format='AUTO')
