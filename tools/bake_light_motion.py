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
# Frame, ribcage yaw, pelvis yaw, pitch, bank, depth below idle (cm),
# weight to the left (cm), head counter-turn, weight forward (cm).
# The base idle already carries the right hip back and both hips behind
# the ankles. Drive onto the right boot, open left, then compress low.
# Stay low across the return, let the trailing shoulder catch up, then
# spot the end of the turn before the chest. Head is yaw relative to twist.
BODY = [
    (0,    0,   0,  0,   0,  0,   0,   0,   0),
    (4,  -18, -10,  6,  -4,  5,   3,  16,  -1),
    (7,  -30,   3, 12,  -6,  9,   5,  28,   1),
    (11,  -8,  22, 16,   1, 11,  -2,  12,   7),
    (16,  43,  29, 20,  10, 14,  -9, -37,  13),
    (19,  60,  20, 23,  13, 16, -10, -55,  14),
    (23,  47,   3, 19,   7, 14,  -7, -46,  11),
    (27,   9, -11, 12,  -3, 11,   1, -10,   9),
    (30, -24, -16,  9, -10, 12,   7,  21,   8),
    (34, -43,  -9,  9, -13, 14,  10,  39,   7),
    (38, -49,   8,  5,  -8, 12,   8,  48,   5),
    (42, -17,  25, 10,   1, 11,   3,  20,   8),
    (48,  36,  32, 26,  12, 20,  -9, -30,  15),
    (51,  53,  36, 31,  14, 23, -10, -42,  17),
    (54,  56,  28, 24,  11, 19,  -9, -25,  16),
    (58,  32,  11, 11,   7, 14,  -5,  12,  15),
    (62,   2,  -4,  5,   2, 12,   0,  42,  14),
    (67, -28,  -6,  6,  -8, 13,   5,  57,  14),
    (71, -10,  19, 12, -12, 15,   8,  26,  15),
    (76,  43,  26, 22,  -4, 19,   9, -37,  17),
    (80,  64,  19, 26,   7, 22,   9, -57,  18),
    (84,  59,  10, 21,   9, 20,   6, -54,  14),
    (88,  41,   6, 15,   5, 14,   4, -38,   9),
]
# Ankle clearance and forward offset in centimetres. The turn takes off
# from the right leg, tucks the left knee first and lands left then right.
# The engine fits the horizontal plants to the actual distance travelled.
FEET = [
    #     left        right
    (0,    0,   0,     0,   0),
    (7,    0,   0,    10,   1),
    (13,   0,   0,     4,   0),
    (16,   0,   0,     0,   0),
    (21,   6,  -3,     0,   0),
    (29,   0,   0,     0,   0),
    (30,   0,   0,     0,   0),
    (37,   0,   0,    10,  -3),
    (44,   0,   0,     3,   0),
    (48,   0,   0,     0,   0),
    (52,   4,  -2,     0,   0),
    (56,  17,   0,     5,   0),
    (61,  24,  12,     9,  -9),
    (65,  15,  10,    12, -15),
    (70,   2,   0,     8,  -7),
    (71,   0,   0,     6,  -5),
    (75,   0,   0,     0,   0),
    (76,   0,   0,     0,   0),
    (88,   0,   0,     0,   0),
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
    (26,  11,-19, 38,  23,-18,  6,   78,   0,  33),
    (30, -27,-12, 39,  13,-12, 28,    6,   4,  21),
    (34, -33,  0, 31,  -4, -8, 34,  -58,  20,  12),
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
BODY_KEYS = "twist pelvis bend lean crouch sway head drive".split()
FOOT_KEYS = "lift_l pass_l lift_r pass_r".split()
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
    animate(bones["foot_l"], FOOT_KEYS[:2], [(f, a, b) for f, a, b, _, _ in FEET])
    animate(bones["foot_r"], FOOT_KEYS[2:], [(f, a, b) for f, _, _, a, b in FEET])
    rig.animation_data.action.name = "Settler | Four lights"
    channels = BODY_KEYS + ARM_KEYS + FOOT_KEYS
    frames = []
    for frame in range(scene.frame_end + 1):
        scene.frame_set(frame)
        values = [bones["pelvis"][k] for k in BODY_KEYS] + [bones["hand_r"][k] for k in ARM_KEYS]
        values.extend(bones["foot_l"][k] for k in FOOT_KEYS[:2])
        values.extend(bones["foot_r"][k] for k in FOOT_KEYS[2:])
        frames.append([round(value, 3) for value in values])
    for f, *keys in BODY:
        assert frames[f][:len(keys)] == keys
    for f, *keys in ARMS:
        assert frames[f][len(BODY_KEYS):-len(FOOT_KEYS)] == keys
    for f, *keys in FEET:
        assert frames[f][-len(FOOT_KEYS):] == keys
    assert frames[15][0] < frames[16][0] < frames[17][0]
    data = {"contacts": MARKS, "channels": channels, "frames": frames}
    OUT.write_text(json.dumps(data, separators=(",", ":")).replace("],[", "],\n[" ) + "\n", encoding="utf-8", newline="\n")
    if os.getenv("HV_MOTION_BLEND"):
        bpy.ops.wm.save_as_mainfile(filepath=os.environ["HV_MOTION_BLEND"])
    print(rig.name, len(frames), "frames,", len(channels), "channels")


if __name__ == "__main__":
    bake()
