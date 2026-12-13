"""Builds the player body kit from the MakeHuman base mesh (CC0).

Run:  python3 tools/bodykit/build_body.py <cache_dir> <out_dir> [--stills]

It downloads the base mesh, the body shapes ("targets") and the game rig from
the MPFB repository into <cache_dir>, builds one skinned mesh with one blend
shape per body preset, and writes body.glb + kit.json into <out_dir>.
Needs the `bpy` Python package (Blender as a module). No Blender window.
"""
import gzip, json, math, os, sys, urllib.request
import numpy as np
import bpy

SRC = "https://raw.githubusercontent.com/makehumancommunity/mpfb2/master/src/mpfb/data/"
CACHE, OUT = sys.argv[1], sys.argv[2]
STILLS = "--stills" in sys.argv
os.makedirs(CACHE, exist_ok=True); os.makedirs(OUT, exist_ok=True)


def fetch(path):
    local = os.path.join(CACHE, path.replace("/", "__"))
    if not os.path.exists(local):
        urllib.request.urlretrieve(SRC + path, local)
    return local


# ---------------------------------------------------------------- base mesh
V, VT, F, FT, G = [], [], [], [], []
group = None
for line in open(fetch("3dobjs/base.obj")):
    if line.startswith("v "):
        V.append([float(x) for x in line.split()[1:4]])
    elif line.startswith("vt "):
        VT.append([float(x) for x in line.split()[1:3]])
    elif line.startswith("g "):
        group = line.split()[1]
    elif line.startswith("f "):
        parts = [p.split("/") for p in line.split()[1:]]
        F.append([int(p[0]) - 1 for p in parts])
        FT.append([int(p[1]) - 1 if len(p) > 1 and p[1] else 0 for p in parts])
        G.append(group)
V = np.array(V)
GROUP_VERTS = {}
for face, g in zip(F, G):
    GROUP_VERTS.setdefault(g, set()).update(face)


def target(path):
    delta = np.zeros_like(V)
    with gzip.open(fetch("targets/" + path + ".target.gz"), "rt") as f:
        for line in f:
            p = line.split()
            if len(p) == 4 and p[0].isdigit():
                delta[int(p[0])] = [float(p[1]), float(p[2]), float(p[3])]
    return delta


def macro(sex, muscle, weight):
    u = lambda n: target(f"macrodetails/universal-{sex}-young-{n}")
    d = sum(target(f"macrodetails/{r}-{sex}-young") for r in ("caucasian", "african", "asian")) / 3
    d = d + (muscle * u("maxmuscle-averageweight") if muscle > 0 else -muscle * u("minmuscle-averageweight"))
    d = d + (weight * u("averagemuscle-maxweight") if weight > 0 else -weight * u("averagemuscle-minweight"))
    return d


def both(name):  # left + right detail target
    return [("%s/l-%s" % tuple(name.split("/")), 1.0), ("%s/r-%s" % tuple(name.split("/")), 1.0)]


# Body presets: macro muscle, macro weight, extra detail shapes, uniform scale.
# Amounts above 1 push a shape past MakeHuman's own range on purpose.
RECIPES = {
    "lean":     dict(muscle=0.5, weight=-0.6, scale=1.0, extra={"torso/torso-vshape-incr": 0.25}),
    "muscular": dict(muscle=1.0, weight=0.2, scale=1.0, extra={
        "torso/torso-muscle-pectoral-incr": 0.8, "torso/torso-muscle-dorsi-incr": 0.8,
        "torso/torso-vshape-incr": 0.6, "arms/~upperarm-muscle-incr": 0.8, "arms/~lowerarm-muscle-incr": 0.6,
        "legs/~upperleg-muscle-incr": 0.6}),
    "large":    dict(muscle=0.3, weight=1.0, scale=1.0, extra={
        "stomach/stomach-pregnant-incr": 0.7, "neck/neck-double-incr": 0.6, "buttocks/buttocks-volume-incr": 0.5,
        "torso/torso-scale-horiz-incr": 0.35, "torso/torso-scale-depth-incr": 0.35, "hip/hip-scale-horiz-incr": 0.4,
        "arms/~upperarm-fat-incr": 0.7, "arms/~lowerarm-fat-incr": 0.5, "legs/~upperleg-fat-incr": 0.6}),
    "petite":   dict(muscle=-0.2, weight=-0.3, scale=0.88, extra={}),
}
SEXES = {"m": "male", "f": "female"}
LABELS = {"lean": "Lean", "muscular": "Muscular", "large": "Large", "petite": "Petite"}


