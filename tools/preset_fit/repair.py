"""Corrections calibrated only for the December 13 batch in Blender rest space."""
import bmesh
from mathutils import Vector
from collections import deque

# Stop below the inseam. These Meshy meshes have actual triangles between legs.
LIMITS = {"elder_muscular_man": .29, "elder_woman": .32, "wood_man": .16,
          "settler_muscular_man": .30, "settler_muscular_woman": .29,
          "settler_woman": .31, "elder_muscular_woman": .24, "wood_woman": .26}


def close_gaps(bm):
    # Some boundaries touch at a vertex. Find each shortest closed loop
    # separately instead of discarding both ends of a figure eight.
    pending = {e for e in bm.edges if e.is_boundary}
    uv = bm.loops.layers.uv.active
    deform = bm.verts.layers.deform.active
    while pending:
        start = min(pending, key=lambda e: e.index)
        pending.remove(start)
        a, b = start.verts
        paths = deque([(a, [a])])
        seen = {a}
        while paths:
            v, chain = paths.popleft()
            if v == b:
                for p, q in zip(chain, chain[1:]):
                    pending.discard(bm.edges.get((p, q)))
                # Use a fan so existing diagonals do not block a new face.
                center = bm.verts.new(sum((p.co for p in chain), Vector()) / len(chain))
                for p in chain:
                    for bone, w in p[deform].items():
                        center[deform][bone] = center[deform].get(bone, 0.) + w / len(chain)
                for p, q in zip(chain, chain[1:] + chain[:1]):
                    edge = bm.edges.get((p, q))
                    donor = edge.link_loops[0]
                    face = bm.faces.new((p, q, center))
                    face.smooth = True
                    mid = sum((l[uv].uv for l in donor.face.loops), Vector((0.,0.))) / len(donor.face.loops)
                    for loop in face.loops:
                        if loop.vert == center:
                            loop[uv].uv = mid
                        else:
                            loop[uv].uv = next(l[uv].uv for l in donor.face.loops if l.vert == loop.vert)
                break
            for edge in v.link_edges:
                if edge in pending:
                    other = edge.other_vert(v)
                    if other not in seen:
                        seen.add(other)
                        paths.append((other, chain + [other]))


def repair(ob, name):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.00001)
    limit = LIMITS.get(name, 0.0)
    bridges = [f for f in bm.faces if f.calc_center_median().z < limit and
               min(v.co.x for v in f.verts) < 0 < max(v.co.x for v in f.verts)]
    if bridges:
        bmesh.ops.delete(bm, geom=bridges, context="FACES")
    bm.edges.index_update()
    close_gaps(bm)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bottom = min((min(v.co.z for v in f.verts) for f in bm.faces
                  if min(v.co.x for v in f.verts) < 0 < max(v.co.x for v in f.verts)), default=.37)
    stop = min(.364, bottom - .012)
    # Transfer any cross-leg influence to the equivalent bone on this side,
    # retaining the knee, ankle and toe blends. Fade back to the source at hips.
    layer = bm.verts.layers.deform.active
    moved = 0
    for v in bm.verts:
        if v.co.z > stop:
            continue
        opposite, own = ("Right", "Left") if v.co.x > 0 else ("Left", "Right")
        deform = v[layer]
        factor = min(1., (stop - v.co.z) / .064)
        for i, w in list(deform.items()):
            bone = ob.vertex_groups[i].name
            if opposite not in bone or w == 0:
                continue
            other = ob.vertex_groups[bone.replace(opposite, own)].index
            deform[other] = deform.get(other, 0.) + w * factor
            if factor == 1.:
                del deform[i]
            else:
                deform[i] = w * (1. - factor)
            moved += 1
    print(name, "bridges", len(bridges), "reassigned", moved,
          "stop", round(stop, 3), "open edges", len([e for e in bm.edges if e.is_boundary]))
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    if ob.data.has_custom_normals:
        import bpy
        bpy.context.view_layer.objects.active = ob
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
