"""Run the live boar and loot checks with independently connected game copies."""
import argparse
import json
import math
import time
from pathlib import Path

from verify_mayor_family import Family


def await_state(family, critter, matches, timeout=12):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        states = [r["extra"] for r in family.step("critter_read", id=critter)]
        if all(matches(state) for state in states):
            return states
    raise AssertionError(f"Critter state never converged: {states}")


def verify(family):
    family.env["HV_FAMILY_CARD"] = "1"
    family.round("hunt")
    for slot in range(2, family.count + 1):
        family.start(slot)
    family.step("critters_enable")
    boar = family.step("critter_find", species="boar", zone="old-ridge")[0]["extra"]
    ident = boar["id"]
    await_state(family, ident, lambda s: s.get("health") == 80 and s["target"] == 0)
    # The boar grazes while the copies move; on a busy machine it can wander out
    # of reach before the key lands. Walk up to where it is now and try again.
    target = boar["approach"]
    for attempt in range(4):
        family.step("move", targets={"local-2": target})
        family.step("critter_key", actor=2)
        try:
            await_state(family, ident, lambda s: s.get("health") == 55, timeout=4)
            break
        except AssertionError:
            here = family.step("critter_read", id=ident)[0]["extra"]
            if here.get("health") != 80:
                raise
            x, z = here["at"]
            target = [x + 1.2, z]
    await_state(family, ident, lambda s: s.get("health") == 55 and s["state"] == "chase"
                and s["target"] == 2 and s["action"] == "Hit" and s["hostile"] and s["critter"])
    print(f"All {family.count} copies saw Player 2's hit and the boar chase Player 2.", flush=True)
    assert family.step("critter_hit", id=ident, actor=2, damage=100)[0]["extra"]["hit"]
    states = await_state(family, ident, lambda s: s.get("state") == "dead" and s["action"] == "Die"
                         and not s["hostile"] and len(s["loot"]) == 1)
    (loot_id, loot), = states[0]["loot"].items()
    assert {row["id"]: row["count"] for row in loot["items"]} == {"hide": 1, "meat": 2, "tusk": 1}
    assert all(s["loot"] == states[0]["loot"] for s in states)
    family.stop()

    family.round("restart")
    for slot in range(2, family.count + 1):
        family.start(slot)
    await_state(family, ident, lambda s: "species" not in s and set(s["loot"]) == {loot_id}
                and s["loot"][loot_id]["items"] == loot["items"]
                and math.dist(s["loot"][loot_id]["at"], loot["at"]) < 0.01)
    x, z = loot["at"]
    # Approach from another side if uneven terrain or a rock blocks the first route.
    for dx, dz in ((0, 0), (1.4, 0), (-1.4, 0), (0, 1.4), (0, -1.4)):
        family.step("move", targets={"local-2": [x + dx, z + dz]})
        result = family.step("critter_take", actor=2)[1]["extra"]
        if result["took"]:
            break
    assert result["took"], (loot_id, loot["at"], result)
    taken = await_state(family, ident, lambda s: not s["loot"])
    assert {row["id"]: row["count"] for row in taken[0]["carried"]} == {"hide": 1, "meat": 2, "tusk": 1}
    family.stop()
    history = next(family.profile.rglob("events.jsonl")).read_text(encoding="utf-8")
    events = [json.loads(line) for line in history.splitlines()]
    assert sum(e["verb"] == "critter_killed" and e["target"] == ident and e["actor"] == "local-2" for e in events) == 1
    assert sum(e["verb"] == "critter_loot_collected" and e["target"] == loot_id for e in events) == 1
    print(f"PASS {family.count} players: shared chase, hit and death, loot persisted through restart and collected once.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--players", type=int, choices=[4, 8], required=True)
    args = parser.parse_args()
    session = Family(args.godot, args.project.resolve(), args.output.resolve(), args.players)
    try:
        verify(session)
    finally:
        for process in session.procs:
            if process.poll() is None:
                process.kill()
            process.wait()
