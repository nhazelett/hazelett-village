# C1 feel lab (Claude)

Nick tunes how combat and movement feel himself, in game, without code.

## How Nick uses it

1. Settings > Testing > Unlock testing tools (once).
2. In game press **F7**. A panel opens on the right; you can keep moving
   (WASD, Shift, C to dodge) while it is open.
3. **Feel** page: sliders for movement speeds, leg (animation) speeds,
   sidestep and roll, stamina, getting hit, camera. Changed rows turn gold
   and get a ↺ to go back. "Hit me" buttons preview hits and falls (Knock me
   down works even with Can't be defeated on).
4. **Moves** page: for each action (idle, walk, jog, sprint, sidestep,
   roll, light hit, heavy hit, fall, two get-ups) flip through the animations
   with ◀ ▶; each pick plays on the character. "Watch" plays it again.
5. **Save** writes the changes to
   `%APPDATA%\Godot\app_userdata\Hazelett Village\feel_lab.json` (plus a
   dated copy in `feel_lab\`). They load again next launch on that PC only.
6. Nick tells Claude "feel lab saved". Claude reads the file (device folder
   access) and copies the values into `game/world/data/feel.json`, so
   everyone gets them.

## How it works

- `game/world/feel.gd`: `get_value` now layers the lab's overrides over
  feel.json. New: `number`, `clip(slot)`, `set_value`, `default_value`,
  `is_changed`, `changes`, `reset_all`, `save_overrides`, `reload_from`.
- `game/world/data/feel.json` new groups:
  - `move`: `jog_speed`, `sprint_speed` (were `Movement.WALK`/`RUN`, which
    stay as the shipped defaults), `walk_below`.
  - `anim_rate`: leg-speed multiplier per locomotion slot.
  - `clips`: slot -> clip. `fall` is `"random"` (picks from
    `health.down_clips`) or one clip. `health.front_falls` lists falls that
    end face-down, which stand up with `get_up_front`.
  - `camera`: `distance`, `shoulder`, `height`, `fov`.
- Code reads these instead of constants: `player.gd` (speeds, dodge and hit
  clips, `get_up_clip`), `settler_visual.gd` (locomotion clips, thresholds,
  leg speed), `orbit_camera.gd`, `combat_session.gd` (fall pick),
  `motion_state.gd` (host speed limit follows the faster sprint).
- `combat_session.testing_hit(kind)`: `""` cycles like F9, or `"light"`,
  `"heavy"`, `"down"`.
- `game/characters/player_clips.res` gained 19 alternates for the picker
  (IdleB, WalkB, JogB/C, SprintB, SidestepB-D, RollB-E, HitLightB, Down4-5,
  GetUpB/C) plus Chop and HammerSwing for C2. Built by
  `tools/build_player_clips.py` (Meshy action ids in the file names).
- UI: `game/ui/feel_lab.gd`, added by `session_ui.gd`. Buttons and sliders
  never take keyboard focus so Space/WASD keep driving the player.

## Rules for Codex

- New feel numbers go in feel.json **and**, if Nick should tune them, a row
  in `SECTIONS` in `feel_lab.gd` (test checks every row points at a number).
- Play animations through `Feel.clip("<slot>")`, not hard-coded names, so the
  picker can swap them. New slots go in `clips` and `SLOTS`.
- C4 adds: parry window, counter window, cancel-after, hit-stop, camera
  punch (Nick's target: Stellar Blade feel).

## Tests and pictures

- `tests/test_feel_lab.gd`.
- `tests/network/feel_lab_capture.tscn` (xvfb, writes feel-lab.png and
  feel-lab-moves.png to the folder after `--`).
