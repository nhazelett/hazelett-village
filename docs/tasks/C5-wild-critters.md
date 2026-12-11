# C3 fix-up, then C5: wild critters (v0.6.2)

You're working on Hazelett Village (Godot 4.6.1, GL Compatibility, host-authoritative co-op for up to 8 players). Read AGENTS.md first.

There are two parts. Finish Part 1 before starting Part 2.

## Part 1: get your C3 PR (#71) green and mergeable

1. Merge `main` into `codex/c3-health-stamina`. Main is now v0.5.8 (Claude's new fire, A23). Then merge the latest `claude/c1-movement` (#70) again: it gained `play_action(clip, seconds, blend, hold)`, `release_action()` and `has_clip(clip)`. Use `hold = true` for the Down clips instead of anything you built to keep the downed pose, if that's simpler.
2. Fix the CI failure on GitHub. The step "internet shim" (`run_session.gd -- --internet-shim=150`) timed out: `Timed out waiting for done from [2, 3, 4]`. It passes on main and on #70, so something in C3 causes it. Find the root cause. Likely suspects are an extra RPC or snapshot field that makes a client wait at 150 ms latency, or a client that never reports done while health or stamina is syncing. Don't raise the timeout to hide it, and don't skip the step.
3. Down clips: `move/Down3` ends crumpled forward, so getting up from it should use `move/GetUpFront`. `move/Down1` and `move/Down2` end on the back and use `move/GetUp`. Details are in `docs/milestones/C1-movement.md`, under "C3 clips".
4. Keep the version at v0.6.1. Push, and confirm every check on the PR is green.

## Part 2: C5 wild critters (new branch from your finished C3 branch, v0.6.2)

Nick wants players to practice fighting on safe critters in the home valley before anything dangerous. Claude is building the sword and shield (C4) and the critter models. You build the critters' brains, health and networking.

### Critters

| Critter | Behavior | Health | Notes |
| --- | --- | --- | --- |
| Hare | Wanders, freezes, then bolts when a player comes within 8 m. Never fights. | 10 | Fast, zigzags. |
| Deer (doe) | Grazes in small herds of 2 to 4. The whole herd flees from a player within 14 m, or when any of them is hit. | 40 | |
| Stag | Like the deer, but if hit it may turn and do one antler charge, then flee. | 70 | One per herd at most. |
| Boar (home valley) | Roams and roots around. **Only fights back when hit** (Nick's rule). Then it charges the attacker until it loses them or 20 s pass, then calms down. | 60 | Charge = heavy hit, tusk swipe = light hit. |
| Boar (Whisperwood) | Same boar, but **aggressive**: it charges any player within 12 m. | 80 | Add the flag now; Whisperwood itself comes later. |

### Rules Nick decided (don't change them)

- **At most 2 enemies attack one player at once.** Build an attack-token system: an enemy needs a token for its target before it can start an attack. Others circle or wait at a short distance. Put the max (2) in `feel.json`, because Nick may raise it to 3.
- **No damage numbers, ever.** Enemies show a small health bar above them only after they've been hit, then it fades.
- **Defeat is dramatic, not comedy.** A critter that dies falls over and stays a few seconds, then fades out. It drops loot through the existing drops system (`game/world/data/drops/`): hare gives hide scraps and meat, deer and stag give hide and meat, boar gives hide, meat and a tusk. Put the tables in data files.
- Hits on players go through your C3 `apply_hit(target_peer, amount, source_id, kind)`. A player in a dodge's safe window isn't hit.
- Every number goes in `feel.json` or a new `game/world/data/critters.json`. No tuning numbers in code.

### What to build

1. **Critter spawning.** Use the A18 `wilds.json` layer. Add spawn zones for the home valley. Spawn critters only out in the wilds, never in the village area or on homestead plots. Respawn slowly (a few minutes) so the valley never empties. Cap the total count so 8 players stay smooth.
2. **Host-authoritative brains.** A simple state machine per critter: idle, wander, graze, alert, flee, chase, attack, recover, dead. Make it cheap: tick far-away critters slowly, and sleep critters no player is near.
3. **Networking.** Clients see position, facing, state and the current one-shot (hit, attack, die), interpolated smoothly. All 8 players must see the same thing.
4. **Damage API for C4.** Host-side `damage_critter(critter_id, amount, attacker_peer, kind)`. It plays a flinch (or a stagger on heavy hits), triggers fleeing or fighting back by species, and handles death and loot. Write `critter_hit` and `critter_killed` events to the event log (the chronicle will use them).
5. **Dev testing.** Behind the C3 Testing tools: F10 damages the nearest critter within 4 m (light; every third press heavy), and F11 spawns a home boar 10 m ahead of you.
6. **Placeholder bodies.** Claude is making the real models. Until they exist, use simple low-poly placeholder shapes in the right size and color, built so a `.glb` can be dropped in later. Look for `game/art/meshy/animals/<species>.glb` and use it if present. Animation names Claude will provide: `Idle`, `Walk`, `Run`, `Attack`, `Hit`, `Die`. Fall back quietly to none.
7. **Lock-on hook.** Add critters that are chasing or attacking a player to group `hostile`, and every critter to group `critter`. Claude's C4 auto lock-on uses those groups.

### Testing

- GUT tests:
  - a hare flees from a nearby player;
  - a home boar ignores a player until hit, then chases and attacks;
  - a Whisperwood boar charges unprovoked;
  - a 3rd enemy can't attack a player who already has 2 attackers;
  - a critter hit during a player's dodge safe window does no damage to that player;
  - death drops loot and writes the event;
  - no critter ever spawns in the village area or on a plot.
- Add a 4-player network case: player 2 hits a boar, the boar chases player 2, and every client sees the same boar state.
- The internet shim and 8-player checks must still pass.
- Screenshots: a herd of deer grazing, a boar charging a player, a critter's health bar after a hit, and a fallen boar with its loot.
- Write `docs/milestones/C5-wild-critters.md`: what changed, the API (`damage_critter`, groups, attack tokens, data files) and the rules above.
- Set the version to v0.6.2 in `game/project.godot` and the README.

Open the PR against `main` when Part 2 is done. If #71 has merged by then, rebase isn't needed: just merge `main` into your branch.
