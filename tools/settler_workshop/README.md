# Settler Workshop

The standalone Workshop fits six original heads to two Lean rigs. It uses the local GLB reader and writer from [the animation studio](../animation_studio/pipeline/README.md). Keep source art, generated GLBs, renders and binaries outside the checkout.

## Build the two character files

Use the animation pipeline's Python environment with NumPy and Pillow. Supply the calibrated rigs in metres, Y up and +Z forward. The compact folder contains the six files named HV_{M,F}_{Lean,Muscular,Large}.glb. The optional detail folder contains matching rigs with full-resolution color maps. The December preview uses the compact meshes and normal maps with the 4K color maps.

From this directory, use separate input and output folders. Omit --detail to use compact textures throughout.

```sh
python -m unittest discover
python prepare.py /private/compact /private/workshop/Characters --detail /private/full
python verify.py /private/workshop/Characters
python verify_heads.py /private/compact /private/workshop/Characters
```

The build writes Workshop_M.glb and Workshop_F.glb. Each file keeps the Lean skeleton, animations, torso, clothes and boots. Head selection is discrete. Original eye spacing, jaw, nose and chin come from the donor. All three heads use the same head bone. Height scales the whole figure uniformly.

| Saved face index | Previous label | Face | Source head |
|---|---|---|---|
| 0 | Classic | Classic | Lean |
| 1 | Broad | Defined | Muscular |
| 2 | Fine | Full | Large |

## Fitting and verification

The builder registers each head with translation alone using eye landmarks. It cuts below the chin, fits the throat and nape to the torso and inserts the same boundary samples in all four meshes per rig. Shared normals and weights keep the join aligned during motion. The skin shader blends tint near the cut. Each head uses its own texture coordinates, eye landmarks and fitted hair pieces. Blink and Smile move the existing textured features. The optional kerchief tuck affects the forelock.

- verify.py checks skin weights, joint ranges, animation and garment coverage, the neck ring, duplicate vertices and triangle orientation over 81 blink and smile samples per head, repeated with the scarf tuck on female heads.
- verify_heads.py compares exported vertices, UVs, triangles, winding, edge lengths and bone binding against the original donors. It checks the upper head above 1.646 m, the front above 1.615 m and the projecting chin above 1.586 m, leaving the neck transition out. This catches stretching even when no triangle flips.
- The anchors, neck sections and accessory corrections are calibrated to these six sources. New sources need fresh measurements and visual review. Keep original proportions when adding faces.

## Review in Godot

Use a test checkout with tests staged under game/tests as in CI. Import with Godot 4.6.1. Point HV_CHARACTERS at the private Characters folder. Launch res://tests/network/settler_workshop/workshop.tscn in a graphical window. The standalone Windows study reads Characters beside the executable. Its preferences are separate from village saves.

- Choose Faces only to compare front, three-quarter and profile views. Choose Neutral, Smile or Blink. Styled restores the edited outfits and animation.
- Click a portrait to edit it. Each row uses one of the two Lean models. Three independent slots per row preserve the player's choices. Features changes the head, hair or paired headwear, skin tone, freckles, hair tint, iris tint and the optional beard on male faces.
- Clothes swaps the top, lower layer and footwear separately. Turn the figure and inspect the neck, shoulders, cuffs and waist.
- Movement adjusts reference height from 155 to 195 cm and upper-body bearing. Lower-body timing comes from the authored animation. Auto animates the face.
- Save all six writes the six choices to user://SettlerWorkshop-v1.json, with a previous copy. The camera, action and held expression are temporary.

For a local test, set HV_WORKSHOP_JOB to proof and HV_FRAMES to an empty, private folder. It uses a separate preference file. It checks gallery interaction, head and accessory visibility, height limits, head transforms across three actions, the save round trip and invalid cards. Inspect the exported PNGs for fit. Job film writes a 720-frame review at 30 fps. Clear both variables afterwards.

## Scope

The six-camera gallery shares meshes and textures between slots. Counts include hidden alternatives. This study does not benchmark shipping performance or check every possible collision. Expect occasional collar or scarf seams, a fine eye crease at full blink and about a centimetre of boot dip at toe-off. The original hair remains part of the head mesh. In-game use still needs the other body fits, terrain and equipment checks, save migration and multiplayer review. The village, NPCs and combat are unchanged.
