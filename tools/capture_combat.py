"""Capture the C3 HUD from two actual game copies in a disposable local world."""
import argparse
from pathlib import Path
import time

from verify_mayor_family import Family


def capture(family):
    photos = family.root / "shots"
    photos.mkdir(parents=True)
    family.env.update(HV_C3_CAPTURES=str(photos), HV_FAMILY_CARD="1")
    family.base.remove("--headless")
    family.base.extend(["--rendering-method", "gl_compatibility", "--resolution", "1280x720"])
    family.round("capture")
    family.start(2)
    family.step("inspect")
    family.step("move", targets={"local-1": [5.0, 4.8], "local-2": [6.9, 4.9]})

    def photo(seat, name):
        result = family.step("combat_photo", actor=seat, file=name)[seat - 1]["extra"]
        assert result["saved"], result
        return result

    family.step("combat_f9", actor=1, count=1)
    assert family.step("combat_state", target=1)[0]["extra"]["health"] == 100
    full = photo(1, "hud-full")
    assert full["health_visible"] == full["stamina_visible"] == 0
    testing = family.step("combat_testing", unlock=True, protected=True)[0]["extra"]
    assert all(testing.values()), testing
    family.step("combat_f9", actor=1, count=1)
    assert family.step("combat_state", target=1)[0]["extra"]["health"] == 75
    assert photo(1, "hud-hurt")["health_visible"] > 0.9
    family.step("combat_spend", cost="blocked_hit", count=15)
    assert photo(1, "hud-low-stamina")["stamina_visible"] > 0.9
    family.step("combat_f9", actor=1, count=3)
    assert family.step("combat_state", target=1)[0]["extra"]["health"] == 1
    assert family.step("combat_damage", target=2, amount=100)[0]["extra"]["hit"]
    family.combat_until(lambda state: state["down"] and state["health"] == 0)
    assert family.step("combat_camera", actor=2)[1]["extra"]["moved"]
    time.sleep(2.6)
    assert "Hold E to help up" in photo(1, "friend-help")["prompt"]
    assert "Hold R to respawn" in photo(2, "respawn")["prompt"]
    family.stop()
    print("C3 captures passed. F9 unlock, host protection, five HUD/prompt shots.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    session = Family(args.godot, args.project.resolve(), args.output.resolve(), 2)
    try:
        capture(session)
    finally:
        for player in session.procs:
            if player.poll() is None:
                player.kill()
            player.wait()
