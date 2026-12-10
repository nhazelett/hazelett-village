# A9: Living world touches (v0.4.8, coded by Claude)

Third slice of the #23 beauty pass (after A7 sky, A8 clouds/mountains). Codex: build on it.

- Wind: grass tufts use `world/sky/grass_sway.gdshader` (set in `forest.gd`); batched pines sway via the vertex stage of `world/pine_fade.gdshader` (crown only, trunk base planted, per-tree phase). Visual only: collision/hit shapes don't move.
- Embers: `campfire.gd._embers()` adds a CPUParticles3D "Embers" (36 glowing specks, rise and drift, wink out); stops when `fire_strength` <= .25. The old 15 box sparks stay.
- `world/sky/ambient_life.gd` (added by evening_view, follows the local player): ~140 blinking fireflies within 15 m when the sky's night > .55; ~26 tumbling autumn leaves falling from 9 m by day. Soft round additive dot texture shared with embers.
- Color grade in `clearing_light.tscn`: Filmic tonemap (white 6), soft glow (threshold 1.15, intensity .4, softlight), contrast 1.06, saturation 1.08. Lights and flames now bloom a little.
- Capture: `tests/network/sky_capture.tscn` also shoots `alive-night-fire`, `alive-night-fireflies`, `alive-day`.
