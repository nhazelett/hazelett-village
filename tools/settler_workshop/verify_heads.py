"""Check that each neutral Workshop face preserves its compact donor above the neck."""
from argparse import ArgumentParser
from pathlib import Path

import numpy as np

from prepare import Glb


DONORS = ("Lean", "Muscular", "Large")
CUT = 1.646  # under the ears, clear of the rear neck blend
TOL = 5e-7   # metres, allows float32 rounding near y = 1.84


def region(obj, primitive, offset):
    """Match by the original UV, preserving seams even when positions coincide."""
    attrs = primitive["attributes"]
    xyz = obj.array(attrs["POSITION"]).astype(float)
    uv = obj.array(attrs["TEXCOORD_0"])
    tri = obj.array(primitive["indices"]).reshape(-1, 3)
    # Include the whole upper head, face through the lower jaw and even
    # the projecting chin. Only the nape and throat adapt to the new body.
    _, y, z = (xyz + offset).astype(np.float32).T
    keep = np.flatnonzero((y >= CUT) | ((y >= 1.615) & (z >= 0.)) |
                          ((y >= 1.586) & (z >= .058)))
    keep = keep[np.lexsort(uv[keep].T)]
    if len(keep) < 3 or len(np.unique(uv[keep], axis=0)) != len(keep):
        raise ValueError("Expected a nonempty donor face with unique per-vertex UVs")
    # Put corresponding vertices in the same order in both meshes. Rotate
    # triangle indices cyclically to ignore buffer order but preserve winding.
    ids = np.full(len(xyz), -1, dtype=int)
    ids[keep] = np.arange(len(keep))
    tri = ids[tri]
    tri = tri[(tri >= 0).all(axis=1)]
    if not len(tri):
        raise ValueError("No triangles above neck cutoff")
    cols = (tri.argmin(axis=1)[:, None] + np.arange(3)) % 3
    tri = np.take_along_axis(tri, cols, axis=1)
    return xyz[keep], uv[keep], tri[np.lexsort(tri.T)], keep


def edge_lengths(xyz, tri):
    corners = xyz[tri]
    return np.linalg.norm(corners - np.roll(corners, 1, axis=1), axis=2)


def check_face(source, workshop, number, offset):
    doc = workshop.doc
    name = f"Head{number}"
    index, = [i for i, m in enumerate(doc["meshes"]) if m.get("name") == name]
    mesh = doc["meshes"][index]
    node, = [n for n in doc["nodes"] if n.get("mesh") == index]
    prim, = mesh["primitives"]
    identity = {"translation": [0, 0, 0], "scale": [1, 1, 1], "rotation": [0, 0, 0, 1],
                "matrix": np.eye(4).ravel().tolist()}
    if any(node.get(key, value) != value for key, value in identity.items()):
        raise ValueError(f"{name} has a non-identity node transform")
    if any(node.get("weights", mesh.get("weights", []))):
        raise ValueError(f"{name} has active morphs at rest")
    if offset.shape != (3,) or not np.isfinite(offset).all():
        raise ValueError(f"{name} requires a finite xyz translation")
    donor = source.doc["meshes"][0]["primitives"][0]
    p, uv, triangles, _ = region(source, donor, offset)
    q, coords, faces, rows = region(workshop, prim, np.zeros(3))
    if not np.array_equal(uv, coords):
        raise ValueError(f"{name} changed face vertices or UVs ({len(p)} donor, {len(q)} result)")
    if not np.array_equal(triangles, faces):
        raise ValueError(f"{name} changed topology or winding")
    # Absolute deltas also work for zero-length edges.
    distance = np.linalg.norm(q - p - offset, axis=1).max()
    drift = np.abs(edge_lengths(p, triangles) - edge_lengths(q, faces)).max()
    if not (distance <= TOL and drift <= 2 * TOL):
        raise ValueError(f"{name} moved {distance * 1000:.6g} mm, edge drift {drift * 1000:.6g} mm")
    joints = doc["skins"][node["skin"]]["joints"]
    head, = [i for i, j in enumerate(joints) if doc["nodes"][j].get("name") == "Head"]
    joint = workshop.array(prim["attributes"]["JOINTS_0"])[rows]
    weight = workshop.array(prim["attributes"]["WEIGHTS_0"])[rows]
    if not (np.all(weight[joint != head] == 0) and np.all(weight.sum(1) == 1)):
        raise ValueError(f"{name} is not rigidly attached to the Head joint")
    return len(p), len(triangles), distance, drift


def check(compact, generated, sex):
    obj = Glb(generated / f"Workshop_{sex}.glb")
    heads = obj.doc["asset"]["extras"]["workshop"]["heads"]
    for i, (build, meta) in enumerate(zip(DONORS, heads, strict=True)):
        src = Glb(compact / f"HV_{sex}_{build}.glb")
        count, faces, delta, edge = check_face(src, obj, i, np.asarray(meta["offset"], dtype=float))
        print(f"{sex} {build}: {count} UVs and {faces} triangles preserved, "
              f"max position error {delta * 1000:.7f} mm, max edge drift {edge * 1000:.7f} mm")


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("compact", type=Path)
    parser.add_argument("generated", type=Path)
    args = parser.parse_args()
    for sex in "MF":
        check(args.compact, args.generated, sex)
