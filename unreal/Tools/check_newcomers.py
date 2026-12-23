"""Check the private arrival takes before copying or packaging them.

Run from unreal with python Tools/check_newcomers.py [path/to/Tracks].
The optional directory holds the new takes. Reference poses default to the
project's own Tracks directory. This tool does not edit the game or any files.
"""
import argparse
import math
from pathlib import Path
import struct
import zlib

TRACKS = Path(__file__).resolve().parents[1] / "Content/Firelight/Tracks"
HEADER = struct.Struct("<4sIII")
JOINT = struct.Struct("<7f")
SHARED = {"Talk": 4, "Excited": 4, "Listen": 4, "Wave": 2, "Point": 2.5,
          "Laugh": 2.5, "Shrug": 1.5, "LookUp": 3, "Greet": 2.5}
LOOPS = {"Talk", "Excited", "Listen", "HailBalloonist"}
PERSONAL = {"StepDownEzgi": ("0", 4), "ClimbBalloonist": ("1", 4),
            "HailBalloonist": ("1", 3), "LeanAmbrose": ("1", 4),
            "SetTobin": ("1", 3), "SoilHazel": ("0", 5),
            "HeaveMags": ("Mags", 5), "CrouchWren": ("0", 4)}
# Displacement in component space, in centimetres. Applies to every joint.
TRAVEL = {"StepDownEzgi": (0, 67.5, -38), "ClimbBalloonist": (0, 124.5, -8)}
STANDING = {"0": ("VillageWalk0", 0), "1": ("VillageWalk1", 0), "Mags": ("VillageMags", 171)}
TORTOISE = "VillageTortoise"


def catalog():
    for action, duration in SHARED.items():
        for rig in STANDING:
            yield "Scene" + action + rig, rig, action, duration
    for action, (rig, duration) in PERSONAL.items():
        yield "Scene" + action, rig, action, duration
    yield TORTOISE, None, TORTOISE, 18


def decode(data, duration=None):
    """FCampTake::Read plus the 33-joint, 60 Hz contract for this set."""
    if len(data) < HEADER.size:
        raise ValueError("short header")
    magic, count, joints, rate = HEADER.unpack_from(data)
    if (magic != b"HVP1" or joints != 33 or rate != 60 or not 2 <= count <= 36000
            or len(data) != HEADER.size + joints * (32 + JOINT.size * count)):
        raise ValueError("invalid HVP1 layout")
    if duration is not None and count != 1 + rate * duration:
        raise ValueError(f"expected {duration} s including both endpoints")
    offset = HEADER.size + 32 * joints
    fields = struct.unpack_from("<" + "32s" * joints, data, HEADER.size)
    names = tuple(field.split(b"\0", 1)[0].decode("ascii") for field in fields)
    if any(not name or field[-1] for name, field in zip(names, fields)) or len(set(map(str.lower, names))) != joints:
        raise ValueError("empty, unterminated or repeated joint")
    samples = list(JOINT.iter_unpack(memoryview(data)[offset:]))
    for i, value in enumerate(samples):
        if (not all(map(math.isfinite, value)) or abs(math.hypot(*value[:4]) - 1) > .0001
                or max(map(abs, value[4:])) > 1000):
            raise ValueError(f"invalid transform at frame {i // joints}, {names[i % joints]}")
    return names, [samples[i:i + joints] for i in range(0, len(samples), joints)]


def same(a, b, delta=(0, 0, 0)):
    # The two signs of a unit quaternion describe the same rotation.
    return (min(math.dist(a[:4], b[:4]), math.dist(a[:4], [-v for v in b[:4]])) < .0001
            and all(abs(y - x - d) < .002 for x, y, d in zip(a[4:], b[4:], delta)))


def match(start, end, message, delta=(0, 0, 0)):
    if not all(same(a, b, delta) for a, b in zip(start, end)):
        raise ValueError(message)


def moving(poses):
    if all(all(same(a, b) for a, b in zip(poses[0], frame)) for frame in poses[1:]):
        raise ValueError("stationary take")


def check_turns(names, poses):
    for i, (before, after) in enumerate(zip(poses, poses[1:])):
        for name, a, b in zip(names, before, after):
            # Flag large one-frame flips for review, including inside loops.
            if abs(sum(x * y for x, y in zip(a[:4], b[:4]))) < math.cos(math.radians(15)):
                raise ValueError(f"rotation jump after frame {i}, {name}")


def check(action, names, poses, reference):
    check_turns(names, poses)
    if action == TORTOISE:
        if names != tuple(f"joint_{k:02}" for k in range(1, 34)):
            raise ValueError("unexpected tortoise rig")
        for a, b in ((0, 4), (4, 8), (8, 14), (14, 18)):
            moving(poses[a * 60:b * 60 + 1])
        match(poses[0], poses[4 * 60], "walk seam")
        match(poses[8 * 60], poses[14 * 60], "sleep seam")
        for frame in poses:
            if not all(same(frame[0], frame[k]) for k in (1, 2, 3, 13, 14, 15, 16, 17, 18)):
                raise ValueError("tower moved relative to the shell")
        return
    moving(poses)
    rig, standing = reference
    if names != rig:
        raise ValueError("reference skeleton mismatch")
    if action in LOOPS:
        match(poses[0], poses[-1], "loop seam")
    else:
        match(standing, poses[0], "start pose")
        match(standing, poses[-1], "end pose", TRAVEL.get(action, (0, 0, 0)))
    # A step or climb can move both feet. Greet and Soil keep the left planted.
    if action not in TRAVEL:
        feet = ("FootL", "ToeL") if action in ("Greet", "SoilHazel") else ("FootL", "ToeL", "FootR", "ToeR")
        for name in feet:
            index = names.index(name)
            if any(not same(standing[index], frame[index]) for frame in poses):
                raise ValueError(f"moving support joint {name}")


