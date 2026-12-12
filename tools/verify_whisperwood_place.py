"""Exercise the natural Whisperwood pack, entrance leash and save through four real peers."""
import argparse
import json
import math
import time
from pathlib import Path

from verify_mayor_family import Family


def rosters(family):
    return [report["extra"]["roster"] for report in family.step("woods_roster")]


def wait_for(family, condition):
    deadline = time.monotonic() + 12
    while time.monotonic() < deadline:
        copies = rosters(family)
        if condition(copies):
            return copies
    raise AssertionError(f"Whisperwood did not converge: {copies}")


def walk(family, seat, z, run=False):
    report = family.step("woods_walk", actor=seat, z=z, run=run)[seat - 1]["extra"]
    assert abs(report["z"] - z) < 0.8 and not report["down"], report


def verify(family):
    data = Path(__file__).resolve().parents[1] / "game/world/data"
    area = next(a for a in json.loads((data / "areas.json").read_text())["areas"] if a["id"] == "whisperwood")
    west, north, east, south = area["bounds"]
    gx, gz = json.loads((data / "whisperwood.json").read_text())["threshold"]
    assert gz == south and area["entrance"] == [gx, gz + 3]
    family.env["HV_FAMILY_CARD"] = "1"
    family.round("woodland")
    for seat in range(2, family.count + 1):
        family.start(seat)
    copies = wait_for(family, lambda rows: all(len(roster) == 11 for roster in rows))
    original = copies[0]
    assert all(set(copy) == set(original) for copy in copies)
    assert {row["species"] for row in original.values()} == {"thornling", "mossback", "whisperwood_boar"}
    assert all(west < row["at"][0] < east and north < row["at"][1] < south for row in original.values())
    pack = {ident for ident in original if ident.startswith("whisperwood-gate-")}
    assert len(pack) == 3
    family.step("critters_enable")
    family.step("move", targets={"local-2": [gx + 0.5, gz + 3], "local-3": [gx - 1.5, gz + 3]})
    assert all(copy[ident]["target"] == 0 for copy in rosters(family) for ident in pack)
    walk(family, 2, gz - 11)
    walk(family, 3, gz - 7)
    wait_for(family, lambda rows: any(all(copy[ident]["target"] == 2 for copy in rows) for ident in pack))
    for seat in (2, 3):
        assert family.step("woods_strike", actor=seat)[seat - 1]["extra"]["pressed"], seat

    def both_fought(rows):
        return any(all(ident in copy and copy[ident]["health"] < 35 for copy in rows) for ident in pack)

    engaged = wait_for(family, both_fought)
    pursued = {ident for ident in pack if ident in engaged[0] and engaged[0][ident]["target"] == 2}
    assert pursued, engaged[0]
    walk(family, 2, gz + 16, run=True)

    def returning(rows):
        return any(all(ident in copy and copy[ident]["state"] == "return" and copy[ident]["target"] == 0
                       for copy in rows) for ident in pursued)

    wait_for(family, returning)
    print("All four copies saw the same pack and a foe abandon the chase past the entrance leash.", flush=True)
    # Force a defeat on the host through the combat API after moving seat 3 back to the village.
    family.step("move", targets={"local-2": [gx, gz - 6], "local-3": [0, 0]})
    family.step("combat_loot")
    assert family.step("combat_damage", target=2, amount=100)[0]["extra"]["hit"]
    defeated = family.combat_until(lambda row: row.get("down") and len(row["bags"]) == 1)
    (bag_id, bag), = defeated[0]["bags"].items()
    assert math.dist([bag["at"][0], bag["at"][2]], area["entrance"]) < 0.05, bag
    family.step("combat_hold", actor=2, target=2, kind="respawn")
    family.combat_until(lambda row: row.get("down") is False and row["health"] == 100 and
                        math.hypot(row["position"][0], row["position"][2]) < 15)
    family.stop()

    snapshot = json.loads(next(family.profile.rglob("world.json")).read_text(encoding="utf-8"))
    survivors = {ident: row["health"] for ident, row in snapshot["critters"].items()
                 if ident in original and row["health"] > 0}
    assert len(survivors) >= 9
    family.round("reload")
    for seat in range(2, family.count + 1):
        family.start(seat)
    wait_for(family, lambda rows: all({ident: row["health"] for ident, row in copy.items()} == survivors
                                     for copy in rows))
    family.combat_until(lambda row: set(row["bags"]) == {bag_id} and row["health"] == 100)
    family.stop()
    history = next(family.profile.rglob("events.jsonl"))
    events = [json.loads(line) for line in history.read_text(encoding="utf-8").splitlines()]
    crossings = {seat: [] for seat in ("local-2", "local-3")}
    for event in events:
        if event["target"] == "whisperwood" and event["actor"] in crossings:
            crossings[event["actor"]].append(event["verb"])
    assert crossings == {"local-2": ["area_entered", "area_left", "area_entered", "area_left"],
                         "local-3": ["area_entered", "area_left"]}, crossings
    struck = {event["actor"] for event in events if event["verb"] == "critter_hit" and event["target"] in pack}
    assert {"local-2", "local-3"} <= struck, struck
    print("PASS W2: natural population, two guest fighters, shared leash/return, entrance satchel, "
          "Hearth respawn, one event per crossing, and four-peer reload.")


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
