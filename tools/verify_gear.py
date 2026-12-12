"""Exercise the rack across real ENet processes with the Family test driver."""
import argparse
from pathlib import Path
import time

from verify_mayor_family import Family


def check(family, expected, resend=None):
    deadline = time.monotonic() + 15
    while True:
        if resend:
            # Slow runners may still be walking to the rack: ask again.
            family.step("gear_pick", choices=resend)
        views = [r["extra"] for r in family.step("gear_state")]
        if all(view == expected for view in views):
            print(f"{len(views)} matching views: {expected}", flush=True)
            return
        if time.monotonic() > deadline:
            raise AssertionError((expected, views))
        time.sleep(.15)


def run(family):
    family.root.mkdir(parents=True)
    choices = {"1": {"kind": "sword", "pick": {"whole": 5}},
               "2": {"kind": "hammer"},
               "3": {"kind": "sword", "pick": {"whole": 100}}}
    expected = {"local-" + seat: [row["kind"], row.get("pick", {"whole": 1})]
                for seat, row in choices.items()}
    family.round("rack")
    family.start(2)
    family.start(3)
    check(family, {key: ["sword", {"whole": 1}] for key in expected})
    family.step("move", targets={"local-1": [72.6, 10.4], "local-2": [73.9, 11.8],
                                 "local-3": [75.4, 10.4]})
    family.step("gear_pick", choices=choices)
    check(family, expected, resend=choices)
    family.step("gear_hits")
    deadline = time.monotonic() + 5
    while True:
        progress = family.step("gear_progress")[1]["extra"]
        if progress["hits"] == {"hammer": 10, "sword": 0}:
            assert progress["toast"] == "Hammer mastery 2", progress
            print("Guest received Hammer mastery 2", flush=True)
            break
        assert time.monotonic() < deadline, progress
        time.sleep(.1)
    family.step("move", targets={"local-2": [94, 2]})
    family.step("gear_pick", choices={"2": choices["1"]})
    time.sleep(.5)
    check(family, expected)
    family.start(4)
    expected["local-4"] = ["sword", {"whole": 1}]
    check(family, expected)
    family.stop()
    family.round("reload")
    for seat in range(2, 5):
        family.start(seat)
    check(family, expected)
    assert family.step("gear_progress")[1]["extra"]["hits"] == {"hammer": 10, "sword": 0}
    print("Guest mastery survived reload", flush=True)
    family.stop()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    group = Family(args.godot, args.project.resolve(), args.output.resolve(), 4)
    try:
        run(group)
    finally:
        for proc in group.procs:
            if proc.poll() is None:
                proc.kill()
            proc.wait()
