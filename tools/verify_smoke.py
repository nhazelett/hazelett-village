"""Verify one shared Hearth duet across four processes and a host restart."""
import argparse
import json
from pathlib import Path
import subprocess
import time

from verify_mayor_family import Family


def observe(family, **fields):
    return [report["extra"] for report in family.step("smoke", **fields)]


def wait_for(family, predicate, timeout=12):
    deadline = time.monotonic() + timeout
    while True:
        views = observe(family)
        if predicate(views):
            return views
        if time.monotonic() >= deadline:
            raise AssertionError(f"Smoke memories did not converge: {views}")
        time.sleep(.50 if timeout > 12 else .10)


def catalog(family, expected):
    def ready(views):
        host = views[0]["catalog"]
        return (sorted(row["id"] for row in host) == sorted(expected)
                and all(v["players"] == len(views) and v["catalog"] == host for v in views))
    return wait_for(family, ready)[0]["catalog"]


def gather_at_fire(family):
    spots = [[0, -3.3], [-2.8, 2], [2.6, 2], [1.3, 3.5]]
    family.step("move", targets={f"local-{i+1}": spots[i] for i in range(len(family.procs))})
    wait_for(family, lambda v: max(v[0]["distances"].values()) < 4.5)


def watch(family, seat, clip_id):
    before = observe(family)[0]["world"]
    observe(family, seat=seat, watch=clip_id)
    views = wait_for(family, lambda v: v[seat-1]["received"].get("id") == clip_id)
    result = views[seat-1]["received"]
    assert views[0]["world"] == before, (before, views[0]["world"])
    assert result["actors"] >= 3 and result["frames"] > 1, result
    if clip_id == "hearth-song":
        assert result["moments"] == ["two_old_friends"], result
    return result


def ordinary_mission(family):
    family.root.mkdir(parents=True)
    family.round("fire")
    # Accept Bramble's ten-log request before the other two woodcutters arrive.
    x, z = observe(family)[0]["bramble"]
    family.step("move", targets={"local-1": [x, z+1.1]})
    family.step("talk", targets={"local-1": "bramble"})
    wait_for(family, lambda v: v[0]["world"]["stage"] == 0)
    family.start(2)
    family.start(3)
    catalog(family, [])
    trees = family.step("forest_targets", wild=False, count=3)[0]["extra"]
    family.step("move", targets={who: tree["position"] for who, tree in trees.items()})
    family.step("chop", ids={who: tree["id"] for who, tree in trees.items()})
    family.step("move", targets={"local-1": [x, z+1.1]})
    family.step("talk", targets={"local-1": "bramble"})
    wait_for(family, lambda v: "bright_fire" in v[0]["world"]["flags"])
    catalog(family, [])
    family.stop()
    log = next(family.profile.rglob("events.jsonl"))
    events = [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()]
    assert sum(e["verb"] == "mission_completed" and e["target"] == "embers" for e in events) == 1
    assert not any(e["verb"] == "memory_marked" for e in events)
    print("Ordinary wood gathering completed without creating a memory", flush=True)


