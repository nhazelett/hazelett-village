# The fitting room

Standalone art study for the December 13 batch. Keep the private GLBs, task IDs, build products and renders outside this public repository. The builder reads the current game's player animation library, Mixamo maps and headwear catalog. It creates a separate Godot project. No playable village scene, player state or network protocol changes here.

## Rebuild

Use Python 3.13 with bpy 5.3 and Pillow. Run from the repository root. Supply an extracted batch containing bodies_walk and hair, and a new output folder outside the repository. Use Godot 4.6.1.

```
python tools/preset_fit/prepare.py game ../batch ../fitting-room
godot --headless --path ../fitting-room --import
godot --headless --path ../fitting-room -s review.gd
godot --path ../fitting-room
```

To save front, side and face samples, run review.gd with a square window and a graphics device. Output goes to proof inside the generated project. Launch the room with `-- --check` for a sweep of the models and accessory IDs. For the local preference test, use a disposable Godot user profile since the test writes the preview choices. Run the following in that same test profile.

```
godot --headless --path ../fitting-room -s verify.gd -- --isolated
godot --headless --path ../fitting-room -s verify.gd -- --isolated --read
```

## Fit notes

The limits in repair.py are measured for this batch in Blender rest space. Do not reuse the cuts on a new batch without inspecting the inseams. The original leg artifacts appeared with the game's Walk clip before reduction. Cross-leg triangles and weights both contributed. The repair removes those bridges below a per-model cutoff, closes boundaries and transfers opposite-side influences to matching bones, fading toward the hips. Recheck inner boots and shorts under extreme poses.

The diagnostic reports the greatest additional length of any triangle edge in the lower 42 percent of the mesh, scaled to a 1.8 m review height. It samples 16 phases per clip. It flags frames to review visually. It is not a score for skin quality.

The elder option shows the supplied base clothing and remembers the last adult outfit. The original hair is part of each model. Extra hair overlays a tucked crown and switches to a cropped version with hats. Expect some hair, beard and collar intersections. A shared head or separate scalp would improve continuity. The preview stores choices locally and does not create a village character.