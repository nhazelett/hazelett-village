"""Check Whisperwood attacks on the host and three independently connected guests."""
import argparse
import json
import math
import time
from pathlib import Path

from verify_mayor_family import Family


def read_rosters(family):
    return [report["extra"] for report in family.step("foe_roster")]


def await_rosters(family, condition):
    deadline = time.monotonic() + 12
    while time.monotonic() < deadline:
        copies = read_rosters(family)
        if condition(copies):
            return copies
    raise AssertionError(f"Whisperwood state did not converge: {copies}")


def plays(rows, seat, attack, glow):
    expected = [[attack, phase, seat, color]
                for phase, color in (("windup", glow), ("active", glow), ("recover", ""))]
    return any(rows[i:i + len(expected)] == expected for i in range(len(rows)))


def verify(family):
    family.env["HV_FAMILY_CARD"] = "1"
    family.round("woodland")
    for seat in range(2, family.count + 1):
        family.start(seat)
    family.step("critters_enable")
    assert all(not row["foes"] for row in read_rosters(family))
    family.step("critter_key", actor=1, spawn=True)
    assert read_rosters(family)[0]["notice"].startswith("Find a clear spot")
    family.step("move", targets={"local-1": [-135, 134]})
    family.step("critter_key", actor=1, spawn=True)
    assert read_rosters(family)[0]["notice"] == "Spawned Home boar"
    family.step("critter_key", actor=1, spawn=True)
    copies = await_rosters(family, lambda rows: all(len(r["foes"]) == 3 for r in rows))
    pack = copies[0]["foes"]
    assert copies[0]["notice"] == "Spawned Thornling group"
    assert all(not row["notice"] for row in copies[1:])
    assert all(set(row["foes"]) == set(pack) for row in copies)
    for row in copies:
        for ident, foe in row["foes"].items():
            assert foe["species"] == "thornling" and foe["health"] == 35
            assert foe["hostile"] and foe["critter"]
            assert foe["variant"] == pack[ident]["variant"]
            assert foe["variant"].endswith(("thornling.glb", "thornling_dry.glb"))
    # Put the two fighters on opposite sides of the group so different foes can
    # approach them. Keep the host and other observers clear of the attack.
    ordered = sorted(pack, key=lambda ident: pack[ident]["at"][0])
    west, east = (pack[ident]["at"] for ident in (ordered[0], ordered[-1]))
    assert math.dist(west, east) > 3
    family.step("move", targets={"local-1": [0, 0], "local-2": [west[0] - 1, west[1]],
                                 "local-3": [east[0] + 1, east[1]]})
    family.step("critter_key", actor=2)

    def shared_fight(rows):
        for seat in (2, 3):
            if not any(all(plays(copy["foes"][ident]["phases"], seat, "thornling_lunge", "gold")
                           for copy in rows) for ident in pack):
                return False
        return any(all(plays(copy["foes"][ident]["phases"], seat, "thornling_spin", "red")
                       for copy in rows) for ident in pack for seat in (2, 3))

    fight = await_rosters(family, shared_fight)
    assert any(foe["health"] < 35 for foe in fight[0]["foes"].values())
    family.step("critter_key", actor=3)
    family.step("move", targets={f"local-{seat}": [0, 0] for seat in (1, 2, 3)})
    print(f"All {family.count} copies matched the same Thornling variants and gold/red attack phases "
          "as two guests fought the group.", flush=True)

    family.step("move", targets={"local-1": [-153, 89]})
    family.step("critter_key", actor=1, spawn=True)
    copies = await_rosters(family, lambda rows: all(
        sum(foe["species"] == "mossback" for foe in row["foes"].values()) == 1 for row in rows))
    assert copies[0]["notice"] == "Spawned Mossback"
    assert all(not row["notice"] for row in copies[1:])
    mossback = next(ident for ident, foe in copies[0]["foes"].items() if foe["species"] == "mossback")
    model = copies[0]["foes"][mossback]["variant"]
    assert model.endswith(("mossback.glb", "mossback_bare.glb"))
    assert all(row["foes"][mossback]["health"] == 140 and
               row["foes"][mossback]["variant"] == model for row in copies)
    family.step("move", targets={"local-1": [0, 0]})
    health = read_rosters(family)[0]["health"]
    assert all(0 < health[f"local-{seat}"] < 100 for seat in (2, 3)), health
    family.stop()

    family.round("reload")
    for seat in range(2, family.count + 1):
        family.start(seat)
    restored = await_rosters(family, lambda rows: all(not row["foes"] and row["health"] == health for row in rows))
    assert restored
    family.stop()
    events = [json.loads(line) for line in next(family.profile.rglob("events.jsonl"))
              .read_text(encoding="utf-8").splitlines()]
    attacks = [event for event in events if event["verb"] == "foe_attack"]
    hits = [event for event in attacks if event["details"]["result"] == "hit"]
    assert {"local-2", "local-3"} <= {event["target"] for event in hits}
    player_hits = {event["actor"] for event in events if event["verb"] == "critter_hit" and event["target"] in pack}
    assert {"local-2", "local-3"} <= player_hits
    assert any(event["verb"] == "world_loaded" for event in events)
    assert {"thornling_lunge", "thornling_spin"} <= {event["details"]["attack"] for event in attacks}
    assert all(event["actor"] in pack or event["actor"] == mossback for event in attacks)
    print("PASS W1: F11 cycle, two fighters, stable appearances, shared phases, "
          "attack history, and health after reload. Practice foes clear on reload.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    session = Family(args.godot, args.project.resolve(), args.output.resolve(), 4)
    try:
        verify(session)
    finally:
        for process in session.procs:
            if process.poll() is None:
                process.kill()
            process.wait()
