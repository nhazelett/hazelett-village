"""Red box race with independently connected game copies: one box, two players
grab at the same moment, exactly one keeps it, everyone sees it go and hears who."""
import argparse
import json
import time
from pathlib import Path

from verify_mayor_family import Family


def read(family):
    return [row["extra"] for row in family.step("red_box_read")]


def verify(family):
    family.env["HV_FAMILY_CARD"] = "1"
    family.round("red-box")
    for slot in range(2, family.count + 1):
        family.start(slot)
    family.step("critters_enable")  # testing tools on: the feel lab's Drop a red box
    family.step("red_box_drop", actor=2)
    deadline = time.monotonic() + 8
    while True:
        rows = read(family)
        if all(len(r["boxes"]) == 1 for r in rows):
            break
        assert time.monotonic() < deadline, f"Every copy should see the one box: {rows}"
    box_id, box = next(iter(rows[0]["boxes"].items()))
    x, _, z = box["at"]
    # Both racers stand right at the box before either presses E.
    for attempt in range(6):
        family.step("move", targets={"local-2": [x + 0.6, z], "local-3": [x - 0.6, z + 0.3 * attempt]})
        rows = read(family)
        if rows[1]["near"] and rows[2]["near"]:
            break
    assert rows[1]["near"] and rows[2]["near"], rows
    family.step("red_box_take", actors=[2, 3])
    deadline = time.monotonic() + 8
    while True:
        rows = read(family)
        if all(not r["boxes"] for r in rows) and all(r["seen"] for r in rows):
            break
        assert time.monotonic() < deadline, f"The box should vanish everywhere: {rows}"
    held = rows[0]["held"]
    assert sum(held.values()) == 1, held
    finder = next(k for k, v in held.items() if v == 1)
    assert finder in ("local-2", "local-3"), held
    mine = [i + 1 for i, r in enumerate(rows) if r["seen"][-1]["mine"]]
    assert len(mine) == 1 and f"local-{mine[0]}" == finder, (mine, finder, rows)
    names = {r["seen"][-1]["finder"] for r in rows}
    assert len(names) == 1, names
    family.stop()
    history = next(family.profile.rglob("events.jsonl")).read_text(encoding="utf-8")
    events = [json.loads(line) for line in history.splitlines()]
    assert sum(e["verb"] == "red_box_found" and e["target"] == box_id for e in events) == 1
    print(f"PASS {family.count} players: one red box, two grabs, {finder} kept it, every copy saw it go.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--players", type=int, choices=[4, 8], default=4)
    args = parser.parse_args()
    session = Family(args.godot, args.project.resolve(), args.output.resolve(), args.players)
    try:
        verify(session)
    finally:
        for process in session.procs:
            if process.poll() is None:
                process.kill()
            process.wait()