def shape(sex, recipe):
    return V + macro(sex, recipe["muscle"], recipe["weight"]) + detail(recipe["extra"])


def detail(recipe):
    """Sum of detail targets. A name starting with "~" means both the l- and r- target."""
    d = np.zeros_like(V)
    for path, amount in recipe.items():
        section, name = path.split("/")
        names = [f"l-{name[1:]}", f"r-{name[1:]}"] if name.startswith("~") else [name]
        for n in names:
            d = d + amount * target(f"{section}/{n}")
    return d


def elder(sex):  # MakeHuman age 25 -> 90, averaged over its three ancestry blends
    races = ("caucasian", "african", "asian")
    return sum(target(f"macrodetails/{r}-{sex}-old") - target(f"macrodetails/{r}-{sex}-young") for r in races) / 3


# Face presets: shared by both sexes, applied on top of any body.
FACES = {
    "face_soft":   {"head/head-round": 1.00, "cheek/~cheek-volume-incr": 0.85, "nose/nose-scale-horiz-incr": 0.51,
                    "chin/chin-prominent-decr": 0.51},
    "face_strong": {"head/head-square": 1.00, "chin/chin-width-incr": 1.00, "chin/chin-prominent-incr": 0.68,
                    "eyebrows/eyebrows-trans-down": 0.68, "nose/nose-hump-incr": 0.68},
    "face_long":   {"head/head-oval": 1.00, "head/head-scale-horiz-decr": 0.51, "nose/nose-scale-vert-incr": 0.68,
                    "chin/chin-height-incr": 0.68},
    "face_heart":  {"head/head-invertedtriangular": 1.00, "cheek/~cheek-bones-incr": 1.00, "chin/chin-width-decr": 0.85,
                    "mouth/mouth-upperlip-volume-incr": 0.68, "nose/nose-point-up": 0.51},
    "face_broad":  {"head/head-rectangular": 0.85, "nose/nose-scale-horiz-incr": 1.00, "nose/nose-flaring-incr": 0.85,
                    "mouth/mouth-scale-horiz-incr": 0.68, "mouth/mouth-lowerlip-volume-incr": 0.85},
    "face_fine":   {"head/head-triangular": 0.68, "nose/nose-scale-horiz-decr": 0.85, "nose/nose-greek-incr": 0.68,
                    "chin/chin-triangle": 0.68, "eyes/~eye-scale-incr": 0.51},
}

neutral = (V + macro("male", 0, 0) + V + macro("female", 0, 0)) / 2
PRESETS = {f"{s}_{b}": shape(SEXES[s], r) for s in SEXES for b, r in RECIPES.items()}
for s in SEXES:  # ages are deltas on the neutral body; "grown" is the young->elder blend at 0.35
    PRESETS[f"{s}_elder"] = neutral + elder(SEXES[s])
for name, recipe in FACES.items():
    PRESETS[name] = neutral + detail(recipe)

# ------------------------------------------------------------- to Blender
keep_groups = ("body", "helper-l-eye", "helper-r-eye")
faces = [i for i, g in enumerate(G) if g in keep_groups]
used = sorted({v for i in faces for v in F[i]})
index = {v: n for n, v in enumerate(used)}
ground = neutral[sorted(GROUP_VERTS["body"])][:, 1].min()


def to_blender(points):  # decimetres, Y up  ->  metres, Z up, feet on the floor
    p = (points - [0, ground, 0]) * 0.1
    return np.stack([p[:, 0], -p[:, 2], p[:, 1]], axis=1)


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
mesh = bpy.data.meshes.new("Body")
base_pos = to_blender(neutral)
mesh.from_pydata(base_pos[used].tolist(), [], [[index[v] for v in F[i]] for i in faces])
uv = mesh.uv_layers.new(name="UVMap")
loop = 0
for i in faces:
    for t in FT[i]:
        uv.data[loop].uv = VT[t]; loop += 1


