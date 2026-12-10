# Cabin kit

Open `cabin-kit.blend` and use the Outliner to isolate a named piece. The models share their socket origin. In the game, open **Cabin kit gallery** from the menu to see them laid out individually or assembled at dusk. Drag to orbit and scroll to zoom.

To regenerate the editable scene, palette and production GLB from the repository root, run:

```sh
blender -b --python-exit-code 1 --python art/cabin/generate.py
```

Pass `-- /path/to/output` to write all three files to a separate directory. CI rebuilds with Blender and checks the exported geometry, palette UVs and triangle counts against the shipped GLB. `cabin.py` defines the snap pieces. `clearing.py` defines the village fixtures. Coordinates use metres and Godot's Y-up gameplay pivots, converted to Blender's Z-up axes at export.

For the two in-game captures, open `res://art/gallery/cabin_gallery.tscn` at 1600 × 900 and use `-- --capture=/path/gallery.png` or `-- --cabin --capture=/path/cabin.png`.

To reproduce the wall inspection views, use the same gallery scene and capture size with `--joint=straight`, `--joint=corner` or `--joint=doorway` after the `--` separator. Side-by-side captures of v0.3.2 and v0.3.3 are in `renders/comparisons/`.

The placed-wall renderer derives end grain and saddle corners from adjoining wall sockets. The Blender wall bodies have open, matching cross-sections. The corner mesh replaces the final 20 cm of both adjoining bodies and alternates its exposed 18 cm tails between axes.
