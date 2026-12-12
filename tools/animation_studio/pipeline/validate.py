"""Checks for the Hazelett Village settler rig and one-piece textured sculpts."""
import hashlib
import json

import numpy as np

from glb import Glb, clean_image, require
from io import BytesIO
from PIL import Image

# Node numbers drive weighting. A renamed/reordered or reparented bone requires recalibration.
SETTLER_LAYOUT = "666e28f01b939116fc4048251bfb48f97ed10a847d45e42ca212ec9d459e4c05"
LOOPS = {"Idle-loop", "Walk-loop", "Run-loop"}
CLIPS = LOOPS | {"Jump", "Fall-loop"}


def check_rig(model, exported=False):
    doc = model.doc
    require(len(doc["skins"]) == 1, "Expected one settler skin")
    joints = doc["skins"][0]["joints"]
    nodes = [(n["name"] if i < 65 else "", n.get("children", []))
             for i, n in enumerate(doc["nodes"])]
    signature = hashlib.sha256(json.dumps([joints, nodes]).encode()).hexdigest()
    require(signature == SETTLER_LAYOUT and doc["scenes"][0]["nodes"] == [66],
            "Use the original settler.glb with 65 joints in the expected order")
    matrices = model.array(doc["skins"][0]["inverseBindMatrices"])
    require(matrices.shape == (65, 16) and np.isfinite(matrices).all(), "Invalid bind matrices")
    clips = doc["animations"]
    require(len(clips) == len(CLIPS) and {a["name"] for a in clips} == CLIPS,
            "Expected Idle-loop, Walk-loop, Run-loop, Fall-loop and Jump")
    for clip in clips:
        name = clip["name"]
        times = None
        translations = []
        rotations = set()
        for channel in clip["channels"]:
            target = channel["target"]
            sampler = clip["samplers"][channel["sampler"]]
            keys = model.array(sampler["input"])
            values = model.array(sampler["output"])
            if times is None:
                times = keys
                frames = {"Idle-loop": 76, "Walk-loop": 41, "Run-loop": 21,
                          "Jump": 41, "Fall-loop": 76}
                require(keys.shape == (frames[name], 1)
                        and np.allclose(keys.ravel(), np.arange(len(keys)) / 30),
                        f"Expected sampled settler timing in {name}")
            require(sampler.get("interpolation", "LINEAR") == "LINEAR"
                    and np.array_equal(keys, times) and len(keys) == len(values) >= 2
                    and np.isfinite(keys).all() and (np.diff(keys.ravel()) > 0).all()
                    and np.isfinite(values).all(), f"{name} needs finite, uniformly sampled tracks")
            if target["path"] == "rotation":
                rotations.add(target["node"])
                require(values.shape[1] == 4 and
                        np.max(abs(np.linalg.norm(values, axis=1) - 1)) < 2e-5,
                        f"Invalid quaternion in {name}")
                sign = -1 if values[0] @ values[-1] < 0 else 1
            else:
                require(target["path"] == "translation" and values.shape[1] == 3,
                        f"Unexpected track in {name}")
                translations.append(target["node"])
                sign = 1
            if exported and name in LOOPS:
                require(np.linalg.norm(values[0] - sign * values[-1]) <= .0001,
                        f"{name} does not close on node {target['node']}")
        required = {1, 22, 23, 24, 25, 46, 47, 48, 50, 51}
        if name != "Fall-loop":
            required.add(49)
        require(translations == [63] and required <= rotations,
                f"Missing motion channels in {name}")


def check_mesh(model):
    doc = model.doc
    require(len(doc["meshes"]) == len(doc["meshes"][0]["primitives"]) == 1,
            "Expected a single mesh and material, join separate parts first")
    part = doc["meshes"][0]["primitives"][0]
    require(part.get("mode", 4) == 4 and part["material"] == 0 and len(doc["images"]) == 3,
            "Expected triangles, material 0 and three embedded textures")
    attrs = part["attributes"]
    points = model.array(attrs["POSITION"])
    uv = model.array(attrs["TEXCOORD_0"])
    triangles = model.array(part["indices"])
    require(points.shape[1] == 3 and uv.shape == (len(points), 2)
            and np.isfinite(points).all() and np.isfinite(uv).all(),
            "Check vertex positions and UV coordinates")
    require(triangles.dtype.kind == "u" and triangles.shape[1] == 1
            and len(triangles) % 3 == 0 and triangles.max() < len(points), "Invalid triangle indices")
    return attrs, points, len(triangles) // 3


