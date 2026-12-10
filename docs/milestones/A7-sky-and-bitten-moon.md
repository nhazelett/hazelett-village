# A7: Sky, day/night cycle and the Bitten Moon (v0.4.8, coded by Claude)

Nick picked this as the first slice of the #23 beauty pass. Codex: build on it, don't replace it.

## What changed
- `game/world/sky/hearth_sky.gdshader` replaces `world/dusk.gdshader` (deleted) in `clearing_light.tscn`. One sky shader for day, dusk and night, driven by uniforms `night`, `dusk`, `sun_dir`, `moon_dir`, `spin`, `aurora`, `clock`. Defaults = the old first-evening dusk.
  - Day: blue gradient, sun disc + glow, soft posterized clouds, faint ringed planet.
  - Dusk: the original M1 dusk palette, now relative to the sun.
  - Night (docs/concepts/night-sky.png): deep blue-violet (never black), galaxy band (purple/teal/rose/gold, dust lanes), 3 layers of twinkling multicolor stars, aurora curtains to the north (-Z), a shooting star every ~7 s (65% of slots), ringed planet low in the east, and the **Bitten Moon**: cratered disc with a big chomp and tooth-mark scallops. Lore: the bite is never explained (bible).
- `game/world/sky/sky_driver.gd`: `look(seconds)` = continuous cycle since `town.start` (CYCLE 600 s: day first half, night second half, 30 s twilight blends), matching `VillageMorning.night()` so gameplay night and sky agree. `dusk_look()` keeps the exact old first-evening light; `night_look(clock)` = first evening after lanterns (stage >= 3). `apply()` eases everything so nothing pops, and drives the one DirectionalLight (sun by day, moon by night, never below 0.3 elevation so shadows stay sane), ambient and fog.
- `evening_view.gd`: the two hardcoded light swaps (stage >= 3, and morning is_night) were removed; `_update_sky()` picks the look each frame. `background_energy_multiplier` stays 1.0 (the shader handles darkness).
- See also A8-clouds-mountains-ambience.md.
- Tests: `tests/test_sky_cycle.gd` (noon/midnight, no jumps over two cycles, sky agrees with gameplay night, dusk look unchanged, driver eases). Capture: `tests/network/sky_capture.tscn` (HV_EVENING_CAPTURES=dir, run under xvfb) shoots 9 sky views.

## Still for #23
Forward+ test, color grade, wind/particles, faceted cloud meshes and mountain layers framing the sky, moon phases (keep the bite on every phase), ambient night sounds, shared shading style for Meshy models. Day length may get longer later; change CYCLE and VillageMorning.DAY_SECONDS together.
