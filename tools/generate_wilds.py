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


# Land kinds from land.json (Nick approved the plan 2026-12-13). Each row is the
# chance a lattice site holds (pine, boulder, fallen stick, loose stone).
KINDS = {
    "woods": (.74, .044, .049, .037),
    "grove": (.2, .02, .04, .03),
    "plains": (.022, .016, .02, .03),
    "meadow": (.008, .006, .012, .02),
    "rocky": (.1, .22, .02, .2),
}


def inside(zone, x, z):
    if "circle" in zone:
        cx, cz, r = zone["circle"]
        return math.hypot(x - cx, z - cz) < r
    pts, hit = zone["poly"], False
    for (xi, zi), (xj, zj) in zip(pts, pts[-1:] + pts[:-1]):
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi) + xi:
            hit = not hit
    return hit


def land_kind(land, x, z):
    """Last matching zone wins. A wobble keeps zone edges from looking ruled."""
    wx = x + 7 * math.sin(z * .061 + 1.3) + 4 * math.sin(z * .17)
    wz = z + 7 * math.cos(x * .057 - .4) + 4 * math.cos(x * .15)
    kind = "plains"
    for zone in land["zones"]:
        if zone["kind"] == "pond":
            continue
        if inside(zone, wx, wz):
            kind = zone["kind"]
    # Homes grow inside the village circle: woods there thin to a grove.
    town = land["village"]
    if kind == "woods" and math.hypot(x - town["center"][0], z - town["center"][1]) < town["radius"]:
        kind = "grove"
    return kind


def generate():
    track = json.loads((ROOT / "chains/bramble.json").read_text())["track"]
    woods = json.loads((ROOT / "whisperwood.json").read_text())
    west, north, east, south = next(area["bounds"] for area in json.loads(
        (ROOT / "areas.json").read_text())["areas"] if area["id"] == "whisperwood")
    forest = woods["forest"]
    # Landmarks (land.json) keep a clearing; skipped sites never renumber others.
    land = json.loads((ROOT / "land.json").read_text())
    landmarks = [(*mark["at"], mark.get("clear", 0)) for mark in land["landmarks"]]
    ponds = [zone["circle"] for zone in land["zones"] if zone["kind"] == "pond"]
    paths = [path["points"] for path in land["paths"]]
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
            if any(math.hypot(x - px, z - pz) < r + 6 for px, pz, r in ponds):
                continue
            if any(near_road(x, z, path, 2.6) for path in paths):
                continue
            land_here = "woods" if max(abs(x), abs(z)) > 296 else land_kind(land, x, z)
            pine, boulder, stick, stone = KINDS[land_here]
            roll = rng.random()
            if roll < pine:
                kind = "pine"
            elif roll < pine + boulder:
                kind = "boulder"
            elif roll < pine + boulder + stick:
                kind = "fallen_stick"
            elif roll < pine + boulder + stick + stone:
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

