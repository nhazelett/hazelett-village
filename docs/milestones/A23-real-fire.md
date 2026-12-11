# A23: a fire that looks like fire (v0.5.8, Claude)

Nick (2026-12-10): the only visual thing bothering him was the Hearth fire.
The old flames were 5 solid low-poly cones that stretched and wobbled, plus
15 little boxes for sparks. They read as plastic.

## What changed

- `game/world/fire/flame.gdshader`: one soft sheet of flame. Its outline is
  moving noise (licks sideways near the top, holes eaten by rising
  turbulence) and its colour comes from heat: white-gold at the root, orange,
  red at the tips. Premultiplied alpha, so it glows at night and still shows
  in daylight. Turns around the up axis to face the camera.
- `game/world/fire/coals.gdshader`: flat glowing ember bed under the flames.
- `game/world/campfire.gd`:
  - `FLAME_SHEETS` lists the 7 sheets (offset, size, seed). Big tongues in the
    middle, smaller ones around them; each has its own seed so none flicker
    together.
  - Adds Coals, an orange Haze billboard (light in smoky air) and a thin Smoke
    particle column. The A9 Embers stay. The box sparks are gone.
  - `fire_strength` and the level-up flare still drive everything: they scale
    flame height and feed the shader's `strength`. The cutscene's low fire
    (`fire_strength .33`) gives short flames.
- Works on GL Compatibility (no Vulkan needed).

## Rules for Codex

- Don't bring back mesh flames. To change the look, tune `flame.gdshader`
  uniforms (`glow`, `opacity`, `sway`, `speed`) or `FLAME_SHEETS`.
- Any other fire (torches, forge, braziers) should reuse `flame.gdshader` on a
  `QuadMesh` with its own `seed`; set `custom_aabb` because the sheet turns in
  the shader.

## Tests and pictures

- `tests/test_hearth_fire.gd`: flames are shader sheets with distinct seeds,
  coals/smoke/embers exist, low fire = short flames.
- `tests/network/fire_capture.tscn`: day/dusk/night close-ups at levels 2 and 6
  (`HV_EVENING_CAPTURES=<dir>`). For a moving clip:
  `HV_FIRE_FRAMES=6 ... --write-movie <dir>/f.png --fixed-fps 24`.
