"""Build a separate Godot fit project. Never write to the source models or live game."""
import argparse
from io import BytesIO
import json
from pathlib import Path
import shutil
import struct

import bpy
from repair import repair
from crop import under_hat
from PIL import Image

BODIES = ("lean_man", "man", "muscular_man", "woman", "muscular_woman",
          "strong_woman", "heavy_strong_woman")
STYLES = ("crew", "long_straight", "afro", "bob")


def glb(path):
    data = path.read_bytes()
    magic, version, size, length, kind = struct.unpack_from("<4sIII4s", data)
    if (magic, version, size, kind) != (b"glTF", 2, len(data), b"JSON"):
        raise ValueError(f"Invalid GLB: {path.name}")
    return json.loads(data[20:20+length]), data[length+28:]


def triangles(doc):
    return sum(doc["accessors"][p["indices"]]["count"] // 3
               for mesh in doc["meshes"] for p in mesh["primitives"])


def compress_textures(path):
    doc, binary = glb(path)
    images = {image["bufferView"]: image for image in doc["images"]}
    data = bytearray()
    for index, view in enumerate(doc["bufferViews"]):
        offset = view.get("byteOffset", 0)
        chunk = binary[offset:offset + view["byteLength"]]
        if index in images:
            with Image.open(BytesIO(chunk)) as texture:
                if texture.format == "JPEG" and max(texture.size) <= 1024:
                    pass
                else:
                    texture.thumbnail((1024, 1024), Image.Resampling.LANCZOS)
                    jpeg = BytesIO()
                    texture.convert("RGB").save(jpeg, "JPEG", quality=92, subsampling=0)
                    chunk = jpeg.getvalue()
            images[index]["mimeType"] = "image/jpeg"
        view.update(byteOffset=len(data), byteLength=len(chunk))
        data.extend(chunk)
        data.extend(bytes(-len(data) % 4))
    doc["buffers"][0]["byteLength"] = len(data)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    path.write_bytes(struct.pack("<4sIII4s", b"glTF", 2, 28+len(header)+len(data),
                                 len(header), b"JSON") + header +
                     struct.pack("<I4s", len(data), b"BIN\0") + data)


