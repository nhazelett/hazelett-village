"""Render a head GLB/OBJ front-on with an orthographic camera (bpy, Cycles).
usage: python3 render.py mesh.glb out.png [--size 1024] [--frame cx,cy,half] [--yaw deg] [--vcol]
--frame fixes the ortho window (metres, mesh space) so renders are comparable.
Prints the frame used as JSON so pixel <-> mesh mapping is known.
"""
import sys, json, math, argparse
import bpy, mathutils

ap = argparse.ArgumentParser()
ap.add_argument('mesh'); ap.add_argument('out')
ap.add_argument('--size', type=int, default=1024)
ap.add_argument('--frame', default='')
ap.add_argument('--yaw', type=float, default=0.0)
ap.add_argument('--vcol', action='store_true')
ap.add_argument('--keep', action='store_true', help='keep textured materials; vertex-colour the rest')
ap.add_argument('--samples', type=int, default=32)
a = ap.parse_args()

bpy.ops.wm.read_factory_settings(use_empty=True)
if a.mesh.endswith('.obj'):
    bpy.ops.wm.obj_import(filepath=a.mesh, forward_axis='NEGATIVE_Z', up_axis='Y')
else:
    bpy.ops.import_scene.gltf(filepath=a.mesh)
objs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
ob = objs[0]
# glTF +Y up/+Z forward -> Blender Z up/-Y forward. Mesh space (x, y, z) == Blender (x, -z... ) handled by importer.
mat = bpy.data.materials.new('clay'); mat.use_nodes = True
bsdf = mat.node_tree.nodes['Principled BSDF']
if a.vcol or a.keep:
    attr = mat.node_tree.nodes.new('ShaderNodeVertexColor')
    names = [c.name for c in ob.data.color_attributes]
    attr.layer_name = names[0] if names else ''
    mat.node_tree.links.new(attr.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = 0.6
    bsdf.inputs['Subsurface Weight'].default_value = 0.08
else:
    bsdf.inputs['Base Color'].default_value = (0.62, 0.55, 0.5, 1)
    bsdf.inputs['Roughness'].default_value = 0.7
def has_tex(o):
    return any(n.type == 'TEX_IMAGE' for ms in o.material_slots if ms.material and ms.material.use_nodes for n in ms.material.node_tree.nodes)
for o in objs:
    if a.keep and has_tex(o):
        for ms in o.material_slots:
            b = ms.material.node_tree.nodes.get('Principled BSDF')
            if b: b.inputs['Subsurface Weight'].default_value = 0.08
        for p in o.data.polygons: p.use_smooth = True
        continue
    o.data.materials.clear(); o.data.materials.append(mat)
    for p in o.data.polygons: p.use_smooth = True

# world bounds in Blender space
import numpy as np
vs = np.array([ob.matrix_world @ v.co for v in ob.data.vertices])
if a.frame:
    cx, cy, half = map(float, a.frame.split(','))   # cx = blender x, cy = blender z
else:
    cx = 0.0; cy = (vs[:, 2].max() + vs[:, 2].min()) / 2; half = (vs[:, 2].max() - vs[:, 2].min()) / 2 * 1.05
piv = mathutils.Vector((0, 0, cy))
cam_d = bpy.data.cameras.new('cam'); cam_d.type = 'ORTHO'; cam_d.ortho_scale = 2 * half
cam = bpy.data.objects.new('cam', cam_d); bpy.context.scene.collection.objects.link(cam)
yaw = math.radians(a.yaw)
dist = 2.0
cam.location = (cx + dist * math.sin(yaw), -dist * math.cos(yaw), cy)
cam.rotation_euler = (math.radians(90), 0, yaw)
bpy.context.scene.camera = cam
# soft lights: big front-top key + fill + rim
def area(name, loc, energy, size):
    l = bpy.data.lights.new(name, 'AREA'); l.energy = energy; l.size = size
    o = bpy.data.objects.new(name, l); o.location = loc
    d = mathutils.Vector((cx, 0, cy)) - mathutils.Vector(loc)
    o.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(o)
area('key', (0.6, -1.6, cy + 0.8), 30, 1.5)
area('fill', (-0.9, -1.4, cy + 0.1), 14, 1.5)
area('rim', (0.0, 1.5, cy + 0.6), 10, 1.0)
w = bpy.data.worlds.new('w'); w.use_nodes = True
w.node_tree.nodes['Background'].inputs[0].default_value = (0.18, 0.19, 0.2, 1)
w.node_tree.nodes['Background'].inputs[1].default_value = 0.6
bpy.context.scene.world = w
s = bpy.context.scene
s.render.engine = 'CYCLES'; s.cycles.samples = a.samples; s.cycles.use_denoising = True
s.cycles.device = 'CPU'
s.render.resolution_x = s.render.resolution_y = a.size
s.view_settings.view_transform = 'Standard'
s.render.filepath = a.out
bpy.ops.render.render(write_still=True)
print('FRAME', json.dumps({'cx': float(cx), 'cy': float(cy), 'half': float(half), 'size': a.size}))
