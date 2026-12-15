"""Run with the Godot executable and a fresh output directory, after copying tests."""
import sys
import time
from pathlib import Path
from verify_mayor_family import Family


def check(session, expected):
    deadline = time.monotonic() + 25
    while time.monotonic() < deadline:
        seen = [r["extra"] for r in session.step("shapes")]
        if all(roster == expected for roster in seen):
            print(f"PASS {session.commands.name} {len(seen)} peers see {len(expected)} fitted rigs", flush=True)
            return
        time.sleep(.15)
    raise AssertionError((expected, seen))


def run(session):
    session.root.mkdir(parents=True)
    session.env["HV_FAMILY_CARD"] = "1"
    session.round("create")
    preview = session.step("fitting_room")[0]["extra"]
    print(preview, flush=True)
    assert preview == {"height": 172, "board": ""}  # The board arrives with the village.
    expected = {}
    for seat in range(1, 9):
        if seat > 1:
            session.start(seat)
        look = dict(height=155 + 5*seat, build=20*seat - 90, belly=seat*12,
                    shoulders=100 - 25*seat, frame=12*seat, face=seat%6, skin=seat,
                    eyes=seat%6, brows=seat%4, hair_color=seat-1, beard_color=8-seat,
                    hair=["parted","bare","hair_tousled","hair_bun","hair_braid","hair_wavy","hair_curls","hair_ponytail"][seat-1],
                    hat=["","hat_frontier","hat_beanie","hat_straw","hat_newsboy","hat_trapper","hat_bonnet",""][seat-1],
                    beard=["beard_full","beard_short","beard_handlebar","beard_muttonchops","","","",""][seat-1])
        session.step("edit_card", seat=seat, label=f"Camper {seat}", shade=seat,
                     look=dict(look, ignored="never replicate"))
        # One body per sex: build numbers are snapped to the fit, height is kept.
        fit = dict(build=-20, belly=0, shoulders=-31, frame=100) if look["frame"] >= 50 else dict(build=0, belly=0, shoulders=0, frame=0)
        expected[f"local-{seat}"] = dict(look, **fit)
        check(session, expected)
    session.stop()
    session.round("reload")
    for seat in range(2, 9):
        session.start(seat)
    check(session, expected)
    session.stop()


if __name__ == "__main__":
    family = Family(sys.argv[1], Path("game").resolve(), Path(sys.argv[2]).resolve(), 8)
    try:
        run(family)
    finally:
        for child in family.procs:
            if child.poll() is None:
                child.kill()
            child.wait()