def material(name, color, rough):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1); b.inputs["Roughness"].default_value = rough
    return m


for m in (material("Skin", (0.80, 0.56, 0.44), 0.6), material("EyeWhite", (0.93, 0.92, 0.9), 0.25),
          material("Iris", (0.22, 0.13, 0.07), 0.2), material("Underwear", (0.16, 0.15, 0.15), 0.85),
          material("Top", (0.16, 0.15, 0.15), 0.85)):
    mesh.materials.append(m)
eye_centre = {g: base_pos[sorted(GROUP_VERTS[g])].mean(axis=0) for g in keep_groups[1:]}
for poly, i in zip(mesh.polygons, faces):
    poly.use_smooth = True
    if G[i] != "body":
        to_face = np.array(poly.center) - eye_centre[G[i]]
        forward = -to_face[1] / (np.linalg.norm(to_face) + 1e-9)
        poly.material_index = 2 if forward > 0.86 else 1
    else:
        # Placeholder underwear until real clothes (step 4): shorts on everyone, a top on women.
        # Picked on the shared neutral shape, so every preset keeps the same faces covered.
        corners = np.array([mesh.vertices[n].co for n in poly.vertices])
        h, side = corners[:, 2] / 1.73, np.abs(corners[:, 0]) / 1.73
        if np.all((h > 0.405) & (h < 0.60) & (side < 0.2)):
            poly.material_index = 3
        elif np.all((h > 0.69) & (h < 0.78) & (side < np.where(h < 0.745, 0.105, 0.125))):
            poly.material_index = 4  # "Top": the game shows it as skin on male bodies

body = bpy.data.objects.new("Body", mesh)
scene.collection.objects.link(body)
body.shape_key_add(name="Basis")
for name, points in PRESETS.items():
    key = body.shape_key_add(name=name)
    key.data.foreach_set("co", to_blender(points)[used].ravel())

# ---------------------------------------------------------------- skeleton
rig = json.load(open(fetch("rigs/standard/rig.game_engine.json")))
weights = json.load(open(fetch("rigs/standard/weights.game_engine.json")))["weights"]
RENAME = {"Root": "root", "head": "Head"}  # match game/characters/settler.glb


def joint(spec):
    if spec["strategy"] == "CUBE":
        return base_pos[sorted(GROUP_VERTS[spec["cube_name"]])].mean(axis=0)
    if spec["strategy"] == "MEAN":
        return base_pos[spec["vertex_indices"]].mean(axis=0)
    return np.array(spec["default_position"])


arm = bpy.data.armatures.new("Skeleton")
rig_obj = bpy.data.objects.new("Rig", arm)
scene.collection.objects.link(rig_obj)
bpy.context.view_layer.objects.active = rig_obj
bpy.ops.object.mode_set(mode="EDIT")
for name, spec in rig.items():
    bone = arm.edit_bones.new(RENAME.get(name, name))
    bone.head, bone.tail, bone.roll = joint(spec["head"]), joint(spec["tail"]), spec["roll"]
for name, spec in rig.items():
    if spec["parent"]:
        arm.edit_bones[RENAME.get(name, name)].parent = arm.edit_bones[RENAME.get(spec["parent"], spec["parent"])]
bpy.ops.object.mode_set(mode="OBJECT")

# Blend shapes move the skin but not the bones. For each shape, record how much
# longer or shorter each bone's offset from its parent gets, so the game can move
# the joints with the body (game/characters/bodykit_fit.gd).
def joints(points):
    pos = to_blender(points)
    def at(spec):
        if spec["strategy"] == "CUBE":
            return pos[sorted(GROUP_VERTS[spec["cube_name"]])].mean(axis=0)
        return pos[spec["vertex_indices"]].mean(axis=0) if spec["strategy"] == "MEAN" else np.array(spec["default_position"])
    return {n: at(spec["head"]) for n, spec in rig.items()}


