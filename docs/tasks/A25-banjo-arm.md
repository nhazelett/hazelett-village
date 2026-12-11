# A25 Fix Bramble's banjo arms (Astra's turn)

**Owner:** Codex (GPT-6.3 Astra). **Reviewer:** Claude, then Nick.
**Branch:** `codex/a25-banjo-arm`, started from `origin/claude/no-clipping`
(PR #82, which holds the current band code). Open a draft PR against `main`.
Don't change the version (Claude stamps it at merge).

## Why you
Claude has had three rounds at this, and Nick still says Bramble's right arm
looks wrong. Nick wants to see how you'd solve it. You may change the approach
completely (see "You can propose another way" below).

## What Nick wants (from his reference photo of a seated banjo player)
- Bramble sits on the log bench with the banjo **resting on his lap**. The drum
  sits on his right thigh, its face toward the audience, tilted up slightly.
- The **neck angles up to his left**, about 25-30 degrees above horizontal.
- **Left hand on the neck**, fairly high toward the headstock, with the fingers
  wrapped over the fingerboard (real finger bones exist now).
- **Right forearm drapes OVER THE TOP of the drum rim**, and the picking hand
  sits over the strings between the bridge and the neck. Nick's words: "his
  right arm should be going over the top of the banjo." Today the arm still
  looks wrong to him.
- Crossed legs would be nice but aren't required.
- Nothing passes through anything: not the arm through the body, not the arm
  or hand through the banjo, not the banjo through the legs or belly.
- The instrument and the hands move together, like a solid object being held.

## Where the code is
- `game/world/evening/musician.gd`:
  - `_play_place()` puts the banjo on the body each frame (`_held()` builds
    its axes; `_body()` is the drum centre in banjo units);
  - `_reach()` / `_bend()` / `_orient_hand()` are the two-bone arm IK;
  - `PICK` and `_left_grip` are the hand targets in banjo units;
  - `_relax_fingers()` sets the finger curl;
  - after the reaches, `model.guard.swivel_clear()` rolls the elbows out of
    the body with the hands pinned.
- `game/characters/body_guard.gd` measures the torso from the mesh and keeps
  arms out of it. It knows nothing about the banjo yet. Adding a "keep out of
  the instrument" check is fair game.
- `game/characters/meshy_humanoid.gd`: `curl` (per-hand finger curl) and
  `add_life()` (breathing and the groove sway, `groove` and `bpm`).
- The banjo mesh is `game/art/meshy/props/banjo.glb`. Its neck runs along +Y
  and its baked neck is tilted back 28 degrees, which `_held()` corrects.

## Tests (must pass, add your own)
- `tests/test_body_clipping.gd` and `tests/test_meshy_evening.gd`.
- Add a test that the right forearm stays above the drum rim and outside the
  drum, and that the picking hand sits within 3 cm of the strings, across a
  whole strum.
- Local run: copy `tests/` into `game/tests`, `godot --headless --path game --import`,
  then `godot --headless --path game -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs=false -gexit`.

## Show your work (required)
- Make a capture that **orbits the camera all the way around Bramble** while
  he plays (at least 8 angles, including straight from his right side and
  from above his right shoulder), so the right arm is clearly visible. Start
  from `tests/network/clip_video.gd` (renders frames you can turn into an
  mp4 with ffmpeg) or use the Godot MCP on Nick's PC.
- Look at your own frames before you call it done. Fix what looks wrong first.
- Attach the video and a contact sheet of frames to the PR, and say in plain
  words what you changed and why.

## You can propose another way
If you think the setup is wrong (for example: a different IK, a hand-keyed
pose, a different banjo placement, a Meshy or Mixamo playing clip, or
attaching the arm differently), say "Can I try this instead?" in the PR
description, explain why, and go ahead and try it on your branch. Keep it
general, so the same system can hold the fiddle and future instruments.
