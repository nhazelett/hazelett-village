"""Stand eight actual game processes on the removable stage, in an empty profile."""
import math
from pathlib import Path
import sys
import time

root = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(root / "tools"))
from verify_mayor_family import Family


def main():
    output = Path(sys.argv[1]).resolve()
    output.mkdir(parents=True, exist_ok=False)
    party = Family("godot", root / "game", output, 8)
    try:
        party.round("hill")
        for seat in range(2, 9):
            party.start(seat)
        fresh = party.step("inspect")
        assert all(not report["claims"] and not report["builds"] for report in fresh)
        # Move the group well away from the deck before it is added. No
        # player starts inside the slab, and late spawn poses cannot be
        # mistaken for small movements from their final position.
        party.step("move", targets={f"local-{i+1}": [-46 + (i%4)*1.5, 29 + 3*(i//4)] for i in range(8)})
        party.step("market_stage")
        for _ in range(12):
            reports = party.step("market_roster")
            if all(len(r["extra"]["positions"]) == 8 and r["extra"]["grounded"] for r in reports):
                break
            time.sleep(.35)
        for report in reports:
            roster = report["extra"]["positions"]
            assert report["extra"]["grounded"] and len(roster) == 8, report
            for i in range(8):
                target = [7*math.cos((i+.5)*math.pi/4), 3.4, 7*math.sin((i+.5)*math.pi/4)]
                assert math.dist(roster[f"local-{i+1}"], target) < .25, roster
        party.stop()
        print("PASS Raised Hearth: eight grounded players, eight matching peer views")
    finally:
        for process in party.procs:
            if process.poll() is None:
                process.kill()
            process.wait()


if __name__ == "__main__":
    main()
