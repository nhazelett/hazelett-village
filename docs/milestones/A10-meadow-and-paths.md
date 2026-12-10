# A10: Meadow ground, soft paths, no fake stones (v0.4.8, coded by Claude)

Nick: "Ground looks awful, as does our paths... remove all the stones that can't be picked up."

- `game/world/sky/meadow.gdshader` is now the ground material (`Ground.meadow()`, shared static ShaderMaterial). World-space look: three greens in broad patches, wildflower specks (fade out past ~20 m), a worn earth clearing (r 4.2) around the Hearth, and soft-edged dirt paths with wheel ruts and pebble flecks. `soil_color()` vertex colors still exist on the mesh but are not drawn.
- Paths: `Ground.set_paths(PackedVector2Array)` (max 24 points). `evening_view._build_trail()` sends the wagon road (sampled every 4 m, plus a last point into the Hearth clearing) instead of building the old flat dirt strip mesh. New roads/plazas later: add points/segments here.
- `forest.gd`: decorative gravel stones removed (only harvestable boulders from placed_objects remain). Grass tufts now cover +/-62 m (was +/-30), skip the clearing and the road (`Ground.on_path`), greener tint in `forest_meshes.tuft()`.
- `sky_driver.gd` also drives fog distance (`fog_end`: dusk 77 m as before, day 150 m, night 95 m) so daytime isn't washed out.
- Checked: 122/122 GUT, verify_mayor_family --players 8 PASS locally, sky_capture ground-road/overview/dusk shots.
- A10b (Nick: tufts were bland): tufts replaced by `forest_meshes.grass_clump()` (2 variants, 22-28 bent blades, dark root to bright tip), `flower_clump()` daisies/buttercups/bluebells in drifts, and `fern()` beyond 34 m. 11,000 placements over +/-62 m, all with the sway shader.
