# C1: movement animation foundation (v0.6.0, Claude) - work in progress

First step of the combat and feel plan (Claude Doc "Combat and feel plan").

## What changed

- The player settler is now imported with the humanoid BoneMap
  (`game/characters/ual_humanoid.tres`), so its skeleton is `%GeneralSkeleton`
  like every Meshy villager, and clips can be shared both ways.
  The mesh path is `Model/Rig/GeneralSkeleton/SettlerMesh`.
- `game/characters/player_clips.res` (library `move`) is built by
  `tools/build_player_clips.py` from Meshy animation-library clips applied to
  Hazel's rig (rig task 01a25e0c-92fd-77ce-a4d8-7c2c03c9cd45). Root motion is
  removed: code moves the body.

| Clip | Meshy action id | Animation task |
| --- | --- | --- |
| move/Walk | 566 Walking 2 | 01a262ea-3abf-75db-90e0-308b0a247a3d |
| move/Jog | 14 Run 2 | 01a262ea-3f0a-7450-85a9-b05eab18bbd2 |
| move/Sprint | 509 Lean Forward Sprint | 01a262ea-42f1-723a-b7e1-940327c01b11 |
| move/SprintStop | 531 Sprint and Sudden Stop | 01a262ea-4671-769c-a4d4-945375a5ef34 |
| move/TurnLeft / TurnRight | 576 / 586 Idle Turn | 01a262ea-58a6-74aa-af44-5e235ea466af / 01a262ea-5a7d-71b6-a538-f9f4163c3fc8 |
| move/Sidestep | 157 Stand Dodge 1 | 01a262ea-4bb2-7393-b795-9d930bc80b1b |
| move/Roll | 159 Roll Dodge 1 | 01a262ea-5221-728c-9677-01a2798f08c5 |
| move/Breath | 31 Catching Breath | 01a262ea-5c56-776c-a2b9-96d15bfd1b00 |

  Also downloaded for later (C2): 237 Charged Axe Chop, 128 Heavy Hammer Swing,
  other dodge and roll variants (ids 156, 158, 160-164).
- `game/world/settler_visual.gd`: speed picks Walk / Jog / Sprint, each scaled
  to the ground it covers; turning on the spot plays a step turn;
  `play_action(clip, seconds)` plays a one-shot over locomotion.
- `game/world/player.gd`: dodges. `start_dodge(heading, roll)`,
  `is_dodge_safe()` for C3 damage, `in_combat` flag for C4 lock-on.
- `game/world/data/feel.json` + `game/world/feel.gd`: every dodge timing and
  distance in one tuning file.

## C3 clips (for Codex's health/stamina/respawn work)

Added to `move` on the same rig. All play through
`$Settler.play_action(clip, seconds, blend := 0.08, hold := false)`.
With `hold = true` the last frame stays (lying on the ground) until
`release_action()` or the next `play_action` (normally `move/GetUp`).
`play_action` on a missing clip does nothing; `has_clip(clip)` checks first.
Preview: `tests/network/hit_capture.tscn` (movie mode like move_capture).

| Clip | Meshy action id | Notes |
| --- | --- | --- |
| move/HitLight | 178 Hit Reaction | short flinch, ~0.6 s |
| move/HitHeavy | 171 Hit Reaction to Waist | doubled-over stagger, ~1.2 s |
| move/Down1 | 185 Shot and Slow Fall Backward | slow, heavy fall onto the back, ~2.4 s |
| move/Down2 | 190 Knock Down 1 | knocked off the feet backwards, ~2 s |
| move/Down3 | 188 Fall Dead from Abdominal Injury | crumple to the knees, then down, ~2.4 s |
| move/GetUp | 344 Stand Up 1 (trimmed to 6 s) | from lying on the back (after Down1/Down2), ~3 s |
| move/GetUpFront | 345 Stand Up 2 | from the crumpled pose (after Down3), ~2.4 s |

Rules (Nick): defeat is dramatic, never comedy. Hips travel is stripped, so
the body lies around the capsule; a small pop between the fall and the get-up
is known and will be tuned in C6.

## Rules (Nick, 2026-12-10)

- Space jumps. While `in_combat` (locked on, C4), Space dodges instead:
  sidestep, or roll with Shift held. C dodges anywhere (practice key).
- Default speed is a jog, Shift sprints, a slow push walks.
- Never put timings in code: add them to feel.json.

## Still to do in C1

- Tune clip speeds and dodge distances in the practice yard.
- Show other players' dodges (today they see a fast jog).
- Practice yard scene.

## Tests and pictures

- `tests/test_settler_visual.gd`: clips follow speed, dodges play over
  locomotion and hand back, feel.json has every dodge number.
- `tests/network/move_capture.tscn`: walk, jog, sprint, turn, sidestep, roll
  (`--write-movie <dir>/f.png --fixed-fps 30`).
