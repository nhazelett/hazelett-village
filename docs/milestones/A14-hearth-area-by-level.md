# A14: The Hearth area fills in by level (v0.4.9, coded by Claude)

Nick picked "Dress up the Hearth by level". The fire area now shows the pieces from docs/hearth-levels.md as the Hearth levels up, around the growing pit from A13.

## What changed
- `game/world/data/hearth_decor.json`: every piece around the Hearth: `level` it appears at, `model` (a Meshy GLB, `kit:<piece>` for a build-kit mesh, or `pole:<height>` for a plain log pole), `pos` in meters from the Hearth, `width` or `height`, `face` (`fire` = local +Z toward the fire, `tangent` = long side around the ring; Meshy benches/bales/tables run along local Z), optional `turn`, `solid` (collision radius), `light`, `glow`, `anchor` (rope height for poles). `strings` run bunting (level 5) and light bulbs (level 7) between poles. `floaters` = sky lanterns drifting overhead (level 18).
- `game/world/hearth_decor.gd`: child `Decor` of the hearth-01 campfire; `campfire.set_hearth_level()` calls `show_level()`, so the Mayor's level-up cue and the Hearth's own level polling both drive it. A piece within its clear radius + 1.1 m of a player-built piece is skipped (never build over players).
- `town_survey.gd`: the old procedural level-2 benches are gone (now `bench_e` / `bench_w` in the data).
- Rune pit (A13) trimmed to 3.6 m wide so the musicians' seats fit at 2.35 m.
- New Meshy props: kettle tripod, stump table with mugs, musician seat (`game/art/meshy/README.md`).
- Tests: `tests/test_hearth_decor.gd` checks every piece against the biggest pit, `keep_clear` spots (Bramble and Clem's benches, the request board, stockpile crate, Mayor's stops, wagon park), all 8 spawn points, the wagon road and each other. Shots: `tests/network/hearth_capture.tscn` (set `HV_HEARTH_AREA_ONLY=1` for just the area shots).

## Levels covered now
2 benches; 3 kettle tripod + stump table; 4 firewood + four lantern posts; 5 bunting on four poles; 6 three musicians' seats (Mags, Tobin, Wren); 7 string-light bulbs + firefly jars; 8 flower beds; 9 roasting sticks; 10 hay bales + picnic blankets; 11 feast table; 12 storyteller chair; 13 memory board; 15 banner pole with bell; 17 wish tree; 18 sky lanterns; 24 telescope.
Not yet: 14 pavilion roof, 16 is the rune pit itself, 19 firefly pond, 20 instrument rack, 21-23 and 25 (need their own systems).

## Rules for later work
- Adding a piece or an in-between level = a new row in the JSON. Run `tests/test_hearth_decor.gd`; it fails if the spot crowds a seat, spawn, the road or another piece.
- Pieces only ever get ADDED as levels rise (test enforces it). Hearth levels are never lost.
- Seasonal dressing and festival decor go in a separate list later, not in these rows.
- Musicians sit on these seats from level 6 once the band's seating code uses them; Bramble and Clem keep their benches until then.
