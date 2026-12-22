# Hearth Face Builder (prototype, 2026-12-16)

Our own FaceBuilder: one portrait in, one game head out, on the **shared head topology**
(ChatGPT's Ridge 02 head, 85,966 skin vertices). Vertex count and order never change,
so hair fits, the rig and expressions carry over.

Status: **prototype, not in the game.** Do not wire into `game/` without Nick's OK.

## v0.2 (round 2): `fit2.py`

- Two bases on the same topology: `bases/ridge02` (male) and `bases/mira01` (female, Mira's sculpt).
  Export each base's skin + eyes from the studio's `mesh.dat` (parts: left eye, right eye, skin) to
  `<name>_skin.glb` and `<name>_eyes.npz` (`lv lf rv rf`).
- Optional **side portrait** (true profile facing image-left, made from the base's side render with
  `render.py --yaw 90`): its outline sets real depth on the centre line (brow, nose, lips, chin) and
  paints the sides of the head.
- Bakes a **2K skin texture** on a fixed cylinder UV layout (same layout for every face; seam at the back),
  with a smooth fill for the crown and back of the head.
- Eyelid rims are matched to the portrait's eye outline; eyes are the studio eyeballs moved with
  their sockets, with the portrait's iris painted on.

```
python3 tools/facebuilder/fit2.py --base mira01_skin.glb --eyes mira01_eyes.npz \
  --base-lm tools/facebuilder/bases/mira01/landmarks.json --frame tools/facebuilder/bases/mira01/frame.json \
  --front woman.png --front-lm woman_lm.json --side woman_side.png --out out/woman
python3 tools/facebuilder/render.py out/woman.glb out/front.png --keep --frame 0,0.0,0.14 --yaw 40
```

## What it does (v0.1, `fit.py`)

1. `render.py` renders the bald base head front-on (orthographic, known frame).
2. `landmarks.py` finds 478 face points (MediaPipe Face Landmarker) on that render once,
   and on each portrait.
3. `fit.py`
   - ray-casts the base points onto the base surface (so we know where each point lives on our mesh),
   - aligns the portrait's points to the base's (rotation, uniform scale, shift),
   - moves the face to match with a smooth warp (thin-plate RBF); skull top, ears, back of head
     and neck are pinned so hair and the body seam never move,
   - paints the head from the portrait (2D warp on the same points), fills hidden sides with sampled skin,
   - adds stand-in eyeballs, writes `<out>.glb`, `<out>_merged.glb`, `<out>.json` report and `<out>_verts.npy`.

## Run

```
pip install mediapipe trimesh rtree scipy pillow pygltflib bpy==5.3.1
mkdir -p tools/facebuilder/models
curl -L -o tools/facebuilder/models/face_landmarker.task \
  https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/latest/face_landmarker.task
# Linux containers also need: apt-get install libegl1 libgles2 libgl1

B=tools/facebuilder/bases/ridge02
python3 tools/facebuilder/landmarks.py portrait.png portrait_lm.json
python3 tools/facebuilder/fit.py Ridge-02-Fit.glb $B/landmarks.json $B/frame.json portrait.png portrait_lm.json out/villager
python3 tools/facebuilder/render.py out/villager_merged.glb out/front.png --vcol --frame 0,0.0,0.14
```

`Ridge-02-Fit.glb` lives in ChatGPT's `Character-Workflow/` folder (MakeHuman CC0 base).
To add another base head: render it with `--frame 0,0.0,0.13 --size 768`, run `landmarks.py` on the render,
save both JSONs under `bases/<name>/`.

## Portrait rules (same as Character-Workflow "Build the face")

Make the portrait **from the bald base render** (image-to-image) so framing matches:
original adult villager, square, straight-on, long-lens, bald, both ears visible, eyes open at camera,
neutral mouth, very soft even light, gray background. Original faces only: never a real person or an existing character.

## Licences (all commercial-safe)

| Piece | Licence |
|---|---|
| MediaPipe library + Face Landmarker model | Apache 2.0 (Google) |
| Shared head (Ridge 02) | built on MakeHuman/MPFB base, CC0 |
| trimesh, scipy, numpy, Pillow, rtree | MIT / BSD / HPND |
| Blender (bpy), used as a tool only | GPL; outputs are ours |
| Portraits | generated originals (Meshy image-to-image) |

Not used on purpose: Basel Face Model and FLAME 2017-2023 (non-commercial). FLAME 2023 **Open** is CC-BY-4.0
and could be added later as a shape prior (credit required).

## Known limits (v0)

- (fixed in v0.2: side depth, female base, UV texture, studio eyes.)
- Lighting in the portrait gets baked in; flat light only.
- Eye corners can show a faint second lash line when the portrait's eye is wider than the lid opening.
- Side photo colour is matched by a simple gain; a soft seam can show on the cheek in some lights.
- Only the side of the head facing the camera is photographed; the other side is mirrored.
