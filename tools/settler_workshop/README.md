# Settler Workshop

This standalone workshop shows six editable settlers with two ancestries and sixteen body fits. Each row uses three original heads. All six slots begin without headwear, a scarf or a pack. The scene and build scripts use the [animation studio](../animation_studio/pipeline/README.md) GLB reader and writer. Keep the rigs, workshop data, review images and Windows exports private.

## Try the fitting room

Select a portrait, then **Human**, **Delver** or **Side by side**. The paired view holds both cameras at the same scale. Choose a look or use Return to cancel. Human height (155–195 cm) and Delver height (117–147 cm) are independent. Hair color carries over. Male Delvers always wear one generated beard. New characters start with Long. The old clean-shaven, full and braided saves become Cropped, Bushy and Long respectively. Female Delvers wear copper and gold cheek marks, with optional twin plaits under Features. These are cosmetic choices.

For the build comparison, choose **Body → Compare all four**. Drag to turn the four previews together. Walk or run, look at the sides and back, then choose a build by clicking its name. Return or Escape closes the comparison with no change to the saved look. The selected height, face, hair, clothes, dyes and equipped accessories stay the same when switching build.

- **Features** changes head, hairstyle, beard where available, skin, eyes and freckles. Faces only compares the original sculpts with matching lighting, pose and colors. Styled returns to the edited looks.
- **Clothes** remembers the top, legwear, boots and dyes separately for each ancestry. Delver starter restores a russet Forge vest over linen with leather shoulders, brass details, charcoal trousers and boots. Both ancestries may choose the vest. **Accessories** controls the Frontier hat or kerchief, Trail scarf, rucksack and their dyes. Removing a hat restores the selected hair. The pack has different straps for each top.
- **Body** offers Lean, Muscular, Large and Petite, independent height, bearing and facial expression. Auto turn works while the animation is paused.
- **Save all six** writes user://SettlerWorkshop-v5.json with a previous copy. If both v5 copies are unavailable the reader tries v4, v3, v2 and v1 in order. Saved v4 Delvers retain their outfit. Earlier cards start Human. V3 retains the chosen build. V1 and v2 start Lean. The v1 combined scarf becomes a separate accessory. Its former hat hairstyle becomes original hair without a hat. Explicit v2 hat choices survive migration. Older files are left intact.

## Rebuild using private inputs

Use Python 3.11 or newer with NumPy, SciPy and Pillow. Two folders are required.

1. The **Characters** folder of the original private Wardrobe Workshop Windows preview contains Workshop_M.glb and Workshop_F.glb. The asset extras must have gear_version 2 and no swing_clearance marker. Use fresh copies of those files in a temporary directory. Build fitting starts from this wardrobe. The earlier prepare.py generator only builds the pre-wardrobe head study and does not include the separate accessories.
2. The **Characters** folder of the private eight-rig reference has HV_{M,F}_{Lean,Muscular,Large,Petite}.glb with 65 joints, metres, Y up and +Z forward. Use the primary Large female sculpt.

Run from this directory, with inputs and output in separate locations.

```sh
python -m unittest discover
python build_fits.py /private/rigs/Characters /private/working_copy/Characters
python fit_swing.py /private/working_copy/Characters /private/output/Characters
python delver_faces.py /private/output/Characters /private/shaped
cp /private/shaped/Workshop_*.glb /private/output/Characters/
python verify.py /private/output/Characters
python verify_heads.py /private/rigs/Characters /private/output/Characters
python check_build_motion.py /private/output/Characters/*.glb
python delvers.py /private/output/Characters
python verify_delvers.py /private/output/Characters
python check_build_motion.py /private/output/Characters/Fit_*_Delver*.glb
```

The final directory contains the two original Workshop files with adjusted arm clips and fourteen compact Fit files. Each Fit stores only the ten body, clothing and gear meshes and the three locomotion clips. Heads, hair, hats and texture maps are reused from the corresponding Workshop file. The loader checks joint order, hierarchy, part names, surface counts and bind order before swapping geometry. A comparison creates four temporary instances of one portrait and never edits the other five slots.