def prepare(source, target, budget=10000, hair=False):
    original, _ = glb(source)
    if any("uri" in x for x in original["buffers"] + original["images"]):
        raise ValueError(f"{source.name} must be self-contained")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source), import_pack_images=True)
    rigs = [ob for ob in bpy.context.scene.objects if ob.type == "ARMATURE"]
    if len(rigs) != int(not hair):
        raise ValueError(f"Unexpected number of rigs on {source.name}")
    if rigs:
        rig = rigs[0]
        rig.name = "SmartRigArmature"
        rig.data.pose_position = "REST"
        rig.animation_data_clear()
        names = {b.name.replace(":", "_") for b in rig.data.bones}
        if "mixamorig_Hips" not in names:
            raise ValueError(f"Unrecognized hip on {source.name}")
        mapping = "mixamo_fingers" if "mixamorig_LeftHandIndex1" in names else "mixamo_humanoid"
    for ob in bpy.context.scene.objects:
        if rigs and ob.type == 'MESH' and not ob.vertex_groups:
            continue
        ob.animation_data_clear()
        if ob.type == "MESH" and not hair:
            repair(ob, source.stem)
        if ob.type == "MESH" and triangles(original) > budget:
            mod = ob.modifiers.new("Reduce", "DECIMATE")
            mod.ratio = budget / triangles(original)
            mod.use_collapse_triangulate = True
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
            bpy.ops.object.modifier_apply(modifier=mod.name)
            # Blender may fix duplicate or unused mesh records on first check.
            if ob.data.validate():
                print("Cleaned mesh records", source.name)
            if ob.data.validate():
                raise ValueError(f"Invalid geometry in {source.name}")
    bpy.ops.export_scene.gltf(filepath=str(target), export_format="GLB",
        export_animations=False, export_image_format="AUTO",
        export_skins=True, export_rest_position_armature=True, export_yup=True)
    compress_textures(target)
    doc, binary = glb(target)
    if doc.get("animations") or bool(doc.get("skins")) == hair:
        raise ValueError(f"Check skin/animation export on {target.name}")
    if len(doc.get("images", [])) < len(original["images"]):
        raise ValueError(f"Lost a texture on {target.name}")
    for image in doc["images"]:
        view = doc["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset", 0)
        with Image.open(BytesIO(binary[start:start + view["byteLength"]])) as texture:
            if texture.format != "JPEG" or max(texture.size) > 1024:
                raise ValueError(f"Check image conversion for {target.name}")
    if rigs:
        target.with_suffix(".glb.import").write_text(
            '[remap]\nimporter="scene"\ntype="PackedScene"\n[params]\n'
            'animation/import=false\nskins/use_named_skins=true\n'
            'gltf/embedded_image_handling=3\n'
            '_subresources={"nodes":{"PATH:SmartRigArmature/Skeleton3D":{\n'
            f'"retarget/bone_map": Resource("res://characters/{mapping}.tres"),\n'
            '"retarget/rest_fixer/fix_silhouette/enable":true\n}}}\n', encoding="utf8")
    return dict(id=source.stem, original_triangles=triangles(original),
                triangles=triangles(doc), images=len(doc["images"]),
                bytes=target.stat().st_size, source_bytes=source.stat().st_size)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("game", type=Path, help="Repository game directory")
    ap.add_argument("batch", type=Path, help="Folder containing bodies_walk and hair")
    ap.add_argument("output", type=Path, help="New, empty review directory")
    args = ap.parse_args()
    bodies = [args.batch / "bodies_walk" / f"{look}_{body}.glb"
              for body in BODIES for look in ("settler", "wood", "elder")]
    hair = [args.batch / "hair" / f"hair_{key}.glb" for key in STYLES]
    missing = [p.name for p in bodies + hair if not p.is_file()]
    if missing:
        ap.error(f"Missing {len(missing)} files: " + ", ".join(missing))
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    (out / "characters").mkdir()
    (out / "models").mkdir()
    wear = out / "art/meshy/wear"
    wear.mkdir(parents=True)
    prior = args.game / "art/meshy/wear"
    manifest = json.loads((prior / "wear.json").read_text(encoding="utf8"))
    for row in manifest["pieces"]:
        for key in ("file", "under_hat"):
            if key in row:
                name = Path(row[key]).name
                shutil.copyfile(prior / name, wear / name)
    for name in ["player_clips.res", "mixamo_fingers.tres", "mixamo_humanoid.tres"]:
        shutil.copyfile(args.game / "characters" / name, out / "characters" / name)
    for name in ["room.gd", "room.tscn", "project.godot", "review.gd", "verify.gd"]:
        shutil.copyfile(Path(__file__).with_name(name), out / name)
    rows = [prepare(p.resolve(), out / "models" / p.name) for p in bodies]
    fits = {"crew": (.245, .127, .001, 0), "long_straight": (.406, .035, -.025, 0),
            "afro": (.318, .158, -.032, -55), "bob": (.275, .096, -.016, 0)}
    for source in hair:
        scale, y, z, pitch = fits[source.stem.removeprefix("hair_")]
        shutil.copyfile(source, wear / source.name)
        row = dict(id=source.stem, kind="hair", file="res://art/meshy/wear/" + source.name,
                   under_hat=f"res://art/meshy/wear/{source.stem}_underhat.glb", tint=True,
                   offset=[0, y, z], rotation_degrees=[pitch, 0, 0], scale=scale)
        under_hat(wear, row)
        manifest["pieces"].append(row)
    (wear / "wear.json").write_text(json.dumps(manifest, indent="\t"), encoding="utf8")
    (out / "inventory.json").write_text(json.dumps(rows, indent=2), encoding="utf8")


if __name__ == "__main__":
    main()
