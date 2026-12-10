# A13: The Hearth fire pit grows (v0.4.9, coded by Claude)

Nick asked for the bonfire itself to evolve with the village. Four Meshy fire pits now replace the old procedural stone ring on the village Hearth (`hearth-01`).

## What changed
- `game/world/data/hearth_pits.json`: the stage table. Each stage shows from its `from_level` until a later stage takes over. Today: dying ring (1), rebuilt ring (2), village hearth (6), rune hearthstones (16). Each row sets the model, footprint `width` (m), `fire_y` (lifts the procedural flames onto the logs), `fire_scale` (flames, sparks, embers) and `collider` radius.
- `game/world/campfire.gd`: only the node named `hearth-01` grows. It loads the stage model with `Meshy.fit_width`, moves its flames/sparks/embers (now under a `Fire` child) and light, and duplicates its collider shape before resizing (the tscn shape is shared). Any other campfire keeps the plain Kit ring. An upgrade after the first one flares the fire for about 1.5 s.
- Who sets the level: the Hearth polls `NetTransport.registry.town.hearth.level` once a second, unless a node in group `hearth_director` is present. `morning_view.gd` joins that group while the Mayor's welcome plays and holds the pit at level 1 until the level-up beat (t >= 55), so the new ring appears on cue.
- `town_survey.gd`: the old 14-cylinder Hearth ring is gone (the pit model replaces it). Benches stay.
- `game/art/meshy/meshy_model.gd`: new `fit_width(scene, width_m)`.
- Tests: `tests/test_hearth_pits.gd`. Shots: `tests/network/hearth_capture.tscn` (xvfb, like sky_capture).

## Rules for later work
- Nick wants room for in-between upgrades: add a stage by adding one row to `hearth_pits.json` (new Meshy model in `game/art/meshy/decor/`). No code change needed. Keep `from_level` ascending.
- Flames, embers, light and sound stay procedural. Never bake fire into a pit model.
- The rune stage is 3.6 m wide; keep a clear radius of about 1.9 m around the Hearth (musician seats sit at 2.35 m; tests/test_hearth_decor.gd enforces it) (stockpile crate sits at 2.65 m, benches at 3.35 m).
- Decor added per Hearth level (docs/hearth-levels.md) goes AROUND the pit, not in this table.
