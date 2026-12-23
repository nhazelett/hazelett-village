"""Import optional private models and the tortoise paint in Local/Newcomers into the Firelight pack.

Use the Unreal Python commandlet with Interchange.FeatureFlags.Import.FBX=False.
Set VILLAGE_MODELS to a comma-separated subset for an incremental import.
Existing packages are checked in place. To replace an earlier working copy,
supply both an explicit subset and VILLAGE_REIMPORT=1. The optional speech
update for the existing VillageMags is opt-in even on a first pass.
"""
import os
from pathlib import Path
import struct
import zlib

import unreal as ue

SOURCE = Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir())) / "Local/Newcomers"
ROOT = "/Game/Firelight"
CAST = ROOT + "/Villagers"
BODIES = {"VillageEzgi": "VillageHazel", "VillageBalloonist": "VillageTobin",
          "VillageAmbrose": "VillageTobin", "VillageMags": "VillageHazel"}
# Full XYZ spans in local centimetres. Wheeled props face +Y with axles along X.
PROPS = {"EzgiWagon": ((170, 245), (290, 400), (210, 270)),
         "EzgiWagonWheel": ((8, 25), (76, 80), (76, 80)),
         "BalloonBasket": ((120, 138), (120, 138), (98, 104)),
         "BalloonEnvelope": ((422, 460), (422, 460), (654, 694)),
         "TobinPack": ((40, 46), (25, 31), (49, 53))}
TORTOISE = "VillageTortoise"
PAINT = f"T_{TORTOISE}"
LIB = ue.EditorAssetLibrary


def configure(obj, **options):
    for key, value in options.items():
        obj.set_editor_property(key, value)
    return obj


def load(name):
    obj = LIB.load_asset(name)
    if not obj:
        raise RuntimeError(f"Required reference is missing: {name}")
    return obj


def import_fbx(name, folder, reference, replace):
    body = reference is not None or name == TORTOISE
    kind = ue.FBXImportType.FBXIT_SKELETAL_MESH if body else ue.FBXImportType.FBXIT_STATIC_MESH
    ui = configure(ue.FbxImportUI(), automated_import_should_detect_type=False,
                   original_import_type=kind, import_as_skeletal=body, mesh_type_to_import=kind,
                   import_mesh=True, create_physics_asset=False, import_animations=False,
                   import_materials=False, import_textures=False)
    if body:
        if reference:
            ui.set_editor_property("skeleton", reference.get_editor_property("skeleton"))
        elif LIB.does_asset_exist(f"{folder}/{name}_Skeleton"):
            ui.set_editor_property("skeleton", load(f"{folder}/{name}_Skeleton"))
        data = ui.get_editor_property("skeletal_mesh_import_data")
        configure(data, import_morph_targets=reference is not None)
    else:
        data = ui.get_editor_property("static_mesh_import_data")
        configure(data, combine_meshes=True, auto_generate_collision=False, generate_lightmap_u_vs=False)
    configure(data, convert_scene=True, force_front_x_axis=False, import_uniform_scale=1.0,
              vertex_color_import_option=ue.VertexColorImportOption.REPLACE,
              normal_import_method=ue.FBXNormalImportMethod.FBXNIM_IMPORT_NORMALS)
    job = configure(ue.AssetImportTask(), filename=str(SOURCE / (name + ".fbx")),
                    destination_path=folder, destination_name=name, options=ui, automated=True,
                    save=False, replace_existing=replace, factory=ue.FbxFactory())
    ue.AssetToolsHelpers.get_asset_tools().import_asset_tasks([job])
    wanted = ue.SkeletalMesh if body else ue.StaticMesh
    matches = [obj for obj in job.get_objects() if isinstance(obj, wanted)]
    if len(matches) != 1 or matches[0].get_path_name() != f"{folder}/{name}.{name}":
        raise ValueError(f"{name} did not import as a single mesh at its assigned path")
    return matches[0]


def check_body(name, obj, reference):
    if obj.get_editor_property("skeleton") != reference.get_editor_property("skeleton"):
        raise ValueError(f"{name} does not use the village skeleton")

    def slots(mesh):
        return [str(m.get_editor_property("material_slot_name")) for m in mesh.get_editor_property("materials")]

    def shapes(mesh):
        return {m.get_name() for m in mesh.get_editor_property("morph_targets")}

    if slots(obj) != slots(reference) or not slots(obj):
        raise ValueError(f"{name} has the wrong material slots {slots(obj)}")
    expected = reference.get_editor_property("materials")
    actual = obj.get_editor_property("materials")
    for a, b in zip(actual, expected):
        if a.get_editor_property("material_interface") != b.get_editor_property("material_interface"):
            raise ValueError(f"{name} needs the same material as {reference.get_name()}")
    speech = shapes(reference)
    expected = set(speech)
    if name == "VillageEzgi" and shapes(obj) - speech:
        tracks = Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_content_dir())) / "Firelight/Tracks"
        data = (tracks / "VillageEzgiDrape.bin").read_bytes()
        if len(data) < 16:
            raise ValueError("Missing garment header")
        magic, tag, width, runs = struct.unpack_from("<4sIII", data)
        if (magic != b"HVD1" or not 1 <= width <= 96 or not 1 <= runs <= 32
                or tag != zlib.crc32(data[16:])):
            raise ValueError("Invalid garment file")
        expected.update(f"Drape_{tag:08X}_{i:03d}" for i in range(width))
        ue.log(f"NEWCOMER {name} garment channels {width}")
    if shapes(obj) != expected or len(speech) < 6:
        raise ValueError(f"Unexpected speech or garment shapes for {name}")
    rig = obj.get_editor_property("skeleton").get_name()
    ue.log(f"NEWCOMER {name} shared rig {rig}, slots {slots(obj)}, {len(speech)} speech shapes")


