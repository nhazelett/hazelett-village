# A15: Bigger Hearth area and the Hearth Tree (v0.4.9, coded by Claude)

Nick (2026-12-10): the area was cluttered. A dozen-plus villagers will come out to sit, play, dance and eat, so the space must be much bigger. No flags on the light strings. A tree beside the bonfire grows from a sapling into a massive one whose canopy covers the fire, and gets decorated too. Concept: a giant oak behind the fire, string lights, log benches, band around the fire; "a bit more realistic" than the concept.

## What changed
- Area: worn clearing radius 4.2 -> 6.6 m (`meadow.gdshader`), tall grass/flowers kept out to 12.5 m (`forest.gd`). Decor beyond 3 m pushed out (about x1.75), light-string poles at 12.5 m (3.2 m tall). The inner ring (pit, musicians, benches, kettle) stays close.
- Bunting removed. Bulb strings come in at level 5.
- Hearth Tree: `hearth_decor.json` `tree` (pos, yaw, stages). Planted as a sapling at level 2, young oak at 6, mature at 11, ancient at 16. Height eases up every level inside a stage (`HearthDecor.tree_for`), so it grows each level. The ancient stage is 18 to 21 m tall with its wide side turned toward the fire so the canopy reaches over it. Trunk collider only. `clear` keeps decor off the roots.
- Tree lanterns: from level 7, 3 more per level (max 36), hung under the canopy with cords, plus one warm light once there are 6+.
- `keep_clear` now also covers the boulders near the Hearth and the tree.
- Tests: `tests/test_hearth_decor.gd` (tree grows every level, no flags, layout clearances). Shots: `tests/network/hearth_capture.tscn` (tree-*.png).

## Rules for later work
- Keep the area open: new seating, food tables and dance space go in the ring between 5 and 12 m; nothing tall within 3 m of the fire except the pit.
- Decorating the tree = data (more lantern kinds later: ribbons from the wish-tree idea, seasonal dressing).
- The tree must never block the band ring or spawns; the test enforces `clear`.