def check_walk(data, shared):
    """A personal walk replaces only samples 140 through 199 of VillageWalk0."""
    names, poses = decode(data)
    if len(poses) < 200:
        raise ValueError("missing walk frames")
    start = HEADER.size + 32 * len(names)
    stride = JOINT.size * len(names)
    if (data[:start + 140 * stride] != shared[:start + 140 * stride]
            or data[start + 200 * stride:] != shared[start + 200 * stride:]):
        raise ValueError("walk changed the rig or another activity")
    walking = poses[140:200]
    match(walking[0], walking[-1], "walk seam")
    moving(walking)
    check_turns(names, walking)
    # The flat part of stance counters the actor's translation exactly.
    # Heel and toe rolls are checked separately against the actual shoe mesh.
    for name, first in (("FootR", 9), ("FootL", 38)):
        foot = names.index(name)
        for i in range(first, first + 13):
            if not same(walking[i][foot], walking[i + 1][foot], (0, -118 / 60, 0)):
                raise ValueError(f"sliding support foot {name} after frame {140 + i}")


def check_drape(data):
    """Return the set of fitted (take checksum, first sample, length) intervals."""
    if len(data) < HEADER.size:
        raise ValueError("short garment header")
    magic, tag, width, count = HEADER.unpack_from(data)
    offset = HEADER.size
    if (magic != b"HVD1" or not 1 <= width <= 96 or not 1 <= count <= 32
            or tag != zlib.crc32(data[offset:])):
        raise ValueError("invalid garment header or checksum")
    spans = set()
    for _ in range(count):
        if offset + 12 > len(data):
            raise ValueError("short interval")
        key, first, frames = struct.unpack_from("<III", data, offset)
        offset += 12
        end = offset + frames * width * 4
        if frames < 2 or first + frames > 36000 or end > len(data):
            raise ValueError("invalid garment interval")
        if any(k == key and start < first + frames and first < start + n for k, start, n in spans):
            raise ValueError("overlapping garment intervals")
        spans.add((key, first, frames))
        values = memoryview(data)[offset:end]
        if any(not -1 <= w <= 1 for w, in struct.iter_unpack("<f", values)):
            raise ValueError("invalid garment weight")
        if values[:width * 4] != values[-width * 4:]:
            raise ValueError("open garment seam")
        offset = end
    if offset != len(data):
        raise ValueError("trailing garment data")
    return spans


def fitted_takes(tracks, references):
    base = zlib.crc32((references / "VillageWalk0.hvp").read_bytes())
    yield base, 0, 133
    yield base, 140, 60
    personal = tracks / "VillageWalkEzgi.hvp"
    if personal.exists():
        yield zlib.crc32(personal.read_bytes()), 140, 60
    for name, rig, action, duration in catalog():
        if rig == "0" and (action in SHARED or action == "StepDownEzgi"):
            yield zlib.crc32((tracks / (name + ".hvp")).read_bytes()), 0, int(duration * 60) + 1


def read(directory, name, duration=None):
    return decode((directory / (name + ".hvp")).read_bytes(), duration)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tracks", nargs="?", type=Path, default=TRACKS)
    parser.add_argument("--references", type=Path, default=TRACKS)
    args = parser.parse_args()
    refs = {}
    for rig, (name, second) in STANDING.items():
        joints, frames = read(args.references, name)
        if len(frames) <= second * 60:
            raise SystemExit(f"{name} is missing the standing pose")
        refs[rig] = joints, frames[second * 60]
    total = 0
    for name, rig, action, duration in catalog():
        try:
            check(action, *read(args.tracks, name, duration), refs.get(rig))
        except (OSError, ValueError) as error:
            raise SystemExit(f"{name}: {error}") from error
        total += 1
    walk = args.tracks / "VillageWalkEzgi.hvp"
    if walk.exists():
        try:
            check_walk(walk.read_bytes(), (args.references / "VillageWalk0.hvp").read_bytes())
        except (OSError, ValueError) as error:
            raise SystemExit(f"{walk.name}: {error}") from error
        print("PASS VillageWalkEzgi walk interval, loop, stance speed and shared activities")
    garment = args.tracks / "VillageEzgiDrape.bin"
    if garment.exists():
        try:
            spans = check_drape(garment.read_bytes())
            if set(fitted_takes(args.tracks, args.references)) - spans:
                raise ValueError("missing or stale fit for one or more takes")
        except (OSError, ValueError) as error:
            raise SystemExit(f"{garment.name}: {error}") from error
        print(f"PASS {len(spans)} fitted garment intervals, take checksums, weights and seams")
    print(f"PASS {total} takes, HVP1 data, rigs, timing, seams, standing poses, support feet and tower")


if __name__ == "__main__":
    main()
