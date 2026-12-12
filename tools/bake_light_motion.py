"""Bake the settler's four lights with Blender 5.x (bpy).

Run with python tools/bake_light_motion.py or blender -b -P tools/bake_light_motion.py.
HV_MOTION_BLEND optionally saves the editable rig scene. Export control curves
instead of bone matrices so runtime IK can fit the six bodies and F6 timings.
"""
import json
import os
from pathlib import Path

import bpy

ROOT = Path(__file__).resolve().parents[1]
MODEL = ROOT / "game/characters/settler.glb"
OUT = ROOT / "game/world/data/light_motion.json"

# One continuous performance. Frames at 100 fps are animation coordinates only.
# Contact markers are retimed by Combo Studio during playback.
MARKS = [0, 16, 30, 48, 76]
# Pelvis leads the ribcage, then settles before the upper body comes to rest.
# frame, total yaw, hip yaw, pitch, bank, crouch cm, sway cm, gaze
BODY = [
    (0,   0,   0,  0,   0,  0,  0,  0),
    (4, -24, -10,  4,  -5,  4, -2, 12),
    (7, -39,  -5,  8,  -7, 10, -4, 26),
    (11,-17,  11, 11,   1, 12, -3, 13),
    (16, 31,  15, 12,   8, 12,  2,-24),
    (20, 53,   9, 13,  12, 15,  5,-39),
    (23, 44,  -5, 10,  10, 14,  4,-34),
    (27, 13, -14,  8,   2, 10,  1,-10),
    (30,-13, -16,  9,  -5, 12, -2, 12),
    (34,-38, -10,  7, -11, 15, -4, 28),
    (38,-45,   3,  4,  -7, 11, -5, 34),
    (42,-22,  12,  6,  -3, 10, -3, 17),
    (48, 24,  15, 22,   7, 21,  3,-19),
    (52, 39,  21, 28,  10, 25,  5,-28),
    (56, 43,  18, 15,   7, 17,  3,-13),
    (61, 12,   8,  6,   3, 11,  1, 23),
    (66,-26, -11,  4,  -7,  9, -3, 31),
    (71,-20,   8,  8,  -9, 12, -4, 20),
    (76, 34,  19, 17,   6, 18,  2,-26),
    (82, 62,  16, 22,  11, 20,  5,-40),
    (88, 48,  10, 17,   7, 16,  3,-34),
]
# Wrist targets in cm relative to each shoulder in character space
# (+X left, +Y up, +Z forward). Last three channels steer the hand socket.
# Keys are offset from the body on purpose, including across all four contacts.
ARMS = [
    # f   right        left          yaw pitch roll
    (0,   -8,-47,  5,  10,-42, 12,    0,  12,   0),
    (5,  -34,-19,  0,   0,-17, 29,  -60,  41,  17),
    (9,  -40, 11,  9,  -3,-16, 33, -101,  32,  30),
    (12, -29,  8, 35,   8,-22, 26,  -73,  16,  48),
    (16,   7,-10, 49,  27,-26,  4,   -6,  -7,  52),
    (20,  33,-22, 26,  33,-24,-13,   67, -16,  54),
    (23,  36,-24, 17,  29,-21,-14,  100,  -8,  46),
    (26,  32,-20, 34,  23,-18,  6,   78,   0,  33),
    (30,  14,-10, 47,  13,-12, 28,    6,   4,  21),
    (34, -19,  0, 41,  -4, -8, 34,  -58,  20,  12),
    (37, -31, 12, 23,  -8, -7, 33,  -86,  36,   3),
    (41, -18, 34, 18,   0,-15, 31,  -61,  69,   5),
    (44,  -6, 36, 31,  15,-19, 23,  -21,  56,  13),
    (48,   4,-10, 49,  29,-28,  2,   -2,  -4,  26),
    (52,  15,-34, 28,  27,-25,-20,   39, -43,  38),
    (57,  17,-25, 31,  17,-19,  1,   58, -28,  27),
    (62,  -7,-16, 29,  -2,-12, 29,    2,  29,  -4),
    (66, -28, -8,  3,  -8, -9, 33,  -95,  33,  21),
    (70, -45,  7, -7,   3,-15, 30, -130,  14,  52),
    (73, -32,  3, 31,  19,-22, 18,  -84,   5,  66),
    (76,   6, -7, 49,  32,-24, -9,    0,  -3,  64),
    (80,  34,-18, 29,  35,-25,-18,   79,  -9,  56),
    (84,  34,-26,  6,  27,-28,-14,  120, -19,  39),
    (88,  27,-29, 19,  19,-30,  3,   94, -41,  20),
]
BODY_KEYS = "twist pelvis bend lean crouch sway head".split()
ARM_KEYS = "rx ry rz lx ly lz yaw pitch roll".split()


def animate(bone, keys, table):
    for frame, *values in table:
        for channel, value in zip(keys, values, strict=True):
            bone[channel] = float(value)
            bone.keyframe_insert(data_path=f'["{channel}"]', frame=frame, group=bone.name)


def bake():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(MODEL))
    rig = next(obj for obj in bpy.data.objects if obj.type == "ARMATURE")
    rig.animation_data_clear()
    bones = rig.pose.bones
    scene = bpy.context.scene
    scene.render.fps = 100
    scene.frame_start, scene.frame_end = 0, BODY[-1][0]
    for i, frame in enumerate(MARKS[1:], 1):
        scene.timeline_markers.new(f"Light {i}", frame=frame)
    animate(bones["pelvis"], BODY_KEYS, BODY)
    animate(bones["hand_r"], ARM_KEYS, ARMS)
    rig.animation_data.action.name = "Settler | Four lights"
    channels = BODY_KEYS + ARM_KEYS
    frames = []
    for frame in range(scene.frame_end + 1):
        scene.frame_set(frame)
        values = [bones["pelvis"][k] for k in BODY_KEYS] + [bones["hand_r"][k] for k in ARM_KEYS]
        frames.append([round(value, 3) for value in values])
    for f, *keys in BODY:
        assert frames[f][:len(keys)] == keys
    for f, *keys in ARMS:
        assert frames[f][len(BODY_KEYS):] == keys
    assert frames[15][0] < frames[16][0] < frames[17][0]
    data = {"contacts": MARKS, "channels": channels, "frames": frames}
    OUT.write_text(json.dumps(data, separators=(",", ":")).replace("],[", "],\n[" ) + "\n", encoding="utf-8", newline="\n")
    if os.getenv("HV_MOTION_BLEND"):
        bpy.ops.wm.save_as_mainfile(filepath=os.environ["HV_MOTION_BLEND"])
    print(rig.name, len(frames), "frames,", len(channels), "channels")


if __name__ == "__main__":
    bake()
