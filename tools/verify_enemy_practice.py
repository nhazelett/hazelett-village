"""Exercise the optional Whisperwood practice encounters on connected clients."""
import argparse
from pathlib import Path

from verify_critters import await_state
from verify_mayor_family import Family


def verify(family):
    family.env["HV_FAMILY_CARD"] = "1"
    family.round("practice")
    for slot in range(2, family.count + 1):
        family.start(slot)
    family.step("critters_enable")
    family.step("critter_key", actor=1, spawn=True, practice=True)
    assert all(not r["extra"]["ids"] for r in family.step("practice_list"))
    boar = family.step("critter_find", species="boar", zone="old-ridge")[0]["extra"]
    family.step("move", targets={"local-1": boar["approach"], "local-2": boar["approach"]})
    family.step("critter_key", actor=2, spawn=True, practice=True)
    assert all(not r["extra"]["ids"] for r in family.step("practice_list"))
    print("PASS village and client spawn restrictions", flush=True)
    for name in ("Oakshield", "Briarback"):
        family.step("critter_key", actor=1, spawn=True, practice=True)
        ids = family.step("practice_list")[0]["extra"]["ids"]
        ident, = [key for key in ids if name in key]
        await_state(family, ident, lambda s: s.get("look") == name and s["hostile"] and s["health"] == 35)
        print(f"PASS {name} visible on {family.count} copies", flush=True)
        if name == "Oakshield":
            assert family.step("critter_hit", id=ident, actor=2, damage=10)[0]["extra"]["hit"]
            await_state(family, ident, lambda s: s.get("health") == 25)
            assert family.step("critter_hit", id=ident, actor=2, damage=100)[0]["extra"]["hit"]
            await_state(family, ident, lambda s: s.get("state") == "dead" and not s["hostile"] and not s["loot"])
            print("PASS shared damage, death and no loot", flush=True)
    family.stop()
    family.round("restart")
    for slot in range(2, family.count + 1):
        family.start(slot)
    assert all(not r["extra"]["ids"] for r in family.step("practice_list"))
    family.stop()
    print("PASS no practice spawns after restart")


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
