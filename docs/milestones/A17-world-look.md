# A17: The world matches the cast (v0.4.10, coded by Claude)

Nick picked this 2026-12-10: the Meshy characters, Hearth props and Hearth Tree are painted and detailed, but the forest, rocks, mountains and clouds were flat-shaded procedural shapes. This pass brings the world up to the cast.

## What changed
- **Pines are Meshy models.** `world/nature_meshes.gd` bakes each GLB once into a single ArrayMesh in meters (base at y=0, centered), so the MultiMesh batches, collision trunk (6.9 m x 0.32 m) and saves are unchanged. Variants: 0 spruce (9.0 m), 1 Douglas fir (9.4 m), 2 young fir (6.4 m), times the record's `scale` as before.
- **Camera fade is height-based.** `pine_fade.gdshader` now samples the painted texture (`albedo_tex`, `tint`) and treats everything above `trunk_top` (1.4 m) as crown. The old UV.x crown mask is gone. Selected and falling trees use the model's own StandardMaterial3D (`placed_objects._solid[batch]`).
- **Boulders are Meshy rocks.** Two looks (granite, slate), chosen from the stable object ID (`NatureMeshes.rock_variant(id)`), so every player sees the same rock with no save change. Collision is the convex hull of the look. Damaged rocks keep the crack shader, which now samples the texture.
- **Wild bushes** scatter outside the Hearth area, thicker toward the tree line, off the road (`forest.gd _bushes`, own seed so grass and flowers keep their layout). They hide near player buildings like other scatter.
- **Mountains and clouds are smooth-shaded.** `sky_dressing.gd` builds each range at twice the detail with one normal and color per grid point (forest low, rock on steep faces, snow on top). Cloud puffs use round normals.
- **Shared grade.** `clearing_light.tscn` saturation 1.08 -> 0.98, contrast 1.06 -> 1.09; meadow greens a touch more olive. Palette tints for models live in `NatureMeshes` specs.

## Rules for later work
- New nature models go through `NatureMeshes.baked(path, height|width, tint)`; give real-world sizes there, not in scenes.
- Pine variant numbers are part of the save (0-2). Add new tree looks as new variants only with a registry change.
- Rock looks come from the ID hash: adding a third look re-rolls which rock is which (fine visually, no save impact).
- Captures: `tests/network/world_capture.tscn` (seed with `seed_mayor.tscn`, run with `-- --autojoin --instance=1`) shoots day, dusk and night from four spots.