# The Godot import renames bones to the humanoid profile (game/characters/ual_humanoid.tres).
PROFILE = {}
for line in open(os.path.join(os.path.dirname(__file__), "../../game/characters/ual_humanoid.tres")):
    if line.startswith("bone_map/"):
        key, value = line.split(" = ")
        PROFILE[value.strip().strip('&"')] = key[len("bone_map/"):]
base_joints = joints(neutral)
BONE_SCALE = {}
for shape_name, points in PRESETS.items():
    j = joints(points)
    ratios = {}
    for n, spec in rig.items():
        if spec["parent"]:
            before = np.linalg.norm(base_joints[n] - base_joints[spec["parent"]])
            after = np.linalg.norm(j[n] - j[spec["parent"]])
            if before > 1e-4 and abs(after / before - 1) > 0.002:
                ratios[PROFILE.get(RENAME.get(n, n), RENAME.get(n, n))] = round(float(after / before - 1), 4)
    BONE_SCALE[shape_name] = ratios

bone_names = [RENAME.get(b, b) for b in rig]
column = {b: i for i, b in enumerate(bone_names)}
W = np.zeros((len(used), len(bone_names)))
for bone, pairs in weights.items():
    for v, w in pairs:
        if v in index and w > 0:
            W[index[v], column[RENAME.get(bone, bone)]] += w
W[W.sum(axis=1) == 0, column["Head"]] = 1.0  # eye helpers carry no weights: they ride the head

# Soften the shoulder weights. The game rig has no helper bones, so with the raw
# weights the top of the shoulder folds into a flat shelf when the arm comes down.
shoulder = [column[f"{b}_{s}"] for b in ("clavicle", "upperarm") for s in "lr"] + [column["spine_03"]]
neighbours = [set() for _ in used]
for i in faces:
    f = [index[v] for v in F[i]]
    for a_ in f:
        neighbours[a_].update(f)
region = np.where(W[:, shoulder].sum(axis=1) > 0.05)[0]
for _ in range(8):
    smoothed = W.copy()
    for n in region:
        near = list(neighbours[n])
        smoothed[n] = 0.5 * W[n] + 0.5 * W[near].mean(axis=0)
    W = smoothed

groups = {b: body.vertex_groups.new(name=b) for b in bone_names}
for n in range(len(used)):
    top = np.argsort(-W[n])[:4]
    total = W[n, top].sum()
    for c in top:
        if W[n, c] > 1e-4:
            groups[bone_names[c]].add([n], float(W[n, c] / total), "REPLACE")
body.parent = rig_obj
body.modifiers.new("Skeleton", "ARMATURE").object = rig_obj

# ------------------------------------------------------------------ export
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "body.glb"), export_format="GLB", export_morph=True,
                          export_morph_normal=True, export_skins=True, export_yup=True, export_animations=False,
                          export_apply=False)
kit = {
    "kit": "human", "version": 1, "mesh": "body.glb",
    "bodies": [{"id": f"{s}_{b}", "label": LABELS[b], "sex": SEXES[s], "shape": f"{s}_{b}",
                "scale": RECIPES[b]["scale"], "top": s == "f"} for s in SEXES for b in RECIPES],
    "surfaces": ["Skin", "EyeWhite", "Iris", "Underwear", "Top"],
    "ages": [{"id": "young", "label": "Young", "amount": 0.0}, {"id": "grown", "label": "Grown", "amount": 0.35},
             {"id": "elder", "label": "Elder", "amount": 1.0}],
    "age_shape": {"male": "m_elder", "female": "f_elder"},
    "faces": [{"id": n, "label": n[5:].title(), "shape": n} for n in FACES],
    "bone_scale": BONE_SCALE,
    "heights": [{"id": "short", "label": "Short", "scale": 0.95}, {"id": "medium", "label": "Medium", "scale": 1.0},
                {"id": "tall", "label": "Tall", "scale": 1.05}],
}
json.dump(kit, open(os.path.join(OUT, "kit.json"), "w"), indent=1)
print("BODYKIT verts", len(used), "tris", sum(len(F[i]) - 2 for i in faces), "bones", len(rig), "shapes", len(PRESETS))
