"""Hazelett Village character studio. Run in a new Python process with bpy installed."""
import argparse
import json
import math
from pathlib import Path
import re
import sys
import tempfile

from glb import Glb, require
from validate import check_rig, preflight, validate

PROFILES = Path(__file__).with_name("profiles.json")
TAG = re.compile(r"[A-Za-z][A-Za-z0-9_]{0,47}")
SOURCE = re.compile(r"[A-Za-z0-9][A-Za-z0-9_-]{0,95}\.glb")


def check_profile(name, profile):
    require(TAG.fullmatch(name) and name.lower() != "all", "Invalid profile identifier")
    require(SOURCE.fullmatch(profile["source"]), "Use a plain GLB basename under --input")
    require(profile["shape"] in ("standard", "compact", "heavy")
            and profile["gait"] in ("lean", "muscular", "large", "petite"), "Unknown shape or gait")

    def scalar(value):
        return type(value) in (int, float) and math.isfinite(value)

    def vector(key, length):
        values = profile[key]
        require(len(values) == length and all(scalar(x) for x in values),
                f"Expected {length} finite values in {key}")
        if length == 2:
            require(values[0] < values[1], f"Expected increasing {key}")

    fields = ("scale", "shoulder_x", "elbow_x", "wrist_x", "shoulder_y", "arm_z",
              "hip_x", "knee_y", "foot_yaw", "clearance", "walk_mps", "run_mps")
    require(all(scalar(profile[k]) for k in fields), "Non-finite calibration")
    require(0 < profile["scale"] <= 2 and 0 < profile["walk_mps"] < profile["run_mps"]
            and .1 < profile["shoulder_x"] < .36 < profile["elbow_x"] < .70
            and profile["elbow_x"] < profile["wrist_x"] < .9
            and .35 < profile["knee_y"] < .67 and 0 < profile["hip_x"] < .4
            and 0 <= profile["clearance"] < 1, "Check body landmarks, size and gait speeds")
    if profile["shape"] != "heavy":
        for field in ("arm_y", "arm_depth", "leg_x"):
            vector(field, 6)
        for field in ("stance_fade", "leg_blend"):
            vector(field, 2)
        if profile["stance_center"] is not None:
            vector("stance_center", 2)
    split = profile["split"]
    if split is not None:
        require(all(scalar(split[k]) for k in ("hem", "crotch", "fabric_y", "fade_y", "fade_width"))
                and type(split["cut_hem"]) is bool and 0 < split["hem"] < split["crotch"] < .95
                and split["fade_width"] > 0, "Check the leg split plane, hem and fade")


def select_profiles(path, tag):
    profiles = json.loads(path.read_text(encoding="utf-8"))
    require(isinstance(profiles, dict) and profiles, "Expected a non-empty profiles object")
    require(len({k.lower() for k in profiles}) == len(profiles), "Duplicate profile filenames")
    require(tag == "all" or tag in profiles, f"Unknown profile {tag}")
    chosen = profiles if tag == "all" else {tag: profiles[tag]}
    for key, cfg in chosen.items():
        check_profile(key, cfg)
    return chosen


def in_file(directory, name):
    require(SOURCE.fullmatch(name), f"Invalid input filename {name}")
    file = (directory / name).resolve(strict=True)
    require(file.parent == directory and file.is_file(), f"File escapes --input or is missing: {name}")
    return file


def prepare_build(source, target, cfg, tag, template):
    from geometry import prepare
    from rig import retarget

    model = Glb(source)
    raw = retarget(template, model, prepare(model, cfg), tag, cfg)
    with tempfile.TemporaryDirectory(prefix="review-", dir=target) as tmp:
        candidate = Path(tmp) / f"HV_{tag}.glb"
        candidate.write_bytes(raw)
        result = validate(candidate, cfg)
        # Publishing only validated files also keeps a failed import out of the viewer.
        with (target / candidate.name).open("xb") as output:
            output.write(raw)
    return result


def run(args):
    root = args.input.resolve(strict=True)
    require(root.is_dir(), "--input must be a directory")
    profiles = select_profiles(args.profiles, args.profile)
    if args.report:
        require(args.report.suffix.lower() == ".json" and not args.report.exists()
                and not args.report.is_symlink(), "Choose a new JSON report filename")
    results = {}
    if args.command == "validate":
        for tag, cfg in profiles.items():
            results[tag] = validate(in_file(root, f"HV_{tag}.glb"), cfg)
            print(f"PASS {tag}   {results[tag]['triangles']:,} triangles", flush=True)
    else:
        template = Glb(in_file(root, "settler.glb"))
        check_rig(template)
        sources = {}
        for tag, cfg in profiles.items():
            sources[tag] = in_file(root, cfg["source"])
            results[tag] = preflight(Glb(sources[tag]), cfg)
            print(f"READY {tag}   {results[tag]['triangles']:,} source triangles", flush=True)
        if args.command == "build":
            require(args.output and not args.output.is_symlink(), "Choose a new --output folder")
            args.output.mkdir(parents=True, exist_ok=False)
            target = args.output.resolve(strict=True)
            for tag, cfg in profiles.items():
                results[tag] = prepare_build(sources[tag], target, cfg, tag, template)
                print(f"PASS {tag}   {results[tag]['triangles']:,} triangles", flush=True)
    if args.report:
        with args.report.open("x", encoding="utf-8") as report:
            json.dump({"command": args.command, "profiles": results}, report, indent=2, allow_nan=False)
            report.write("\n")
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("preflight", "build", "validate"):
        sub = commands.add_parser(name)
        sub.add_argument("--input", type=Path, required=True, help="Local GLB directory")
        sub.add_argument("--profiles", type=Path, default=PROFILES, help="Calibration JSON")
        sub.add_argument("--profile", default="all", help="Profile key, e.g. M_Lean, or all")
        sub.add_argument("--report", type=Path, help="New JSON report file")
        if name == "build":
            sub.add_argument("--output", type=Path, required=True, help="New directory for approved GLBs")
    try:
        run(parser.parse_args())
    except (ValueError, RuntimeError, ImportError, KeyError, TypeError, OSError, IndexError) as err:
        print(f"Studio stopped: {err}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
