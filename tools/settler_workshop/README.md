# Settler Workshop

This standalone workshop shows six editable settlers on eight body fits. Each row uses three original heads. All six slots begin without headwear, a scarf or a pack. The scene and build scripts use the [animation studio](../animation_studio/pipeline/README.md) GLB reader and writer. Keep the rigs, workshop data, review images and Windows exports private.

## Try the fitting room

Select a portrait, then **Body → Compare all four**. Drag to turn the four previews together. Walk or run, look at the sides and back, then choose a build by clicking its name. Return or Escape closes the comparison with no change to the saved look. The selected height, face, hair, clothes, dyes and equipped accessories stay the same when switching build. Height scales the entire figure from 155 to 195 cm at a common reference height of 184 cm.

- **Features** changes head, hairstyle, beard where available, skin, eyes and freckles. Faces only compares the original sculpts with matching lighting, pose and colors. Styled returns to the edited looks.
- **Clothes** selects the top, legwear, boots and dyes. **Accessories** controls the Frontier hat or kerchief, Trail scarf, rucksack and their dyes. Removing a hat restores the selected hair. The pack has different straps for each top.
- **Body** offers Lean, Muscular, Large and Petite, independent height, bearing and facial expression. Auto turn works while the animation is paused.
- **Save all six** writes user://SettlerWorkshop-v3.json with a previous copy. The v2 file is read when no valid v3 exists. Older cards retain their look and start Lean. The v1 combined scarf becomes a separate accessory. Its former hat hairstyle becomes original hair without a hat. Explicit v2 hat choices survive migration. Older files are left intact.

## Rebuild using private inputs

Use Python 3.11 or newer with NumPy, SciPy and Pillow. Two folders are required.

1. The **Characters** folder of the original private Wardrobe Workshop Windows preview contains Workshop_M.glb and Workshop_F.glb. The asset extras must have gear_version 2 and no swing_clearance marker. Use fresh copies of those files in a temporary directory. Build fitting starts from this wardrobe. The earlier prepare.py generator only builds the pre-wardrobe head study and does not include the separate accessories.
2. The **Characters** folder of the private eight-rig reference has HV_{M,F}_{Lean,Muscular,Large,Petite}.glb with 65 joints, metres, Y up and +Z forward. Use the primary Large female sculpt.

Run from this directory, with inputs and output in separate locations.

```sh
python -m unittest discover
python build_fits.py /private/rigs/Characters /private/working_copy/Characters
python fit_swing.py /private/working_copy/Characters /private/output/Characters
python verify.py /private/output/Characters
python verify_heads.py /private/rigs/Characters /private/output/Characters
python check_build_motion.py /private/output/Characters/*.glb
```

The final directory contains the two original Workshop files with adjusted arm clips and six compact Fit files. Each Fit stores only the ten body, clothing and gear meshes and the three locomotion clips. Heads, hair, hats and texture maps are reused from the corresponding Workshop file. The loader checks joint order, hierarchy, part names, surface counts and bind order before swapping geometry. A comparison creates four temporary instances of one portrait and never edits the other five slots.

### How fitting works

The character uses the Workshop surface and garment topology. Cross sections and limb radii were calibrated against the reference sculpts. The same deformation in the bind pose shapes the skin, garment panels, trim, boots and accessories. A local inverse transpose updates surface normals. The neck rim, head geometry and the source coordinates for the sleeve masks are preserved. The reference rig provides joint positions and clips. Any pre-existing Petite display scale is removed so the height slider applies exactly once. The last pass opens the arm swing near the belt, with a periodic falloff to preserve the loop and forward reach.

Faces retain their original eye spacing, jaw, nose and chin. Classic comes from Lean, Defined from Muscular and Full from Large. A shared neck ring and matching skin weights keep the cut aligned in motion. Check new sources against the calibrated landmarks before using them.

### Validation

verify.py checks mesh indices, skinning, the common neck seam, garment coverage and expression winding. verify_heads.py compares original positions, edges, UVs and binding above the neck transition. check_build_motion.py skins the three authored loops, samples sleeve and ankle coverage, tests the outer waist panels against forearms and measures sole height. It counts rays that miss the local surface separately. These checks sample the source animation before the studio posture overlay. They cannot prove every possible outfit is collision free.

For local review, stage tests under game/tests as in CI. Run res://tests/network/settler_workshop/workshop.tscn with HV_CHARACTERS pointing to the output directory, or place Characters beside the standalone Windows executable. Use the pinned 4.6.1 runtime for release. Set HV_FRAMES to an empty temporary directory and set HV_WORKSHOP_JOB to a job below. Clear both variables before normal use. The jobs use separate test preference files.

| Job | Check |
| --- | --- |
| cards | Headless check of all slots, builds, height limits, all three actions, comparison selection and cancellation, save migration, invalid cards and backup recovery |
| proof | Graphical gallery interaction, headwear, clothing, face comparison, movement and save regression |
| builds | Matched front and side comparisons, outfit, run and pack views |
| motion | Fifteen-second build review at 24 fps |
| film | Earlier wardrobe review at 30 fps |

The Workshop has no connection to village saves, multiplayer, gameplay equipment, classes or combat. The meshes approximate the build references. They retain the original hair, shorts and athletic top under the fitted layers. Collar, strap and belt edges can graze other surfaces. A boot can dip about 12 mm at toe-off at reference scale. Terrain fit and multiplayer performance remain untested.