def check_prop(name, obj):
    box = obj.get_bounding_box()
    span = box.max - box.min
    for axis, (low, high) in zip("xyz", PROPS[name]):
        if not low <= getattr(span, axis) <= high:
            raise ValueError(f"Unexpected {name} bounds {box}")
    if name == "EzgiWagonWheel" and (box.max + box.min).length() > 1:
        raise ValueError("Wheel must pivot at its hub")
    # The rope feet and basket floor each sit on their local ground plane.
    # Sway about the centre of the basket rim without tipping the pilot.
    if name in ("BalloonBasket", "BalloonEnvelope", "TobinPack"):
        centre = (box.max + box.min) * 0.5
        if abs(box.min.z) > 1.0 or max(abs(centre.x), abs(centre.y)) > 2.0:
            raise ValueError(f"Unexpected {name} pivot {box}")
    ue.log(f"NEWCOMER {name} bounds {box}")


def check_tortoise(mesh):
    skeleton = mesh.get_editor_property("skeleton")
    expected = f"{CAST}/{TORTOISE}/{TORTOISE}_Skeleton.{TORTOISE}_Skeleton"
    if not skeleton or skeleton.get_path_name() != expected:
        raise ValueError("The tortoise needs its own skeleton")
    pose = ue.AnimPoseExtensions.get_reference_pose(skeleton)
    bones = [str(name) for name in ue.AnimPoseExtensions.get_bone_names(pose)]
    if len(bones) != 34 or bones[0] != "VillageRig" or len(set(bones)) != 34:
        raise ValueError("Expected a fixed root and 33 tortoise joints")
    ue.log(f"NEWCOMER {TORTOISE} joints {len(bones) - 1}")
    return skeleton


def tortoise_paint(replace, pending):
    folder = ROOT + "/Land"
    path = f"{folder}/{PAINT}"
    if replace or not LIB.does_asset_exist(path):
        job = configure(ue.AssetImportTask(), filename=str(SOURCE / (PAINT + ".jpg")),
                        destination_path=folder, destination_name=PAINT, automated=True,
                        save=False, replace_existing=replace)
        ue.AssetToolsHelpers.get_asset_tools().import_asset_tasks([job])
        paint, = [obj for obj in job.get_objects() if isinstance(obj, ue.Texture2D)]
        pending.append(paint)
    else:
        paint = load(path)
    if not isinstance(paint, ue.Texture2D) or paint.get_path_name() != f"{path}.{PAINT}":
        raise ValueError(f"Unexpected texture at {path}")
    ue.log(f"NEWCOMER verified {PAINT}")


def folder_for(name):
    return ROOT + "/Land" if name in PROPS else f"{CAST}/{name}"


def main():
    subset = os.getenv("VILLAGE_MODELS", "")
    known = set(BODIES) | set(PROPS) | {TORTOISE}
    selected = {s.strip() for s in subset.split(",")} if subset else known - {"VillageMags"}
    # The smith's separate hand prop is optional in existing body-only workspaces.
    if not subset and not (SOURCE / "TobinPack.fbx").is_file() and not LIB.does_asset_exist(
            f"{ROOT}/Land/TobinPack"):
        selected.discard("TobinPack")
    replace = os.getenv("VILLAGE_REIMPORT") == "1"
    if not selected <= known or (replace and not subset):
        raise ValueError("Supply an explicit list of known models before replacing a working copy")
    # Check all inputs before making the first package dirty.
    if TORTOISE in selected and (replace or not LIB.does_asset_exist(f"{ROOT}/Land/{PAINT}")):
        if not (SOURCE / (PAINT + ".jpg")).is_file():
            raise FileNotFoundError(PAINT + ".jpg")
    for name in sorted(selected):
        folder = folder_for(name)
        if replace or not LIB.does_asset_exist(f"{folder}/{name}"):
            if not (SOURCE / (name + ".fbx")).is_file():
                raise FileNotFoundError(name + ".fbx")
    pending = []
    for name in sorted(selected):
        ref = BODIES.get(name)
        folder = folder_for(name)
        dest = f"{folder}/{name}"
        fresh = replace or not LIB.does_asset_exist(dest)
        reference = load(f"{CAST}/{ref}/{ref}") if ref else None
        obj = import_fbx(name, folder, reference, replace) if fresh else load(dest)
        if name == TORTOISE:
            skeleton = check_tortoise(obj)
            if fresh:
                pending.append(skeleton)
            tortoise_paint(replace, pending)
        elif ref:
            check_body(name, obj, reference)
        else:
            check_prop(name, obj)
        if fresh:
            pending.append(obj)
    for obj in pending:
        if not LIB.save_loaded_asset(obj, only_if_is_dirty=False):
            raise RuntimeError(f"Save failed for {obj.get_name()}")
    ue.log(f"NEWCOMER verified {len(selected)}, saved {len(pending)}")


if __name__ == "__main__":
    main()
