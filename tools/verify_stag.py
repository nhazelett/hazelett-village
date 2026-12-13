"""Watch the Whisperwood stag from four village processes, then reopen its memory."""
import argparse
import json
from math import dist
from pathlib import Path
import subprocess
import time

from verify_smoke import catalog, gather_at_fire, observe, verify, wait_for, watch

MEMORY = "wonder-glowing_deer"
TITLE = "When the Forest Remembered Us"


def probe(family, **fields):
    return [r["extra"] for r in family.step("stag", **fields)]


def together(family, earliest, *, look=0, preview=False, bow=False, cards=None):
    """Check shared timing and actual model positions, including the late joiner."""
    deadline = time.monotonic() + 40
    while True:
        views = probe(family, look=look)
        host = views[0]
        if cards is not None:
            assert all(v["cards"] == cards for v in views), views
        if (host["seconds"] >= earliest
                and all(v["players"] == len(views) and v["current"] and "position" in v
                        and v["visit"]["preview"] == preview
                        and abs(v["seconds"] - host["seconds"]) < .75 for v in views)
                and (not bow or all(v["weight"] > .85 and v["crouched"] == [views[1]["peer"]]
                                    for v in views))):
            for guest in views[1:]:
                assert dist(guest["position"], host["position"]) < 1.5, views
                assert abs(guest["visit"]["at"] - host["visit"]["at"]) < .01, views
            return views
        assert host["seconds"] < 23 and time.monotonic() < deadline, views
        time.sleep(.15)


def encounter(family, block):
    # Only the second player is in the forest. Leave the others outside the
    # Hearth listening radius so we don't also earn a nighttime song.
    family.step("move", targets={"local-1": [-10, -3], "local-2": [-244, 46], "local-3": [10, -4]})
    probe(family, block=block, look=0, hold=0)
    if not block:
        together(family, 2, cards=0)
        family.start(4)
    waiting = together(family, 5, cards=1 if block else 0)
    assert all(v["visit"]["peer"] == waiting[1]["peer"] and v["visit"]["bow"] < 0
               for v in waiting), waiting
    # Just one guest turns and holds K. No synthetic witness or gesture RPC.
    probe(family, look=2, hold=2)
    views = together(family, 12.5, look=2, bow=True)
    visit = views[0]["visit"]
    assert 12.4 <= visit["bow"] < 17.1, views
    assert all(v["visit"]["approach"] and abs(v["visit"]["bow"] - visit["bow"]) < .01
               for v in views), views
    # Measure the moving rig itself, with terrain height removed.
    assert all(v["height"] < before["height"] - .12 for before, v in zip(waiting, views)), (waiting, views)
    together(family, 20, look=2)
    probe(family, hold=0)
    return visit


def run(family):
    subprocess.run(family.base + ["res://tests/network/seed_mayor.tscn"],
                   check=True, env=family.env, timeout=40)
    family.round("forest")
    family.start(2)
    family.start(3)
    catalog(family, [])
    probe(family, day=True)
    gather_at_fire(family)
    probe(family, preview=2)
    time.sleep(.5)
    assert all(v["seconds"] < 0 and "position" not in v for v in probe(family))
    preview = probe(family, preview=1)[0]
    assert preview["clock_change"] == 0, preview
    together(family, 2, preview=True, cards=0)
    probe(family, look=1, hold=1)
    together(family, 20, preview=True, look=1, cards=0)
    probe(family, hold=0)
    catalog(family, [])
    print("Only the host could preview at the Hearth. Guests saw it, clock and album intact.", flush=True)

    visit = encounter(family, 0)
    first, = catalog(family, [MEMORY])
    assert first["title"] == TITLE and first["recording"], first
    print(f"Four players saw the stag bow to seat 2 at {visit['bow']:.2f}s.", flush=True)
    wait_for(family, lambda v: all(s["catalog"] and not s["catalog"][0]["recording"] for s in v),
             timeout=90)
    complete, = catalog(family, [MEMORY])
    assert 29.8 <= complete["duration"] - complete["moment"] <= 30.1, complete
    family.stop()

    family.round("return")
    for seat in (2, 3, 4):
        family.start(seat)
    saved, = catalog(family, [MEMORY])
    assert saved == complete and saved["stamp"] == first["stamp"], saved
    encounter(family, 1)
    assert catalog(family, [MEMORY]) == [saved]
    probe(family, day=True)
    gather_at_fire(family)
    digests = {watch(family, seat, MEMORY)["digest"] for seat in (1, 2, 3)}
    observe(family, seat=4, viewer=MEMORY)
    views = wait_for(family, lambda v: v[3]["watching"])
    assert views[3]["received"]["actors"] == 4
    assert digests == {views[3]["received"]["digest"]}
    guest = probe(family, moment=True)[3]
    assert guest["gone"] and guest["replay"] and guest["error"] < .05, guest
    event = guest["event"]
    assert abs(event["t"] - guest["moment"]) < .03, event
    assert guest["kneeling"] and guest["replay_weight"] > .4, guest
    observe(family, seat=4, viewer="")
    family.stop()

    log = next(family.profile.rglob("events.jsonl"))
    rows = [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()]
    gestures = [(r["actor"], r["target"]) for r in rows if r["verb"] == "knelt"]
    assert gestures == [("local-2", "glowing_deer")] * 2, gestures
    sighting, = (r for r in rows if r["verb"] == "wonder_witnessed")
    assert sighting["actor"] == "local-2" and sighting["target"] == "glowing_deer", sighting
    assert abs(sighting["details"]["visit_time"] - event["visit_time"]) < .01, sighting
    assert abs(event["bow"] - visit["bow"]) < .01, event
    assert abs(event["visit_time"] - event["bow"] - 2) < .5, event
    for key in ("home", "axis"):
        assert dist(event[key], visit[key]) < .01, event
    for verb in ("memory_marked", "memory_saved"):
        assert [r["target"] for r in rows if r["verb"] == verb] == [MEMORY]
    print("PASS Whisperwood stag: one guest sighting, one saved memory through a second visit, "
          "matching four-player clip and bow restored by seeking.", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    verify(args, args.output.resolve(), run)
