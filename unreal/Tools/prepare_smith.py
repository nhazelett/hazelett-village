"""Offline export for the smith. Use Python with bpy, outside the editor."""
import argparse
import json
from pathlib import Path
import struct

import bpy


def prepare(root):
    if not bpy.app.background:
        raise RuntimeError('Use a standalone Python process with bpy and a fresh output directory')
    source=Path(__file__).resolve().parents[2]/'game/art/meshy/weapons/hammer_l1.glb'
    root.mkdir(parents=True,exist_ok=False)
    # Copy the original albedo bytes, ignoring normal and roughness maps.
    data=source.read_bytes()
    magic,version,size,n,kind=struct.unpack_from('<4sIII4s',data)
    assert (magic,version,size,kind)==(b'glTF',2,len(data),b'JSON')
    glb=json.loads(data[20:20+n])
    color=glb['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']
    image=glb['images'][glb['textures'][color]['source']]
    assert image['mimeType']=='image/jpeg'
    view=glb['bufferViews'][image['bufferView']]
    start=28+n+view.get('byteOffset',0)
    texture=data[start:start+view['byteLength']]
    assert texture.startswith(b'\xff\xd8')
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    hammer,=[item for item in bpy.context.scene.objects if item.type=='MESH']
    hammer.name='SmithHammer'
    mesh=hammer.data
    mesh.name=hammer.name
    mesh.transform(hammer.matrix_world)
    hammer.matrix_world.identity()
    # The battle hammer becomes a one-hand forging hammer. Put the origin
    # at the heel, with the head across X and the shaft along Z.
    base=min(v.co.z for v in mesh.vertices)
    for v in mesh.vertices:
        v.co.z-=base
        v.co*=.30
    mesh.materials.clear()
    mesh.update()
    bpy.context.view_layer.update()
    assert all(abs(a-b)<.001 for a,b in zip(hammer.dimensions,(.1793,.0765,.571))),list(hammer.dimensions)
    bpy.ops.object.select_all(action='DESELECT')
    hammer.select_set(True)
    bpy.context.view_layer.objects.active=hammer
    bpy.ops.export_scene.fbx(filepath=str(root/'SmithHammer.fbx'),use_selection=True,
                             add_leaf_bones=False,bake_anim=False,apply_unit_scale=True,
                             axis_forward='-Y',axis_up='Z',mesh_smooth_type='FACE')
    (root/'T_SmithHammer.jpg').write_bytes(texture)
    print('SMITH export',len(mesh.vertices),len(mesh.polygons),list(hammer.dimensions))


if __name__=='__main__':
    cli=argparse.ArgumentParser()
    cli.add_argument('--output',type=Path,default=Path(__file__).resolve().parents[1]/'Local/Smith')
    prepare(cli.parse_args().output)
