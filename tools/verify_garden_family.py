"""Exercise a guest-drawn fence, admission mid-build and a full process restart."""
import argparse
import math
from pathlib import Path
import time
from verify_mayor_family import Family


def settle(family, condition):
    deadline = time.monotonic() + 15
    while time.monotonic() < deadline:
        states = [r["extra"] for r in family.step("garden_state")]
        if all(state == states[0] for state in states) and condition(states[0]):
            return states[0]
        time.sleep(.1)
    raise AssertionError("Garden snapshots did not converge")


def run(family):
    family.root.mkdir(parents=True)
    family.round("draw")
    for seat in (2, 3):
        family.start(seat)
    family.step("garden_start")
    # Use the level eastern meadow for the exact transform round-trip.
    # The separate garden_build_run probe draws on both steepest banks.
    players = {f"local-{i}": [105 + i * .7, 5] for i in range(1, 5)}
    family.step("move", targets=players)
    family.step("garden_bed", seat=2, aim=[104, 0])
    state = settle(family, lambda s: len(s["pieces"]) == 1)
    for side in range(4):
        if side == 2:
            family.start(4)
            assert settle(family, lambda s: s == state) == state
            family.step("move", targets=players)
        family.step("garden_line", seat=(2, 3, 4, 1)[side], side=side)
        count = len(state["pieces"])
        state = settle(family, lambda s: len(s["pieces"]) > count)
        assert state["stage"] == 3
    family.step("garden_gate", seat=3, aim=[104, 0])
    final = settle(family, lambda s: s["stage"] == 3)
    assert len(final["pieces"]) == len(state["pieces"])
    assert final["stockpile"]["wood"] == state["stockpile"]["wood"] - 1
    assert sum(r["piece"] == "gate" for r in final["pieces"].values()) == 1
    marker = final["road"][0]
    family.step("move", targets={"local-4": [marker[0] - 2, marker[1] + 1]})
    family.step("road_lantern", seat=4, aim=[marker[0] - 1.25, marker[1]])
    final = settle(family, lambda state: state["lit"] == [0])
    lamp, = (r for r in final["pieces"].values() if r["piece"] == "hanging_lantern")
    assert lamp["builder"] == "local-4"
    assert math.isclose(lamp["pos"][0], marker[0] - .34, abs_tol=1e-5)
    assert math.isclose(lamp["pos"][2], marker[1] + .31, abs_tol=1e-5)
    family.stop()
    family.round("restart")
    for seat in (2, 3, 4):
        family.start(seat)
    # Godot serializes transforms with full precision. RPC float/vector
    # encodings can differ slightly across a JSON save boundary.
    restored = settle(family, lambda s: s["stage"] == 3)
    assert restored["lit"] == final["lit"] == [0]
    assert restored["stockpile"] == final["stockpile"]
    assert restored["pieces"].keys() == final["pieces"].keys()
    for key, part in restored["pieces"].items():
        previous = final["pieces"][key]
        assert part.keys() == previous.keys()
        for name, value in part.items():
            if name in ("pos", "up"):
                assert len(value) == len(previous[name])
                assert all(math.isclose(x, y, abs_tol=1e-12, rel_tol=0)
                           for x, y in zip(value, previous[name]))
            else:
                assert value == previous[name], (key, name, value, previous[name])
    family.stop()
    print("PASS 4 players: guest bed and fence runs, mid-build admission, gate refund, guest hanging lamp and mission credit after restart")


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
        for process in session.procs:
            if process.poll() is None:
                process.kill()
            process.wait()