def preflight(model, profile):
    doc = model.doc
    attrs, p, count = check_mesh(model)
    require(not doc.get("skins") and len(doc["nodes"]) == 1 and doc["nodes"][0].get("mesh") == 0,
            "Supply an unrigged, single-piece T-pose sculpt")
    node = doc["nodes"][0]
    require(np.allclose(node.get("matrix", np.eye(4).ravel()), np.eye(4).ravel())
            and not any(k in node for k in ("rotation", "scale", "translation")),
            "Apply all transforms before export")
    size = np.ptp(p, axis=0)
    require(1.6 < size[1] < 2.1 and .85 < size[0] / size[1] < 1.25
            and abs(p[:, 0].max() + p[:, 0].min()) < .05, "Expected centered Y-up adult T-pose")
    y = (p[:, 1] - p[:, 1].min()) * (1.84 / size[1])
    hands = p[np.abs(p[:, 0]) > .75]
    require(len(hands) > 0 and 1.25 < np.median(y[np.abs(p[:, 0]) > .75]) < 1.55,
            "Check arm height, rotation and T-pose")
    faces = p[model.array(doc["meshes"][0]["primitives"][0]["indices"]).reshape(-1, 3), 0]
    low = y[model.array(doc["meshes"][0]["primitives"][0]["indices"]).reshape(-1, 3)].max(axis=1)
    crossing = int(((faces.min(axis=1) < 0) & (faces.max(axis=1) > 0) & (low < .70)).sum())
    require(not crossing or profile["split"], "Legs touch below 70 cm. Calibrate split first")
    return {"source": profile["source"], "triangles": count, "height": round(float(size[1]), 5),
            "low_crossings": crossing, "split": bool(profile["split"])}


def check_textures(model):
    material = model.doc["materials"][0]
    pbr = material["pbrMetallicRoughness"]
    slots = (pbr["baseColorTexture"], pbr["metallicRoughnessTexture"], material["normalTexture"])
    sources = [model.doc["textures"][slot["index"]]["source"] for slot in slots]
    require(set(sources) == {0, 1, 2}, "Missing albedo, material or normal texture")
    sizes = []
    for index in sources:
        data = bytes(model.image(index))
        require(clean_image(data) == data, "JPEG contains APP1/APP2, rebuild before Godot import")
        with Image.open(BytesIO(data)) as image:
            require(Image.MIME[image.format] == model.doc["images"][index]["mimeType"],
                    "Incorrect texture MIME type")
            image.load()
            sizes.append(image.size)
    return sizes


def validate(path, profile):
    model = Glb(path)
    check_rig(model, exported=True)
    attrs, p, count = check_mesh(model)
    require(0 < count <= 55000 and abs(float(np.ptp(p[:, 1])) - 1.84) < .015,
            "Unexpected export height or triangle budget")
    require(np.allclose(model.doc["nodes"][66].get("scale", [1] * 3), profile["scale"]),
            "Incorrect root scale")
    w, j, n = [model.array(attrs[key]) for key in ("WEIGHTS_0", "JOINTS_0", "NORMAL")]
    require(w.shape == j.shape == (len(p), 4) and j.dtype.kind == "u"
            and j.max() < 65 and (w >= 0).all() and np.max(abs(w.sum(axis=1) - 1)) < 1e-5
            and (j[w == 0] == 0).all(), "Bad joint indices or skin weights")
    require(n.shape == p.shape and np.max(abs(np.linalg.norm(n, axis=1) - 1)) < 1e-4,
            "Invalid normals")
    return {"file": path.name, "triangles": count, "scale": profile["scale"],
            "source_height_m": round(float(np.ptp(p[:, 1])) * profile["scale"], 6),
            "walk_mps": profile["walk_mps"], "run_mps": profile["run_mps"],
            "textures": check_textures(model), "joints": 65, "clips": evaluate(path)}


def evaluate(path):
    """Sample the actual Blender deformation for every frame of all five clips."""
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    scene = bpy.context.scene
    rig, = [o for o in scene.objects if o.type == "ARMATURE"]
    obj, = [o for o in scene.objects if o.type == "MESH" and o.parent == rig]
    for track in rig.animation_data.nla_tracks:
        track.mute = True
    require({a.name for a in bpy.data.actions} == CLIPS, "Blender could not import all five clips")
    xyz = np.empty(len(obj.data.vertices) * 3, np.float32)
    clips = {}
    for action in bpy.data.actions:
        rig.animation_data.action = action
        rig.animation_data.action_slot = action.slots[0]
        bottom = []
        for frame in range(round(action.frame_range[1]) + 1):
            scene.frame_set(frame)
            current = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
            current.data.vertices.foreach_get("co", xyz)
            require(np.isfinite(xyz).all() and np.abs(xyz).max() < 3,
                    f"Distorted mesh on {action.name} frame {frame}")
            up = np.array(current.matrix_world[2])
            bottom.append(float((xyz.reshape(-1, 3) @ up[:3]).min() + up[3]))
        if action.name in LOOPS:
            require(min(bottom) > -.02 and min(bottom) < .025, f"Floor contact failed on {action.name}")
        clips[action.name] = {"frames": len(bottom), "floor_mm":
                              [round(1000 * k, 2) for k in (min(bottom), max(bottom))]}
    return clips
