"""Blender weld, decimation, and UV-preserving repair at touching legs.
Use only in a fresh background process. Scene reset discards any open document.
"""
from collections import defaultdict
from io import BytesIO
import bpy
import bmesh
import numpy as np
from PIL import Image
from glb import require


def get(seq, key, dtype, dim):
    arr = np.empty((len(seq) * dim,), dtype=dtype)
    seq.foreach_get(key, arr)
    return arr.reshape(-1, dim)


def prepare(model, profile):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(model.path))
    o = next((o for o in bpy.context.scene.objects if o.type == 'MESH'))
    bpy.context.view_layer.objects.active = o
    if o.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=5e-06)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = True
    bm.normal_update()
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()
    v = get(o.data.vertices, 'co', np.float32, 3)
    group = o.vertex_groups.new(name='Body')
    x = np.abs(v[:, 0])
    h = v[:, 2] + 0.91885
    for weight, mask in [(1.0, np.ones_like(x, bool)), (0.45, (h > 1.32) & (x > 0.72)), (0.25, (h > 1.57) & (x < 0.15))]:
        group.add(np.where(mask)[0].tolist(), weight, 'REPLACE')
    mod = o.modifiers.new(name='Reduce', type='DECIMATE')
    mod.ratio = min(1.0, 49000 / len(o.data.polygons))
    mod.use_collapse_triangulate = True
    mod.vertex_group = group.name
    mod.vertex_group_factor = 0.0
    bpy.ops.object.modifier_apply(modifier=mod.name)
    mesh = o.data
    mesh.update()
    coords = get(mesh.vertices, 'co', np.float32, 3)
    coords = coords[:, [0, 2, 1]]
    coords[:, 2] *= -1
    if profile['shape'] == 'heavy':
        coords[:, 1] += 0.91885
    else:
        coords[:, 1] -= coords[:, 1].min()
        coords *= 1.84 / coords[:, 1].max()
    corner = get(mesh.loops, 'vertex_index', np.int32, 1).ravel()
    uv = get(mesh.uv_layers[0].data, 'uv', np.float32, 2)
    uv[:, 1] = 1.0 - uv[:, 1]
    key = np.column_stack([corner, uv.round(7)])
    u, ix, rev = np.unique(key, axis=0, return_index=True, return_inverse=True)
    data = dict(p=coords[corner[ix]], uv=uv[ix], tri=rev.reshape(-1, 3), ii=corner[ix])
    if profile['split']:
        data = repair(model, data, profile['split'])
    require(len(data['p']) <= 65535, 'Too many UV vertices for the 16-bit index buffer')
    ids = np.unique(data['ii'])
    require(np.array_equal(ids, np.arange(len(ids))), 'Remove unreferenced mesh vertices')
    return data


def setup(a):
    _, ui = np.unique(a['ii'], return_index=True)
    vs = a['p'][ui]
    fs = a['ii'][a['tri']]
    uv = a['uv'][a['tri']]
    m = bpy.data.meshes.new('test')
    m.from_pydata(vs.tolist(), [], fs.tolist())
    l = m.uv_layers.new()
    l.data.foreach_set('uv', uv.ravel())
    bm = bmesh.new()
    bm.from_mesh(m)
    bm.normal_update()
    bpy.data.meshes.remove(m)
    ycut = 0.95
    sel = [f for f in bm.faces if min((v.co.y for v in f.verts)) < ycut and min((v.co.x for v in f.verts)) <= 0 <= max((v.co.x for v in f.verts))]
    geom = set(sel)
    for f in sel:
        geom.update(f.edges)
        geom.update(f.verts)
    q = bmesh.ops.bisect_plane(bm, geom=list(geom), dist=1e-07, plane_co=(0, 0, 0), plane_no=(1, 0, 0), use_snap_center=True)
    edges = [e for e in q['geom_cut'] if isinstance(e, bmesh.types.BMEdge)]
    return (bm, edges)


def comps(edges):
    lookup = defaultdict(list)
    for e in edges:
        for v in e.verts:
            lookup[v].append(e)
    todo = set(edges)
    blocks = []
    while todo:
        x = todo.pop()
        stack = [x]
        part = [x]
        while stack:
            for v in stack.pop().verts:
                for e in lookup[v]:
                    if e not in todo:
                        continue
                    todo.remove(e)
                    stack.append(e)
                    part.append(e)
        vs = set((v for e in part for v in e.verts))
        blocks.append((min((v.co.y for v in vs)), max((v.co.y for v in vs)), len(part), sum((len(lookup[v]) != 2 for v in vs)), part))
    return sorted(blocks, key=lambda k: k[0])


