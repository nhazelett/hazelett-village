# A27: Story scenes shot like a show (coded by Claude)

Nick (2026-12-11, after playing v0.6.12): "We need closeups of who is talking. I'm ok with not a lot of expression ... but it should feel like a scene in a show or movie. I also think we need to be able to hit space to move the text along a bit." No voice acting in scenes; later each character gets a voice and a few one-liners on E (not yet).

## What changed
- `world/evening/scene_shots.gd` (CanvasLayer, owned by `evening_view` as `cine`):
  - Letterbox bars ease in while a story scene plays, and a subtitle card with the speaker's name (the narrator has none, in italics) replaces the 3D speech bubble for scene lines.
  - Shots: `closeup` (chest-up, face on the upper third, from where the face points), `over_shoulder` (behind the listener), `two_shot`. `film()` builds one shot per line from a best-first list, keeps the first with a clear line of sight, and slowly closes the lens in (2.2 degrees) during the line. If all are blocked it uses the old wide framing.
  - `face_of(body)` reads the Head bone, so framing follows the real face.
- Clem's arrival (`evening_view._film_arrival`): every line cuts. Speaker change means a closeup, and the same speaker again means an over-the-shoulder from the other one. Both stay on the same side of the line between Bramble and Clem. Walking, riding, pointing and the narrator use #98's wide framing (`_frame_arrival`).
- The Mayor's welcome (`morning_view._film`): wide while he tumbles out and walks over (t < 8). After that, closeups alternate with over-the-shoulders from the local player. Pointing lines and the last "plant your flag" line stay wide.
- **Space / Enter / left click = next line.** This is local only. The arrival keeps `scene_skip` seconds on this device and the welcome keeps `morning.skip_ahead`, so the host clock and other players are untouched. Space on the last line ends the scene (and marks it seen). X still skips only scenes this device has seen. A cut hides any jump in the wagon's or Clem's position.
- While a scene plays, the controls card and combat HUD (`HintLayer`), the tracker and the local player's name tag step away.

## Rules for later scenes
- Route scene lines through `cine.line(who, text, mood, gesture, ..., seconds)` and film them with `cine.film(camera, func() -> Array: return [shots...], fallback_target, fallback_offset)`. Call `cine.wide()` whenever you use your own wide framing.
- Keep Space local: move a per-device time offset, never the host's clock.
- Capture: seed with `tests/network/seed_scenes.tscn`, then run `tests/network/scene_capture.tscn -- --autojoin --instance=1` with `HV_EVENING_CAPTURES=<dir>`. It prints `SCENE_CAPTURE passed=true` and saves one still per line.
