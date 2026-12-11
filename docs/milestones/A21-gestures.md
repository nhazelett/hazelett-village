# A21: Talking gestures (v0.5.4, coded by Claude)

Nick (2026-12-10) picked talking gestures over villager dancing: one shared set
of body language that works on every Meshy villager, so it scales as the cast grows.

## What players see
While a villager speaks (talk card or bubble), their body joins in:
**Talk** (open hands), **Nod**, **Wave**, **Laugh**, **Shrug**, **Point**,
**Think** (hand to chin), **Proud** (hands on hips). Seated villagers use the
upper body only. Bramble and Clem always hold their instruments, so their arms
stay on the banjo/fiddle (Wave and Point become a Nod).

## How it works (for Codex)
- Clips live in the shared `game/characters/villager_clips.res` next to
  Idle/Walk/Sit: `<Name>` and `<Name>Sit`. Rebuild with
  `tools/rebuild_villager_clips.py` then `tools/add_gesture_clips.py <godot> <glb dir>`.
- Source: Meshy text_to_motion applied to the Mayor's rig (rig task
  01a25dde-5ae1-7332-8e53-fb673b2ed008). Motion tasks: talk 01a26270-234b,
  nod 01a26270-2887, wave 01a26270-2e32, laugh 01a26270-339f, shrug 01a26270-3992,
  point 01a26270-3e02, think 01a26270-4393, proud 01a26270-48bc (animation
  tasks 01a26270-a808, 01a26271-3a72/5d3d/60d1/63f6/673f/6a82/6d3d). Root motion
  and sideways hip travel are stripped.
- `meshy_humanoid.gd`: `gesture(name)` plays over Idle/Sit and hands back to the
  base clip with a 0.3 s blend; walking cancels it. Callers keep calling
  `play(base)` every frame as before. `arms_busy` (musicians) maps Wave/Point to Nod.
- `game/characters/speech.gd` (`Speech.say(tree, id, text, mood, gesture)`) is
  the one hook for speech: painted face (A20) + gesture. Bubbles and the talk
  card call it.
- Authoring: dialogue dicts may carry `"gesture"`; Mayor speech rows
  `[t, text, mood, gesture]`; scene lines `[t, who, text, mood, gesture]`.
  Untagged lines get a gentle guess (`Speech.gesture_for`), and short plain
  lines stay still on purpose.

## Rules
- Tag big moments; let the guess handle the rest. Don't gesture every line.
- New gestures: same pipeline, add the name to the tool and `GESTURE_NAMES`.
- No dancing (Nick).

## Checks
- `tests/test_gestures.gd` (7 tests); `tests/network/gesture_capture.tscn` sheet.
