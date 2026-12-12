"""Exercise morning one through separately running host and guest game processes."""
import argparse
import json
import math
from itertools import combinations
import os
from pathlib import Path
import subprocess
import time


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


class Family:
    def __init__(self, engine, game, output, count):
        self.engine = engine
        self.game = game
        self.root = output
        self.count = count
        self.procs = []
        self.serial = 0
        self.profile = output / "profile"
        self.env = dict(os.environ, APPDATA=str(self.profile), XDG_DATA_HOME=str(self.profile))
        self.base = [engine, "--headless", "--audio-driver", "Dummy", "--max-fps", "40", "--path", str(game)]

    def start(self, seat):
        logfile = (self.commands / f"instance-{seat}.log").open("w", encoding="utf-8")
        env = dict(self.env, HV_FAMILY_COMMANDS=str(self.commands), HV_FAMILY_START=str(self.serial))
        args = ["res://tests/network/homestead_family.tscn", "--", "--autojoin",
                f"--instance={seat}", f"--session=family-{self.count}-{self.commands.name}"]
        with logfile:
            self.procs.append(subprocess.Popen(self.base + args, env=env, stdout=logfile, stderr=subprocess.STDOUT))

    def step(self, action, **fields):
        self.serial += 1
        prefix = f"{self.serial:03d}"
        for seat in range(1, len(self.procs) + 1):
            pending = self.commands / f"{prefix}-command-{seat}.tmp"
            pending.write_text(json.dumps(dict(action=action, **fields)), encoding="utf-8")
            pending.replace(pending.with_suffix(".json"))
        reports = [self.commands / f"{prefix}-{i}.json" for i in range(1, len(self.procs) + 1)]
        deadline = time.monotonic() + 45
        while not all(path.exists() for path in reports):
            if time.monotonic() > deadline or any(p.poll() is not None for p in self.procs):
                missing = [p.name for p in reports if not p.exists()]
                for log in sorted(self.commands.glob("instance-*.log")):
                    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
                    print(f"--- tail of {log.name} ---")
                    print("\n".join(lines[-25:]))
                raise RuntimeError(f"{self.commands.name} {action}: missing {missing}; see instance logs")
            time.sleep(.06)
        return [read(path) for path in reports]

    def round(self, label):
        self.commands = self.root / label
        self.commands.mkdir(parents=True)
        self.serial = 0
        self.start(1)
        self.step("inspect")  # Host is listening before the first guest starts.

    def stop(self):
        self.step("finish")
        (self.commands / "close-session").touch()
        for p in self.procs:
            assert p.wait(timeout=10) == 0
        self.procs.clear()
        for log in self.commands.glob("instance-*.log"):
            assert "ERROR:" not in log.read_text(encoding="utf-8", errors="replace"), log

    def combat_until(self, predicate, timeout=12):
        deadline = time.monotonic()+timeout
        while time.monotonic()<deadline:
            reports = [r["extra"] for r in self.step("combat_state")]
            # A peer that hasn't spawned the target body yet reports no
            # "down"/"position": that peer just hasn't converged.
            if all("down" in item and predicate(item) for item in reports):
                return reports
            time.sleep(.1)
        raise AssertionError(f"Combat did not converge: {reports}")

    def run(self):
        self.root.mkdir(parents=True)
        subprocess.run(self.base + ["res://tests/network/seed_mayor.tscn"],
                       check=True, env=self.env, timeout=40)
        self.round("morning")
        for seat in range(2, self.count):
            self.start(seat)
        reports = self.step("prompt")
        assert all(r["live"] and r["extra"]["handled"] for r in reports)
        assert all(r["extra"]["watching"] == (r["seat"] % 2 == 1) for r in reports)
        assert all(r["extra"]["skipped"] == (r["seat"] % 2 == 0) for r in reports)
        plots = self.step("inspect")[0]["extra"]["candidates"]
        ids = list(plots)
        assert len(ids) >= self.count
        race = {"local-2": plots[ids[0]], "local-3": plots[ids[0]]}
        self.step("move", targets=race)
        self.step("talk", targets={key: "flag-" + ids[0] for key in race})
        claims = self.step("wait_claims", count=1)[0]["claims"]
        assert len(claims) == 1
        winner = next(iter(claims))
        assert winner in race and claims[winner]["id"] == ids[0]
        assigned = {winner: ids[0]}
        for i in range(1, self.count):
            owner = f"local-{i}"
            if owner not in assigned:
                assigned[owner] = ids[len(assigned)]
        self.step("move", targets={k: plots[v] for k, v in assigned.items()})
        self.step("talk", targets={k: "flag-" + v for k, v in assigned.items()})
        self.step("wait_claims", count=self.count - 1)
        self.start(self.count)
        late = self.step("inspect")[-1]
        assert late["live"] and len(late["claims"]) == self.count - 1
        owner = f"local-{self.count}"
        # The late guest chooses open land independently of both deed rings.
        assigned[owner] = "home--62_-30"
        plots[assigned[owner]] = [-62, -30]
        self.step("move", targets={owner: plots[assigned[owner]]})
        self.step("talk", targets={owner: "flag-" + assigned[owner]})
        all_reports = self.step("wait_claims", count=self.count)
        claims = all_reports[0]["claims"]
        assert len({r["id"] for r in claims.values()}) == self.count
        assert all(r["claims"] == claims and r["level"] == 2 and r["points"] == 1 for r in all_reports)
        # Stand together on the unchanged production Hearth. The optional
        # walk scene separately checks the proposed raised deck.
        circle = {f"local-{i+1}": [7*math.cos(i*math.pi/4), 7*math.sin(i*math.pi/4)]
                  for i in range(self.count)}
        self.step("move", targets=circle)
        # The local pose changes before remote pose samples at a busy client.
        # Wait for replication, never resend the move or relax its tolerance.
        deadline = time.monotonic() + 6.0
        while True:
            gathered = self.step("hearth_check")
            views = [report["extra"]["circle"] for report in gathered]
            if all(set(view) == set(circle) and all(math.dist(view[key], p) < 1.5
                   for key, p in circle.items()) for view in views):
                break
            if time.monotonic() >= deadline:
                break
            time.sleep(.1)
        for report in gathered:
            observed = report["extra"]["circle"]
            assert set(observed) == set(circle)
            assert all(math.dist(observed[key], point)<1.5 for key, point in circle.items()), observed
            assert report["extra"]["blocked"]
        print(f"HEARTH {self.count} peers together, reserve active, free deed replicated")
        # Put owner and guest within reach of the same floor proposal.
        a = claims["local-1"]["rect"]
        center = [(a[0] + a[2]) / 2, (a[1] + a[3]) / 2]
        self.step("move", targets={"local-1": [center[0]-3, center[1]], "local-2": [center[0]+3, center[1]]})
        refused = self.step("build", actor="local-2", aim=center)
        assert "homestead" in refused[1]["extra"]["denied"], refused[1]["extra"]
        before = refused[0]["builds"]
        assert not self.step("build", actor="local-1", aim=center)[0]["extra"]["denied"]
        assert all(r["builds"] > before for r in self.step("inspect"))
        self.step("move", targets={"local-1": [-1.1, 4.3]})
        self.step("night")
        self.step("wait_dog")
        self.step("talk", targets={"local-1": "baxter"})
        assert all(r["dog"]["pet_pose"] == "PettedSitting" for r in self.step("wait_pet"))
        targets = self.step("forest_targets", wild=True, count=self.count)[0]["extra"]
        ids = {who: tree["id"] for who, tree in targets.items()}
        assert len(set(ids.values())) == self.count
        assert all(id.startswith("wild-pine-") for id in ids.values())
        self.step("move", targets={who: tree["position"] for who, tree in targets.items()})
        chopped = self.step("chop", ids=ids)
        positions = [r["extra"]["at"] for r in chopped]
        assert all(math.dist(r["extra"]["at"], targets[f"local-{r['seat']}"]["position"]) < 2.5
                   for r in chopped)
        span = max(math.dist(a, b) for a, b in combinations(positions, 2))
        assert min(math.hypot(*p) for p in positions) > 195 and span > 400
        print(f"{self.count} harvesters spanned {span:.1f} metres", flush=True)
        snapshots = [r["extra"] for r in self.step("forest_state")]
        assert all(s == snapshots[0] for s in snapshots)
        assert all("regrow_at" in snapshots[0]["sites"][id] for id in ids.values())
        self.step("move", targets={"local-2": [9, 7], "local-3": [10, 7]})
        self.step("watch_combat", target=2)
        assert self.step("combat_damage", target=2, amount=15, kind="light")[0]["extra"]["hit"]
        self.combat_until(lambda s: not s["down"] and s["health"]==85 and "move/HitLight" in s["clips"])
        assert self.step("combat_damage", target=2, amount=10)[0]["extra"]["hit"]
        self.combat_until(lambda s: not s["down"] and s["health"]==75 and "move/HitHeavy" in s["clips"])
        assert self.step("combat_damage", target=2, amount=100)[0]["extra"]["hit"]
        fallen = self.combat_until(lambda s: s["down"] and s["health"]==0 and not s["bags"]
                                   and s["fall"] in s["clips"] and s["action"]==s["fall"])
        assert len({s["fall"] for s in fallen})==1 and fallen[0]["fall"].startswith("move/Down")
        self.step("combat_hold", actor=3, target=2, kind="help")
        # A start request cannot complete the two-second hold immediately.
        holding = self.step("combat_state")
        assert all(r["extra"]["down"] for r in holding)
        assert holding[0]["extra"]["corrections"]==fallen[0]["corrections"]
        assert "Hold R to respawn" in holding[1]["extra"]["prompt"]
        assert "Hold E to help up" in holding[2]["extra"]["prompt"]
        get_up = "move/GetUpFront" if fallen[0]["fall"]=="move/Down3" else "move/GetUp"
        self.combat_until(lambda s: not s["down"] and s["health"]==50 and get_up in s["clips"])

        self.step("combat_loot")
        self.step("move", targets={"local-2": [-82, -76], "local-3": [-65, -76]})
        assert self.step("combat_damage", target=2, amount=100)[0]["extra"]["hit"]
        defeated = self.combat_until(lambda s: s["down"] and len(s["bags"])==1)
        stash = defeated[0]["bags"]
        bag, = stash
        assert stash[bag]["owner"]=="local-2" and stash[bag]["at"][::2]==[-65, -76]
        assert [r["id"] for r in defeated[0]["carried"]]==["axe"]
        self.step("combat_bag", actor=3, id=bag)
        time.sleep(.35)
        assert all(r["extra"]["bags"]==stash for r in self.step("combat_state"))
        self.stop()
        self.round("restart")
        for seat in range(2, self.count + 1):
            self.start(seat)
        for r in self.step("inspect"):
            assert r["claims"] == claims and not r["live"] and r["level"] == 2 and r["points"] == 1
        self.combat_until(lambda s: s["down"] and s["health"]==0 and s["bags"]==stash)
        self.step("combat_hold", actor=2, target=2, kind="respawn")
        alive = self.combat_until(lambda s: not s["down"] and s["health"]==100 and math.hypot(*s["position"][::2])<5.0)
        assert all(s["bags"]==stash for s in alive)
        self.step("move", targets={"local-2": [-65, -76]})
        self.step("combat_bag", actor=2, id=bag)
        carried = self.combat_until(lambda s: not s["bags"])[0]["carried"]
        assert {r["id"]: r["count"] for r in carried}=={"axe": 1, "wood": 2}
        recovered = self.step("forest_state")
        assert all(r["extra"] == snapshots[0] for r in recovered)
        self.stop()
        events = next(self.profile.rglob("events.jsonl")).read_text(encoding="utf-8").splitlines()
        rows = [json.loads(line) for line in events]
        assert sum(r.get("target") == "mayor_welcome" and r["verb"] == "scene_played" for r in rows) == 1
        assert {r["target"] for r in rows if r["verb"] == "tree_felled"} == set(ids.values())
        claim_rows = [r for r in rows if r["verb"] == "homestead_claimed"]
        assert {r["actor"]: r["target"] for r in claim_rows} == assigned and len(claim_rows) == self.count
        assert all(r["details"]["sector"] > 0 for r in claim_rows)
        assert sum(r["verb"] == "dog_petted" for r in rows) == 1
        assert sum(r["verb"]=="player_downed" and r["target"]=="local-2" for r in rows)==2
        assert sum(r["verb"]=="player_helped_up" and r["actor"]=="local-3" and r["target"]=="local-2" for r in rows)==1
        assert sum(r["verb"]=="player_respawned" and r["actor"]=="local-2" for r in rows)==1
        print(f"PASS {self.count} players: shared speech, personal watch/skip, raced flag, late join, "
              "owner-only build, Baxter rest/pet, persisted claims and Hearth, one welcome, spread-out harvest, "
              "flinch and recovery animations on every peer, help and respawn prompts, owner satchel after reload", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path("game"))
    parser.add_argument("--output", type=Path, required=True, help="new directory for each run")
    parser.add_argument("--players", type=int, choices=[4, 8], required=True)
    options = parser.parse_args()
    family = Family(options.godot, options.project.resolve(), options.output.resolve(), options.players)
    try:
        family.run()
    finally:
        for p in family.procs:
            if p.poll() is None:
                p.kill()
            p.wait()


if __name__ == "__main__":
    main()
