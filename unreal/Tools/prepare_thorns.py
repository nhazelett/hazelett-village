"""Convert the game's four credited, private GLBs. Run with Python and Blender's bpy."""
import argparse
import json
from pathlib import Path
import struct

import bpy
from mathutils import Vector

parser = argparse.ArgumentParser()
parser.add_argument('meshy', type=Path, help='Original game/art/meshy folder')
parser.add_argument('destination', type=Path, help='Unreal project/Local/Whisperwood')
args = parser.parse_args()
args.destination.mkdir(exist_ok=True, parents=True)


def convert(name, relative, extent, pivot=None):
    src = args.meshy / (relative+'.glb')
    output = args.destination / (name+'.fbx')
    texture = args.destination / ('T_'+name+'.jpg')
    if output.exists() or texture.exists():
        raise FileExistsError(name)
    # Copy the embedded base color JPEG as-is. The original sources stay read-only.
    data = src.read_bytes()
    n = struct.unpack_from('<I', data, 12)[0]
    gltf = json.loads(data[20:20+n])
    pbr = gltf['materials'][0]['pbrMetallicRoughness']
    image = gltf['images'][gltf['textures'][pbr['baseColorTexture']['index']]['source']]
    assert image['mimeType'] == 'image/jpeg'
    view = gltf['bufferViews'][image['bufferView']]
    i = 28+n+view.get('byteOffset', 0)
    albedo = data[i:i+view['byteLength']]
    assert albedo.startswith(b'\xff\xd8')

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src))
    body, = [o for o in bpy.context.scene.objects if o.type=='MESH']
    mesh = body.data
    body.name = mesh.name = name
    body.data.materials.clear()
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    zs = [v.co.z for v in mesh.vertices]
    # Local Z follows the blade from the closed hand. The walking meshes
    # rotate around the centre of the four feet. Shield origin is the boss.
    scale = extent/(max(zs)-min(zs))
    legs = name.startswith('Thorn')
    attrs = mesh.color_attributes.new(name='Stride',type='BYTE_COLOR',domain='CORNER') if legs else None
    for v in mesh.vertices:
        x,y,z = v.co
        if legs:
            v.co = Vector((x,y,z-min(zs)))*scale
        elif pivot is not None:
            v.co = Vector((x,-y,pivot-z))*scale
        else:
            v.co *= scale
    if legs:
        for loop in mesh.loops:
            x,y,z = mesh.vertices[loop.vertex_index].co
            # Diagonal pairs raise alternate feet below the thorn ball.
            weight = min(1.,max(0.,(.35-z)/.27))*min(1.,max(0.,(abs(x)+abs(y)-.18)/.21))
            attrs.data[loop.index].color = (weight,0,0,1) if x*y>=0 else (0,weight,0,1)
    mesh.update()
    result=bpy.ops.export_scene.fbx(filepath=str(output), use_selection=True, object_types={'MESH'},
        axis_forward='-Y',axis_up='Z', apply_unit_scale=True, apply_scale_options='FBX_SCALE_NONE',
        bake_anim=False,mesh_smooth_type='FACE',colors_type='LINEAR',use_custom_props=False)
    assert 'FINISHED' in result
    texture.write_bytes(albedo)
    print(name, len(mesh.vertices), tuple(round(v,3) for v in body.dimensions))


convert('ThornGreen','creatures/thornling',1.02)
convert('ThornDry','creatures/thornling_dry',1.02)
convert('IronOne','weapons/sword_l1',.95,.68)
convert('RoundGuard','weapons/shield',.56)
