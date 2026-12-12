"""Verify that card changes, color conflicts and first visits agree across real peers."""
import argparse
from pathlib import Path
import time
from verify_mayor_family import Family


def check(family, expected, first=True):
    deadline = time.monotonic() + 12
    while time.monotonic() < deadline:
        reports = [r["extra"] for r in family.step("cards")]
        if all(r["roster"] == expected and r["first"] == first for r in reports):
            return reports
        time.sleep(.1)
    raise AssertionError((expected, reports))


def run(family):
    family.root.mkdir(parents=True)
    family.env["HV_FAMILY_CARD"] = "1"
    family.round("first")
    roster = {"local-1": ["Camper 1", "cf674d"]}
    check(family, roster)
    family.start(2)
    roster["local-2"] = ["Camper 2", "5598cc"]
    assert "color is taken" in check(family, roster)[1]["note"]
    family.start(3)
    roster["local-3"] = ["Camper 3", "80ae71"]
    check(family, roster)
    family.step("edit_card", seat=2, label="Juniper", shade=5)
    roster["local-2"] = ["Juniper", "be81da"]
    check(family, roster)
    family.start(4)
    roster["local-4"] = ["Camper 4", "5598cc"]
    check(family, roster)
    family.stop()
    family.round("reload")
    for seat in (2, 3, 4):
        family.start(seat)
    check(family, roster, first=False)
    family.stop()
    print("PASS four peers: duplicate requests, next free color, late join after live edit, saved roster and one welcome per player")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    session = Family(args.godot, args.project.resolve(), args.output.resolve(), 4)
    try:
        run(session)
    finally:
        for child in session.procs:
            if child.poll() is None:
                child.kill()
            child.wait()

    # Reuse the same project and launcher, but give the eight-seat
    # appearance round its own profiles and host save.
    from verify_body_family import run as check_looks
    session = Family(args.godot, args.project.resolve(), args.output.resolve() / "looks", 8)
    try:
        check_looks(session)
    finally:
        for child in session.procs:
            if child.poll() is None:
                child.kill()
            child.wait()
