"""Rebuild the shipped wilds layer. Resource IDs encode permanent lattice sites.
Run with --check in CI to verify both the content and its serialized order.
"""
import argparse
import json
import math
from pathlib import Path
from random import Random

ROOT = Path(__file__).resolve().parents[1] / "game/world/data"
SPACING = 8



def near_road(x, z, track, width=3):
    for (ax, az), (bx, bz) in zip(track, track[1:]):
        dx, dz = bx - ax, bz - az
        t = max(0, min(1, ((x - ax)*dx + (z - az)*dz) / (dx*dx + dz*dz)))
        if math.hypot(x - ax - t*dx, z - az - t*dz) < width:
            return True
    return False


def generate():
    track = json.loads((ROOT / "chains/bramble.json").read_text())["track"]
    woods = json.loads((ROOT / "whisperwood.json").read_text())
    west, north, east, south = next(area["bounds"] for area in json.loads(
        (ROOT / "areas.json").read_text())["areas"] if area["id"] == "whisperwood")
    forest = woods["forest"]
    # Landmarks (land.json) keep a clearing; skipped sites never renumber others.
    landmarks = [(*mark["at"], mark.get("clear", 0)) for mark in
                 json.loads((ROOT / "land.json").read_text())["landmarks"]]
    rows = []
    for iz in range(-39, 40):
        for ix in range(-39, 40):
            # A site owns its PRNG: adding a neighbour never renumbers or moves it.
            rng = Random(18000000 + (iz + 39) * 100 + ix + 39)
            x = round(ix * SPACING + rng.uniform(-2.8, 2.8), 2)
            z = round(iz * SPACING + rng.uniform(-2.8, 2.8), 2)
            if max(abs(x), abs(z)) < 64 or (x < 76 and abs(z) < 12 and near_road(x, z, track)):
                continue
            channel = 198 + 28 * math.sin(z * .014 - .65) + 10 * math.sin(z * .033)
            if abs(x - channel) < 13:
                continue
            if any(math.hypot(x - lx, z - lz) < clear for lx, lz, clear in landmarks):
                continue
            cover = math.sin(x * .028) * math.cos(z * .036) + .4 * math.sin((x + z) * .047)
            roll = rng.random()
            pine_chance = .74 if cover > -.08 or max(abs(x), abs(z)) > 296 else .07
            if roll < pine_chance:
                kind = "pine"
            elif roll < pine_chance + .044:
                kind = "boulder"
            elif roll < pine_chance + .093:
                kind = "fallen_stick"
            elif roll < pine_chance + .13:
                kind = "loose_stone"
            elif west < x < east and north < z < south and roll < forest["density"]:
                kind = "pine"
            else:
                continue
            yaw = round(rng.uniform(-math.pi, math.pi), 3)
            scale = rng.uniform(.78, 1.21)
            variant = rng.randrange(3)
            inset = min(x - west, east - x, z - north, south - z)
            if inset > 0 and kind == "pine":
                blend = min(1, inset / forest["edge_blend"])
                scale *= 1 + (forest["pine_scale"] - 1)*blend
            # Keep every existing site's identifier. Move path-side trunks and
            # rocks to a shoulder so the trail remains walkable.
            if kind in ("pine", "boulder"):
                def clear(px, pz):
                    if near_road(px, pz, woods["path"], woods["path_width"] + .8):
                        return False
                    gate = woods["gateway"]
                    return all(math.hypot(px - sx, pz - sz) >= gate["tree_clearance"]
                               for sx, sz, *_ in [*gate["stones"], gate["sign"]])

                if not clear(x, z):
                    # The approach turns north. Either axis may be the shoulder.
                    for step in (3.5, 5.5, 7.5, 10.0):
                        choices = [(round(x + dx, 2), round(z + dz, 2)) for dx, dz in
                                   ((0, step), (0, -step), (step, 0), (-step, 0))]
                        free = [p for p in choices if clear(*p)]
                        if free:
                            x, z = free[0]
                            break
                    else:
                        raise ValueError(f"No clear trail shoulder near {(x, z)}")
            rows.append(dict(id=f"wild-{kind.replace('_','-')}-{ix+39:02}-{iz+39:02}", kind=kind,
                             pos=[x, 0, z], yaw=yaw, scale=round(scale, 3), variant=variant))
    return rows


def document():
    lines = [json.dumps(r, separators=(",", ":")) for r in generate()]
    zones = json.loads((ROOT / "critters.json").read_text(encoding="utf-8"))["zones"]
    zones = json.dumps(zones, separators=(",", ":"))
    return '{"format":1,"critter_zones":' + zones + ',"objects":[\n' + ",\n".join(lines) + "\n]}\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    target = ROOT / "wilds.json"
    if args.check:
        if target.read_bytes() != document().encode():
            raise SystemExit("wilds.json differs from its deterministic generator")
    else:
        target.write_bytes(document().encode())

