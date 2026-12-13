"""Four village processes share a migration, reload and replay the first sighting."""
import argparse
import json
from math import dist
from pathlib import Path
import subprocess
import time

from verify_smoke import catalog, gather_at_fire, observe, verify, wait_for, watch

MEMORY = "wonder-firefly_swarm"


def probe(family, **fields):
    return [r["extra"] for r in family.step("migration", **fields)]


def together(family, earliest, look=0, preview=False):
    # Allow the requested part of the performance to play before timing out.
    deadline = time.monotonic() + earliest + 15
    while True:
        states = probe(family, look=look)
        host = states[0]
        if not look or preview:
            assert all(v["cards"] == 0 for v in states), states
        if host["seconds"] >= earliest and all(
                v["players"] == len(states) and v["current"] and "point" in v
                and (v["visual"] >= 0) == preview
                and abs(v["seconds"] - host["seconds"]) < .75 for v in states):
            for v in states:
                assert v["error"] < .01 and dist(v["point"], host["point"]) < 4, states
            return host["seconds"]
        assert time.monotonic() < deadline, states
        time.sleep(.13)


def run(family):
    subprocess.run(family.base + ["res://tests/network/seed_mayor.tscn"],
                   check=True, env=family.env, timeout=40)
    family.round("arrival")
    family.start(2)
    family.start(3)
    catalog(family, [])
    probe(family, block=-1, look=0)
    gather_at_fire(family)
    probe(family, preview=2)
    time.sleep(.4)
    assert all(v["seconds"] < 0 for v in probe(family))
    assert probe(family, preview=1, look=2)[0]["change"] == 0
    together(family, 30, look=2, preview=True)
    catalog(family, [])
    print("Host preview shared across the village, no memory or clock advance.", flush=True)
    probe(family, block=0, age=17, look=0)
    together(family, 18)
    family.start(4)
    gather_at_fire(family)
    before = together(family, 29)
    assert before < 38, before
    together(family, before, look=2)
    first, = catalog(family, [MEMORY])
    assert first["title"] == "The Night the Valley Came Home" and first["recording"]
    wait_for(family, lambda v: all(r["catalog"] and not r["catalog"][0]["recording"] for r in v),
             timeout=80)
    complete, = catalog(family, [MEMORY])
    assert 29.8 <= complete["duration"] - complete["moment"] <= 30.1
    print("The fourth player joined mid-flight. Only the second player looked.", flush=True)
    family.stop()
    family.round("return")
    for seat in (2, 3, 4):
        family.start(seat)
    saved, = catalog(family, [MEMORY])
    assert saved == complete and saved["stamp"] == first["stamp"]
    gather_at_fire(family)
    probe(family, block=1, age=27, look=1)
    together(family, 30, look=1)
    assert catalog(family, [MEMORY]) == [saved]
    digests = {watch(family, seat, MEMORY)["digest"] for seat in (1, 2, 3)}
    observe(family, seat=4, viewer=MEMORY)
    views = wait_for(family, lambda v: v[3]["watching"])
    assert views[3]["received"]["actors"] == 4 and digests == {views[3]["received"]["digest"]}
    live = probe(family, moment=True)
    guest = live[3]
    assert guest["replay"] and guest["gone"] and guest["seek"] < .02, guest
    assert all("point" in v for v in live[:3])
    event = guest["event"]
    assert abs(event["t"] - guest["moment"]) < .03
    observe(family, seat=4, viewer="")
    together(family, 31, look=3)
    family.stop()
    log = next(family.profile.rglob("events.jsonl"))
    rows = [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()]
    seen, = (r for r in rows if r["verb"] == "wonder_witnessed")
    assert seen["actor"] == "local-2" and seen["target"] == "firefly_swarm"
    assert before <= event["migration_time"] < 43
    assert abs(seen["details"]["migration_time"] - event["migration_time"]) < .01
    for verb in ("memory_marked", "memory_saved"):
        assert [r["target"] for r in rows if r["verb"] == verb] == [MEMORY]
    print(f"PASS Fireflies: {event['migration_time']:.2f}s guest sighting, one saved memory, "
          "four matching recordings, accurate replay on seek and no duplicate.", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    verify(args, args.output.resolve(), run)
