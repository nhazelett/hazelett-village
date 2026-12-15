"""Drive four real player cards, then reconnect a guest and restart the host."""
import json
from pathlib import Path
import sys
import time
from verify_mayor_family import Family


def roster(session, label, count=4):
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        rows = [r["extra"] for r in session.step("porch_roster")]
        if len(rows[0]) == count and all(r == rows[0] for r in rows):
            for seat in range(1, count+1):
                value = rows[0][f"local-{seat}"]
                assert value["height"] == [155,172,181,195][seat-1]
                assert value["body"] == "form_06" and value["head"] == 3
                assert value["hair"] == "swept" and value["outfit"] == "homespun_09"
            print("PASS", label, count, "peers agree on every skinned player", flush=True)
            return rows[0]
        time.sleep(.15)
    raise AssertionError(rows)


def run(session):
    session.env["HV_FAMILY_CARD"] = "1"
    session.round("create")
    for seat in range(2,5):
        session.start(seat)
    session.step("choose_porch")
    selected = roster(session,"creator")
    session.step("leave_fourth")
    assert session.procs.pop().wait(timeout=10) == 0
    roster(session,"guest away",3)
    session.start(4)
    assert roster(session,"rejoin") == selected
    session.stop()
    session.round("reload")
    for seat in range(2,5):
        session.start(seat)
    assert roster(session,"restart") == selected
    session.stop()
    print(json.dumps(selected,sort_keys=True))


if __name__ == "__main__":
    family = Family(sys.argv[1],Path("game").resolve(),Path(sys.argv[2]).resolve(),4)
    try:
        run(family)
    finally:
        for child in family.procs:
            if child.poll() is None:
                child.kill()
            child.wait()
