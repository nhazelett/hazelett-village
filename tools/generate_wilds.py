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



def near_road(x, z, track):
    for (ax, az), (bx, bz) in zip(track, track[1:]):
        dx, dz = bx - ax, bz - az
        t = max(0, min(1, ((x - ax)*dx + (z - az)*dz) / (dx*dx + dz*dz)))
        if math.hypot(x - ax - t*dx, z - az - t*dz) < 3:
            return True
    return False


def generate():
    track = json.loads((ROOT / "chains/bramble.json").read_text())["track"]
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
            else:
                continue
            rows.append(dict(id=f"wild-{kind.replace('_','-')}-{ix+39:02}-{iz+39:02}", kind=kind,
                             pos=[x, 0, z], yaw=round(rng.uniform(-math.pi, math.pi), 3),
                             scale=round(rng.uniform(.78, 1.21), 3), variant=rng.randrange(3)))
    return rows


def document():
    lines = [json.dumps(r, separators=(",", ":")) for r in generate()]
    critters = ROOT / "critters.json"
    zones = json.loads(critters.read_text(encoding="utf-8"))["zones"] if critters.exists() else []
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

