"""Follow a sky whale crossing in four actual village processes."""
import argparse
import json
from math import dist
from pathlib import Path
import subprocess
import time

from verify_smoke import catalog, gather_at_fire, observe, verify, wait_for, watch

MEMORY = "wonder-sky_whales"


def probe(family, **fields):
    return [r["extra"] for r in family.step("whales", **fields)]


def crossing(family, earliest, look=0):
    deadline = time.monotonic() + 20
    while True:
        views = probe(family, look=look)
        host = views[0]
        if not look:
            assert all(v["cards"] == 0 for v in views), views
        if (host["seconds"] >= earliest
                and all(v["players"] == len(views) and v["current"] and "positions" in v
                        and abs(v["seconds"] - host["seconds"]) < .75 for v in views)):
            # Measure both visible models, not just each machine's clock.
            assert dist(*host["positions"]) > 1, views
            for guest in views[1:]:
                assert all(dist(a, b) < 15 for a, b in zip(host["positions"], guest["positions"])), views
            return host["seconds"]
        assert time.monotonic() < deadline, views
        time.sleep(.15)


def run(family):
    subprocess.run(family.base + ["res://tests/network/seed_mayor.tscn"],
                   check=True, env=family.env, timeout=40)
    family.round("crossing")
    family.start(2)
    family.start(3)
    catalog(family, [])
    probe(family, day=True, look=0)
    gather_at_fire(family)
    probe(family, preview=True)
    crossing(family, 29, look=2)
    catalog(family, [])
    print("Host test shortcut showed the pair to guests without using a first sighting.", flush=True)
    probe(family, start=True, look=0)
    crossing(family, 35)
    family.start(4)
    gather_at_fire(family)
    arrival = crossing(family, 35)
    before = crossing(family, arrival + 2)
    print(f"Late guest saw the same pair at {arrival:.2f}s. No memory while looking away.", flush=True)
    # Only the second seat turns to watch. No injected event or synthetic witness RPC.
    crossing(family, before, look=2)
    first, = catalog(family, [MEMORY])
    assert first["recording"], first
    wait_for(family, lambda v: all(s["catalog"] and not s["catalog"][0]["recording"] for s in v),
             timeout=90)
    complete, = catalog(family, [MEMORY])
    tail = complete["duration"] - complete["moment"]
    assert 29.8 <= tail <= 30.1, complete
    print(f"All four players received the complete {tail:.2f}s after the sighting.", flush=True)
    family.stop()

    family.round("return")
    for seat in (2, 3, 4):
        family.start(seat)
    saved, = catalog(family, [MEMORY])
    assert saved == complete and saved["stamp"] == first["stamp"], saved
    gather_at_fire(family)
    probe(family, start=True)
    crossing(family, 35, look=3)
    # A second pass must leave the first clip intact, including its original phase.
    assert catalog(family, [MEMORY]) == [saved]
    digests = {watch(family, seat, MEMORY)["digest"] for seat in (1, 2, 3)}
    observe(family, seat=4, viewer=MEMORY)
    views = wait_for(family, lambda v: v[3]["watching"])
    assert digests == {views[3]["received"]["digest"]}
    live = probe(family, moment=True)
    guest = live[3]
    assert guest["replay"] and guest["error"] < .05 and all("positions" in v for v in live[:3]), live
    event = guest["event"]
    assert event["target"] == "sky_whales" and abs(event["t"] - guest["moment"]) < .03, event
    observe(family, seat=4, viewer="")
    crossing(family, 35, look=3)
    family.stop()

    log = next(family.profile.rglob("events.jsonl"))
    rows = [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()]
    sighting, = (r for r in rows if r["verb"] == "wonder_witnessed")
    assert sighting["actor"] == "local-2" and sighting["target"] == "sky_whales", sighting
    phase = sighting["details"]["flight_time"]
    assert before <= phase < 90 and abs(event["flight_time"] - phase) < .01, event
    for verb in ("memory_marked", "memory_saved"):
        assert [r["target"] for r in rows if r["verb"] == verb] == [MEMORY]
    print(f"PASS sky whales: one guest sighting at {phase:.2f}s, no duplicate after restart, "
          "matching four-player clip and both replay poses restored.", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    verify(args, args.output.resolve(), run)