def repair(model, src, split):
    bm, edges = setup(src)
    uv_layer = bm.loops.layers.uv.active
    groups = comps(edges)
    seams = [e for y1, y2, _, _, part in groups if y1 < 0.82 for e in part if max((v.co.y for v in e.verts)) < split['crotch']]
    bmesh.ops.split_edges(bm, edges=seams)
    bounds = [e for e in bm.edges if e.is_boundary]
    sides = {}
    caps = []
    for a, b, c, d, e in comps(bounds):
        per_side = {1: [], -1: []}
        for ed in e:
            face = ed.link_faces[0]
            side = 1 if face.calc_center_median().x > 0 else -1
            per_side[side].append(ed)
            for v in ed.verts:
                sides[v] = side if v not in sides or sides[v] == side else 0
        if all(per_side.values()):
            endpoints = [v for v in {v for ed in e for v in ed.verts} if not sides[v]]
            require(len(endpoints) == 2, 'Unexpected thigh seam. Check split.crotch')
            bridge = bm.edges.new(endpoints)
            for arr in per_side.values():
                arr.append(bridge)
        for side, es in per_side.items():
            if not es:
                continue
            new = bmesh.ops.triangle_fill(bm, edges=es, use_beauty=True, use_dissolve=False)
            faces = [f for f in new['geom'] if isinstance(f, bmesh.types.BMFace)]
            if len(faces) != len(es) - 2:
                print('fill warning', a, b, len(faces), len(es) - 2)
            caps.extend(faces)
            for f in faces:
                f.material_index = 1
    require(not any((e.is_boundary for e in bm.edges)), 'Open boundary after thigh repair')
    if split['cut_hem']:
        sel = [f for f in caps if min((v.co.y for v in f.verts)) < split['hem'] < max((v.co.y for v in f.verts))]
        geom = set(sel)
        for f in sel:
            geom.update(f.edges)
            geom.update(f.verts)
        bmesh.ops.bisect_plane(bm, geom=list(geom), dist=1e-07, plane_co=(0, split['hem'], 0), plane_no=(0, 1, 0), use_snap_center=False)
        for v in bm.verts:
            if abs(v.co.x) < 1e-07 and abs(v.co.y - split['hem']) < 0.0001 and (v not in sides):
                x = sum((sides.get(e.other_vert(v), 0) for e in v.link_edges))
                require(x != 0, 'Ambiguous leg side. Inspect the shorts hem')
                sides[v] = 1 if x > 0 else -1
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    require(all((e.is_manifold for e in bm.edges)), 'Non-manifold repaired mesh')
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    # Preserve all original UVs. Project the small inner surfaces onto uniform neighboring skin or cloth.
    image_index = model.doc['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']
    albedo = model.doc['textures'][image_index]['source']
    with Image.open(BytesIO(model.image(albedo))) as image:
        im = np.asarray(image.convert('RGB'))
    uv = src['uv']
    p = src['p']
    H, W = im.shape[:2]

    def select_color(h_min, h_max, light):
        cand = np.where((p[:, 1] > h_min) & (p[:, 1] < h_max) & (abs(p[:, 0]) < 0.095))[0]
        if len(cand) < 3:
            cand = np.where((p[:, 1] > h_min) & (p[:, 1] < h_max))[0]
        require(len(cand) > 0, 'No sample points for the leg cap')
        if len(cand) > 3000:
            cand = cand[::2]
        u = uv[cand]
        c = (u[:, 0] * W).astype(int)
        r = (u[:, 1] * H).astype(int)
        rgb = im[r % H, c % W].astype(float)
        samples = rgb[rgb[:, 0] > 140] if light else rgb[rgb[:, 0] < 110]
        med = np.median(samples if len(samples) else rgb, axis=0)
        cost = np.zeros(len(cand))
        for dy in range(-6, 7, 2):
            for dx in range(-6, 7, 2):
                offset = im[(r + dy) % H, (c + dx) % W].astype(float) - med
                cost += np.sum(offset ** 2, axis=1)
        best = np.argmin(cost)
        return u[best]
    skin = select_color(0.19, 0.5, True)
    cloth = select_color(0.822, 0.9, False)
    limit = split['hem']
    for f in bm.faces:
        if f.material_index != 1:
            continue
        iscloth = f.calc_center_median().y > limit
        path = cloth if iscloth else skin
        for l in f.loops:
            v = l.vert
            cy = split['fabric_y'] if iscloth else 0.755 if v.co.y > 0.6 else 0.32 if v.co.y > 0.19 else 0.08
            l[uv_layer].uv = (path[0] + 0.008 * v.co.z, path[1] + 0.008 * (v.co.y - cy))
    for v in bm.verts:
        y = v.co.y
        side = sides.get(v, np.sign(v.co.x))
        if y > 0.89 or side == 0:
            continue
        distance = abs(v.co.x)
        if distance > 0.028:
            continue
        t = np.clip((split['fade_y'] - y) / split['fade_width'], 0, 1)
        if not t:
            continue
        v.co.x += float(side * 0.00235 * t * np.exp(-(distance / 0.013) ** 2))
    bm.normal_update()
    bm.verts.index_update()
    p = np.array([v.co[:] for v in bm.verts], dtype=np.float32)
    ii = []
    uv = []
    for f in bm.faces:
        for l in f.loops:
            ii.append(l.vert.index)
            uv.append(l[uv_layer].uv[:])
    ii = np.asarray(ii, np.int32)
    uv = np.asarray(uv, np.float32)
    key = np.column_stack((ii, uv.round(7)))
    _, sel, rev = np.unique(key, axis=0, return_index=True, return_inverse=True)
    bm.free()
    return dict(p=p[ii[sel]], uv=uv[sel], tri=rev.reshape(-1, 3), ii=ii[sel])
