"""Fit the four raised, overlapping sleeve patches inside Bramble's tunic.

Use Python with bpy and numpy, outside an interactive Blender session.
Run import_writing_hand.py in a private UE scratch project to export the
source FBX. Pass its Study folder here and rerun the UE script to import.
"""
import sys
from pathlib import Path

import bpy
import numpy as np


def components(triangles, size):
    # Label connected shells independent of FBX vertex order.
    ids = np.arange(size)
    for _ in range(100):
        old = ids.copy()
        tri = ids[triangles]
        np.minimum.at(ids, tri.ravel(), np.repeat(tri.min(axis=1), 3))
        ids = ids[ids]
        if np.array_equal(ids, old):
            return ids
    raise ValueError("Unexpected sleeve topology")


def fit(folder):
    assert bpy.app.background
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(folder / 'VillageBramble.fbx'), use_anim=False)
    body, = [o for o in bpy.context.scene.objects if o.type == 'MESH' and len(o.data.vertices) > 5000]
    vertices = body.data.vertices
    xyz = np.empty(len(vertices)*3, dtype=np.float32)
    vertices.foreach_get('co', xyz)
    basis = np.array(body.matrix_world)
    rest = (xyz.reshape(-1, 3) @ basis[:3, :3].T + basis[:3, 3]) * [100, -100, 100]
    ids = components(np.array([p.vertices[:3] for p in body.data.polygons]), len(rest))
    roots, counts = np.unique(ids, return_counts=True)
    patches = []
    for sign, arm in ((-1, 'UpperArmR'), (1, 'UpperArmL')):
        for top in (132.2, 137.2):
            def match(root):
                points = rest[ids == root] * [sign, 1, 1]
                return (np.allclose(points.min(axis=0), [27.4, -7.9, top-10.4], atol=.02) and
                        np.allclose(points.max(axis=0), [30.2, 3.5, top], atol=.02))
            patch, = [root for root in roots[counts == 108] if match(root)]
            for i in np.flatnonzero(ids == patch):
                assert body.vertex_groups[arm].weight(int(i)) > .999
            patches.append(patch)
    # Keep topology, colours, skinning and all six speech shapes. Tuck
    # only the extra shells toward the upper arm axis in bind space.
    selected = rest[np.isin(ids, patches)]
    assert len(selected) == 432
    x, _, z = selected.T
    t = (143.6-z) / 24.2
    axis = np.column_stack((np.sign(x)*(19.4+11.6*t), -4.1-2.2*t, z))
    with (folder / 'Sleeves.csv').open('x', encoding='ascii') as out:
        np.savetxt(out, np.c_[selected, .86*(axis-selected)], fmt='%.6f', delimiter=',')
    print('Fitted four patches,', len(selected), 'vertices')


if __name__ == '__main__':
    fit(Path(sys.argv[1]).resolve())
