"""Measure sampled clearances in skinned Workshop GLBs, before any Godot pose overrides.

Requires NumPy and SciPy. Pose each authored key in the three locomotion clips.
The results describe selected regions, not an exhaustive mesh intersection test.
"""
from argparse import ArgumentParser
from pathlib import Path
import sys

import numpy as np
from scipy.sparse import csr_matrix
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "animation_studio" / "pipeline"))
from glb import Glb, require


def poses(model, name):
    """Compute joint matrices at the original, synchronously baked keys."""
    doc = model.doc
    nodes = doc["nodes"]
    skin, = doc["skins"]
    joints = skin["joints"]
    inverse = model.array(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    clip, = [a for a in doc["animations"] if a["name"] == name]
    times = model.array(clip["samplers"][0]["input"])
    tracks = {}
    for channel in clip["channels"]:
        target = channel["target"]
        s = clip["samplers"][channel["sampler"]]
        require(np.array_equal(model.array(s["input"]), times)
                and s.get("interpolation", "LINEAR") == "LINEAR", "Expected baked keys")
        tracks[target["node"], target["path"]] = model.array(s["output"])

    world = {}

    def visit(i, parent):
        node = nodes[i]
        require("matrix" not in node, "Expected TRS nodes")
        rotation = tracks.get((i, "rotation"), node.get("rotation", [0, 0, 0, 1]))
        scale = np.asarray(tracks.get((i, "scale"), node.get("scale", [1, 1, 1])))
        local = np.repeat(np.eye(4)[None], len(times), axis=0)
        local[:, :3, :3] = Rotation.from_quat(rotation).as_matrix() * scale[..., None, :]
        local[:, :3, 3] = tracks.get((i, "translation"), node.get("translation", [0, 0, 0]))
        world[i] = parent @ local
        for child in node.get("children", []):
            visit(child, world[i])

    for root in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        visit(root, np.eye(4))
    transforms = np.stack([world[i] for i in joints], axis=1) @ inverse
    require(np.isfinite(transforms).all(), "Non-finite transforms")
    return transforms[:, :, :3].astype(np.float32)


def skin(model, surface, transforms, ids, normals=False):
    """Apply four-weight linear blend skinning. W=0 for the direction of a probe."""
    attrs = surface["attributes"]
    p = model.array(attrs["NORMAL" if normals else "POSITION"])[ids]
    j = model.array(attrs["JOINTS_0"])[ids]
    w = model.array(attrs["WEIGHTS_0"])[ids]
    require(j.max() < transforms.shape[1] and w.min() >= 0 and
            np.allclose(w.sum(axis=1), 1, atol=.002), "Invalid vertex weights")
    xyz = np.column_stack((p, np.full(len(p), int(not normals), dtype=np.float32)))
    values = (xyz[:, None, :] * w[:, :, None]).ravel()
    cols = (j[:, :, None] * 4 + np.arange(4)).ravel()
    matrix = csr_matrix((values, cols, np.arange(0, len(values) + 1, 16)),
                        shape=(len(p), transforms.shape[1] * 4))
    channels = transforms.transpose(1, 3, 0, 2).reshape(matrix.shape[1], -1)
    result = (matrix @ channels).reshape(len(p), -1, 3).transpose(1, 0, 2)
    require(np.isfinite(result).all(), "Non-finite skinned coordinates")
    return result


def dot(a, b):
    return np.einsum("...i,...i->...", a, b)


def ray_hits(origin, direction, triangles, outer=False):
    """Nearest signed intersection along a line with the supplied candidate faces."""
    a, b, c = triangles.transpose(2, 0, 1, 3)
    e1, e2 = b - a, c - a
    h = np.cross(direction[:, None], e2)
    det = dot(e1, h)
    delta = origin[:, None] - a
    q = np.cross(delta, e1)
    with np.errstate(divide="ignore", invalid="ignore"):
        u = dot(delta, h) / det
        v = dot(direction[:, None], q) / det
        distance = dot(e2, q) / det
    inside = (np.abs(det) > 1.e-11) & (u >= -1.e-5) & (v >= -1.e-5) & (u + v <= 1.00001)
    if outer:
        return np.where(inside, distance, -np.inf).max(axis=1)
    distance[~inside] = np.inf
    return distance[np.arange(len(distance)), np.argmin(abs(distance), axis=1)]


def coverage(model, body, surface, transforms, region):
    """Probe outward from skin that the shader keeps. A negative hit flags poke-through."""
    indices = np.flatnonzero(region)
    origin = skin(model, body, transforms, indices)
    direction = skin(model, body, transforms, indices, normals=True)
    direction /= np.linalg.norm(direction, axis=2, keepdims=True)
    pos = model.array(surface["attributes"]["POSITION"])
    faces = model.array(surface["indices"]).reshape(-1, 3)
    center = pos[faces].mean(axis=1)
    probes = model.array(body["attributes"]["POSITION"])[indices]
    # Skin the same nearby panel on every key, even where arms swing near the body.
    nearby = cKDTree(center).query(probes, k=24)[1]
    used, remap = np.unique(faces[nearby], return_inverse=True)
    remap = remap.reshape(len(probes), -1, 3)
    cloth = skin(model, surface, transforms, used)
    distances = np.array([ray_hits(o, d, p[remap]) for o, d, p in zip(origin, direction, cloth)])
    require(np.isfinite(distances).any(axis=1).all(), "Panel missed by every ray in a frame")
    return distances


def waist(model, body, outfit, transforms):
    """Estimate intrusion by casting outward through side panels from the forearms.

    Rest coordinates keep the sleeve and cuff out of the target. A lateral hit
    outside the hand or forearm indicates overlap, not the depth along a normal.
    """
    rest = model.array(body["attributes"]["TEXCOORD_1"])[:, 0]
    depth = np.zeros(len(transforms))
    for side in (-1, 1):
        hand = skin(model, body, transforms, np.flatnonzero(rest * side > .54))
        patches = []
        for surface in outfit:
            xyz = model.array(surface["attributes"]["POSITION"])
            faces = model.array(surface["indices"]).reshape(-1, 3)
            x, y, _ = xyz[faces].mean(axis=1).T
            faces = faces[(x * side > .085) & (y > .96) & (y < 1.29)]
            if len(faces):
                used, ids = np.unique(faces, return_inverse=True)
                points = skin(model, surface, transforms, used)
                patches.append(points[:, ids.reshape(-1, 3)])
        panels = np.concatenate(patches, axis=1)
        for k, (arm, cloth) in enumerate(zip(hand, panels)):
            lo = cloth.min(axis=(0, 1))
            hi = cloth.max(axis=(0, 1))
            probes = arm[((arm >= lo) & (arm <= hi)).all(axis=1)]
            if not len(probes):
                continue
            centers = cloth[:, :, 1:].mean(axis=1)
            nearby = cKDTree(centers).query(probes[:, 1:], k=16)[1]
            direction = np.zeros_like(probes)
            direction[:, 0] = side
            out = ray_hits(probes, direction, cloth[nearby], outer=True)
            depth[k] = max(depth[k], out.max())
    return depth


def check(path, original=False):
    model = Glb(path)
    parts = {m["name"]: m["primitives"] for m in model.doc["meshes"]}
    body, = parts["Torso"]
    x, y = model.array(body["attributes"]["TEXCOORD_1"]).T
    x = abs(x)
    # Mask in the same original coordinates as skin.gdshader, even on larger builds.
    exposed = ((y > 1.30) & (x > .215)) & ((x >= .365) | (y >= 1.447))
    female = "_F" in path.stem
    floor_y = .35 if "_Delver" in path.stem else 0.

    def sleeve(end, probe_end):
        mask = exposed & (x < probe_end)
        if not original:
            mask &= ~((x > .37) & (x < end))
        return mask

    probes = {
        "vest": (parts["Outfit1"][0], sleeve(.408, .413) if female else sleeve(.433, .437)),
        "shirt": (parts["Outfit2"][0], sleeve(.465, .479)),
        "boot": (parts["Boots"][2], (y >= .206) & (y < .245)),
    }
    print(path.stem, "mm: min outward ray (negative/missed/total), max waist overlap@key, min sole Y")
    for name in ["Idle-loop", "Walk-loop", "Run-loop"]:
        transforms = poses(model, name)
        metrics = []
        for label, (surface, mask) in probes.items():
            d = coverage(model, body, surface, transforms, mask)
            metrics.append(f"{label} {d.min()*1000:.2f} ({(d < 0).sum()}/{np.isinf(d).sum()}/{d.size})")
        for i in [1, 2]:
            distances = waist(model, body, parts[f"Outfit{i}"], transforms)
            metrics.append(f"waist{i} {distances.max()*1000:.2f}@{distances.argmax()}")
        sole = skin(model, parts["Boots"][0], transforms, slice(None))
        metrics.append(f"sole {(sole[:, :, 1].min()-floor_y)*1000:.2f}")
        print(f"  {name:<10} {len(transforms):2} keys  " + "  ".join(metrics), flush=True)


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("files", type=Path, nargs="+", help="Workshop or Fit GLB files")
    parser.add_argument("--original", action="store_true", help="Measure before the sleeve shader cut")
    args = parser.parse_args()
    for file in args.files:
        check(file, args.original)
