# Settler Workshop

A separate review room for private Lean characters. Uses the local reader and writer from [the animation studio](../animation_studio/pipeline/README.md). Only scripts and a test scene belong in version control. Keep the source models, generated GLBs, renders and binaries outside the checkout.

## Build the two models

Use the Python environment for the animation pipeline. This step uses NumPy and Pillow from its requirements. Supply the two calibrated Y-up, +Z-facing GLBs named `HV_M_Lean.glb` and `HV_F_Lean.glb`, in metres, with their original skin and five clips. The reference height is 1.84 m for both. The December evaluation used the compact meshes.

From this directory, with the two folders outside the checkout, run

```sh
python -m unittest discover
python prepare.py /private/lean-sources /private/workshop/Characters
python verify.py /private/workshop/Characters
```

Use a separate output folder. The build writes Workshop_M.glb and Workshop_F.glb. Each file carries a shared rig, the source surface, four facial morphs, fitted choices and the original animations. The female file also has a hairline correction for the kerchief. A position-based face mask preserves continuity at UV seams. The skin transfer combines the sampled source influences, keeps the four strongest and normalizes them. Rigid pieces use the Head joint.

Verification checks the skin indices, sums, lengths, animations, named pieces, seam agreement and changes in triangle orientation across a grid of blink and smile weights with each face. The female grid also covers both hairline positions. These checks do not measure every possible contact.

## Review in Godot

Use a test checkout with the tests staged under game/tests as in the project's CI. Import with Godot 4.6.1. Point HV_CHARACTERS at the private Characters folder. Launch `res://tests/network/settler_workshop/workshop.tscn` in a graphical window. The standalone Windows study reads Characters beside the executable. Its preferences are separate from village saves.

- Click a portrait to edit it. Each row uses one of the two Lean models. Three independent slots per row preserve the player's choices. Faces only matches materials, hair, pose and expression across the gallery. Styled returns to the edited looks.
- Features changes the sculpt, hair or paired headwear, skin tone, freckles, hair tint, iris tint and the optional beard on male faces. The original hair and base clothing remain on the source sculpt.
- Clothes swaps the top, lower layer and footwear separately. Turn the figure and inspect cuffs, shoulders and waist on a moving body.
- Movement adjusts the reference height from 155 to 195 cm and changes upper-body bearing. Lower-body timing comes from the authored animation. Smile and Blink hold expressions for inspection. Auto animates the face.
- Save all six writes the six choices to user://SettlerWorkshop-v1.json, with a previous copy. Height, options and name are checked when reopening. The camera, action and held expression are temporary.

For a local test, set HV_WORKSHOP_JOB to proof and HV_FRAMES to an empty, private folder. The test uses its own preference file, clicks a gallery button, cycles the pieces, exercises both height limits, samples each head transform in three actions, checks the save round trip and rejects invalid cards. Inspect the exported PNGs for fit. Job film writes a 720-frame review at 30 fps. Clear the variables afterwards.

## Scope

The pieces are calibrated to these two particular Lean sculpts. The number of triangles includes hidden alternatives. The six-camera review is not a shipping performance measurement. The boots can dip about a centimetre below flat ground on toe-off. Expect some seams at the scarf and waist and a thin eye crease at full blink. Existing players, the porch, network messages, combat and world saves are unchanged. Gameplay adoption still needs the other build calibrations, terrain checks, in-game equipment, save migration and multiplayer review.