def run(family):
    subprocess.run(family.base + ["res://tests/network/seed_mayor.tscn"],
                   check=True, env=family.env, timeout=40)
    family.round("band")
    family.start(2)
    family.start(3)
    catalog(family, [])
    for seat, name, height in [(1, "Rowan", 190), (2, "Moss", 163), (3, "Juniper", 178)]:
        family.step("edit_card", seat=seat, label=name, shade=seat, look={"height": height})
    # During the welcome the band plays, but it is still daytime.
    gather_at_fire(family)
    day = observe(family)[0]
    assert not day["night"] and day["song"] == "two_old_friends", day
    wait_for(family, lambda v: v[0]["clock"] >= day["clock"] + 9, timeout=30)
    catalog(family, [])

    # Stage the play clock once. One person listening is not a family night.
    family.step("move", targets={"local-2": [-9, -3], "local-3": [8, -4]})
    observe(family, next_duet=True)
    solo = wait_for(family, lambda v: v[0]["night"] and v[0]["song"] == "two_old_friends")[0]
    assert sum(d < 4.5 for d in solo["distances"].values()) == 1, solo
    observe(family, seat=2, watch="hearth-song")
    denied = wait_for(family, lambda v: v[1]["message"])
    assert "Hearth" in denied[1]["message"] and not denied[1]["received"], denied[1]
    wait_for(family, lambda v: v[0]["clock"] >= solo["clock"] + 9, timeout=30)
    catalog(family, [])

    # Let the production clock actually run for the full shared listening time.
    approach = observe(family)[0]["clock"]
    gather_at_fire(family)
    state = wait_for(family, lambda v: v[0]["catalog"], timeout=30)[0]
    assert state["clock"] - approach >= 8, state
    assert state["night"] and state["song"] == "two_old_friends", state
    catalog(family, ["hearth-song"])
    print(f"Family duet captured at {state['offset']:.2f}s. No daytime or solo capture.", flush=True)
    wait_for(family, lambda v: all(guest["fireflies"] for guest in v))
    # A player who clicks Keep on hearing the cue must not get a duplicate.
    observe(family, seat=2)
    wait_for(family, lambda v: "still gathering" in v[1]["message"])
    ids = ["hearth-song"]
    rows = catalog(family, ids)
    assert any(row["recording"] for row in rows), rows
    partial = watch(family, 3, "hearth-song")
    assert partial["moved"] > 5, partial
    assert sorted(partial["names"]) == ["Juniper", "Moss", "Rowan"], partial
    assert sorted(partial["heights"]) == [163, 178, 190], partial
    observe(family, seat=2, pin="hearth-song")
    assert not any(c["favorite"] for c in catalog(family, ids))
    observe(family, seat=1, pin="hearth-song")
    wait_for(family, lambda views: all(v["catalog"][0]["favorite"] for v in views))
    family.start(4)
    rows = catalog(family, ids)
    assert rows[0]["id"] == "hearth-song" and rows[0]["favorite"], rows
    family.step("edit_card", seat=4, label="Ash", shade=4, look={"height": 186})
    gather_at_fire(family)
    watch(family, 4, "hearth-song")
    # Stop before the duet post-roll expires. The host must finalize it.
    assert any(row["recording"] for row in catalog(family, ids))
    family.stop()

    family.round("return")
    for seat in (2, 3, 4):
        family.start(seat)
    rows = catalog(family, ids)
    assert all(not row["recording"] for row in rows), rows
    assert rows[0]["id"] == "hearth-song" and rows[0]["favorite"], rows
    gather_at_fire(family)
    assert observe(family)[0]["world"] == state["world"]
    memories = [watch(family, 1, "hearth-song")]
    memories.extend(watch(family, seat, "hearth-song") for seat in (2, 3, 4))
    assert len({m["digest"] for m in memories}) == 1, memories
    assert memories[0]["frames"] > partial["frames"]

    # Exercise a complete minute through the production host clock, including a
    # second group near the fire, a deliberate save and a simultaneous Keep.
    start = observe(family)[0]["clock"]
    family.step("move", targets={"local-1": [-2.1, -3.1], "local-2": [-.72, -2.8],
                                 "local-3": [.72, -2.9], "local-4": [2.1, -3.1]})
    wait_for(family, lambda v: v[0]["clock"] >= start + 30, timeout=90)
    observe(family, seat=4)
    ids.append("manual-1")
    catalog(family, ids)
    observe(family, seat=3)
    wait_for(family, lambda v: "still gathering" in v[2]["message"])
    wait_for(family, lambda v: not any(c["recording"] for c in v[0]["catalog"]), timeout=90)
    rows = catalog(family, ids)
    full = next(c for c in rows if c["id"] == "manual-1")
    assert 29.8 <= full["moment"] <= 30.01 and 59.8 <= full["duration"] <= 60.01, full
    # Open the actual viewer in a guest process while everyone else plays.
    observe(family, seat=4, viewer="manual-1")
    views = wait_for(family, lambda v: v[3]["watching"])
    assert all(v["cast_visible"] and v["controls"] and not v["watching"] for v in views[:3]), views
    assert not views[3]["cast_visible"] and not views[3]["controls"], views[3]
    family.step("edit_card", seat=2, label="Fern", shade=2, look={"height": 173})
    views = wait_for(family, lambda v: "Fern" in v[3].get("live_names", []))
    assert "Fern" not in views[3]["saved_names"], views[3]
    complete = views[3]["received"]
    views = observe(family, seat=4, viewer="")
    assert all(v["cast_visible"] and v["controls"] and not v["watching"] for v in views), views
    assert complete["actors"] == 4 and complete["frames"] >= 1150, complete
    print(f"Full length clip {full['duration']:.2f}s, {complete['frames']} frames, four players", flush=True)
    family.stop()
    log = next(family.profile.rglob("events.jsonl"))
    events = [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()]
    assert not any(e["verb"] == "mission_completed" for e in events)
    song, = (e for e in events if e["verb"] == "hearth_song")
    assert song["target"] == "two_old_friends" and song["details"]["listeners"] == 3, song
    assert song["details"]["seconds"] >= 8 and song["details"]["night_left"] > 0, song
    for verb in ("memory_marked", "memory_saved"):
        assert sorted(e["target"] for e in events if e["verb"] == verb) == ids
    assert sum(e["verb"] == "memory_opened" for e in events) == 7
    assert sum(e["verb"] == "memory_favorite" for e in events) == 1
    print("PASS Smoke Memories: guest capture, late join, interrupted tail, identical four-player "
          "playback data and no repeated mission or rewards", flush=True)


def verify(args, folder, scenario):
    group = Family(args.godot, args.project.resolve(), folder, 4)
    try:
        scenario(group)
    finally:
        for proc in group.procs:
            if proc.poll() is None:
                proc.kill()
            proc.wait()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    verify(args, args.output.resolve() / "ordinary", ordinary_mission)
    verify(args, args.output.resolve(), run)