### How fitting works

The character uses the Workshop surface and garment topology. Cross sections and limb radii were calibrated against the reference sculpts. The same deformation in the bind pose shapes the skin, garment panels, trim, boots and accessories. A local inverse transpose updates surface normals. The neck rim, head geometry and the source coordinates for the sleeve masks are preserved. The reference rig provides joint positions and clips. Any pre-existing Petite display scale is removed so the height slider applies exactly once. The last pass opens the arm swing near the belt, with a periodic falloff to preserve the loop and forward reach.

Human faces retain their original geometry. Delver heads gain a reversible shape for the jaw, cheek, nose and brow that leaves the neck ring fixed. Classic comes from Lean, Defined from Muscular and Full from Large. A shared neck ring and matching skin weights keep the cut aligned in motion. Check new sources against the calibrated landmarks before using them.

Delvers use the completed human fits. The rebake shortens legs, shifts hips, changes shoulder width, shortens reach and thickens forearms. The original neck seam stays in place. The floor moves up 35 cm in model space, giving a 149 cm reference stature. The loader checks that measurement to guard against mixing old and new fits. Always extract into a fresh folder. The editable height remains 117–147 cm and existing saves migrate to v5. Geometry, normals, gear and bind matrices change together. Each clip receives a pelvis translation correction using the lowest boot vertex at each key and a fraction of the original airborne lift. This is an in-place preview with no terrain solver. The walk uses a small periodic timing offset. The bake reduces rotation around the mean pose of each joint to stabilize the pelvis, shoulders and head. verify_delvers.py checks the neck, loop seam, floor contact, head travel and shoulder tilt on the baked clips. Use the paired preview to judge weight transfer and character appeal. The strands start in head space. They turn with the braid axis, gather under the bands and follow the chest below the collar. A damped spring follows head movement and freezes on pause. Long beards and braids have the most travel. The shorter styles resist movement. The checks compare all three responses during a run and verify bounded travel and pause behavior. There is no hair collision solver.

### Validation

verify.py checks mesh indices, skinning, the common neck seam, garment coverage and expression winding. verify_heads.py compares original positions, edges, UVs and binding above the neck transition. check_build_motion.py skins the three authored loops, samples sleeve and ankle coverage, tests the outer waist panels against forearms and measures sole height. It counts rays that miss the local surface separately. These checks sample the source animation before the studio posture overlay. They cannot prove every possible outfit is collision free.

For local review, stage tests under game/tests as in CI. Run res://tests/network/settler_workshop/workshop.tscn with HV_CHARACTERS pointing to the output directory, or place Characters beside the standalone Windows executable. Use the pinned 4.6.1 runtime for release. Set HV_FRAMES to an empty temporary directory and set HV_WORKSHOP_JOB to a job below. Clear both variables before normal use. The jobs use separate test preference files.

| Job | Check |
| --- | --- |
| cards | Headless check of all slots, builds, height limits, all three actions, comparison selection and cancellation, save migration, invalid cards and backup recovery |
| proof | Graphical gallery interaction, headwear, clothing, face comparison, movement and save regression |
| builds | Matched front and side comparisons, outfit, run and pack views |
| spring | Capture paired close-ups, a walk with a long beard and a run with a bushy beard |
| hair | Inspect the plaits and beard in front and side views across the four builds, including gear and running |
| kinfaces | Matched clean-shaven front and three-quarter faces |
| delvers | Matched Human and Delver still, both build lineups and scarf profiles |
| dvfilm | Fifteen seconds of paired movement, beard, braids and builds at 24 fps |
| motion | Fifteen-second build review at 24 fps |
| film | Earlier wardrobe review at 30 fps |

The Workshop has no connection to village saves, multiplayer, gameplay equipment, classes or combat. The meshes approximate the build references. They retain the original hair, shorts and athletic top under the fitted layers. Collar, strap and belt edges can graze other surfaces. A boot can dip about 12 mm at toe-off at reference scale. Terrain fit and multiplayer performance remain untested.
