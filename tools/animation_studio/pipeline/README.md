# Settler character pipeline

Build one rigged GLB per adult body profile from local, unrigged T-pose sculpts. The scripts use Blender's free Python package in a separate process. They require no cloud service, account or paid credits.

## Run

Use a new Python 3.13 environment. From this directory, install the tested versions and run the checks.

```sh
python -m pip install -r requirements.txt
python -m unittest -v
python studio.py preflight --input ../sources
python studio.py build --input ../sources --output ../trial --profile M_Lean
python studio.py build --input ../sources --output ../cast --report ../build.json
python studio.py validate --input ../cast --report ../validation.json
```

Use absolute or relative paths to private working folders outside version control. Keep source GLBs, outputs and reports out of the repository. Each output directory and report filename must be new. A failed batch leaves earlier validated exports intact. Commands return a nonzero status on failure. Run from a shell because Blender's scene resets between models.

Put the original Hazelett Village Quaternius-based `settler.glb` rig and the sculpt files named in [profiles.json](profiles.json) side by side in the input folder. For one profile, only its source and rig are needed. The male Large source is `reference.glb`. Female Petite reshapes `woman.glb` before fitting the skeleton. All commands default to all eight profiles. Supply `--profiles custom.json` for another roster. Validation reads only the exported `HV_<profile>.glb` files.

## Calibrate another biped

1. Copy a comparable profile and give it a unique key such as `Delver_Lean`. Set `source` to a plain filename. Start with `shape` set to `standard`. The `heavy` and `compact` corrections are specific to their original sculpts.
2. Use a centered, Y-up, +Z-facing adult T-pose with applied transforms, one indexed triangle mesh, one material and embedded base color, metallic/roughness and normal textures. Preflight checks proportions and flags low crossings between legs. Inspect hands and shorts visually.
3. Set landmarks in metres at the 1.84 m reference height. The six `arm_y` and `arm_depth` samples follow X at shoulder, 0.36, elbow, 0.70, 0.817 and 0.925. The six `leg_x` samples follow Y at 0, 0.156, 0.35, knee, 0.67 and 0.835. `foot_yaw` uses radians. `clearance` sets the minimum outward component of the upper arm.
4. Use `split` only for joined legs. Measure crotch and hem heights and tune the fade using the nearest existing profile. The repair assumes a closed mesh and samples nearby fabric and skin. Inspect the inner thigh seams and foot spacing after import.
5. Choose a gait and root scale. Measure walk and run speeds from the planted sole in metres per second. The shipped speeds and `sourceHeightM` in GLB `asset.extras` include root scale once. For another height, multiply those speeds by the ratio of target height to source height.

## Verification

Each build welds and reduces the sculpt to about 49,000 triangles before leg repair, retains full-size textures, strips leading JPEG APP1/APP2 segments without recompressing the image, and fits the 65-joint settler rig. Validation decodes all three textures, checks the joint hierarchy, skin weights, clip timing and loop closure, then samples all five animations in Blender at 24 fps. Floor contact applies to idle, walk and run. Jump and fall are airborne clips.

Review turns, footwear, hats, hands, lighting and frame rate in the village before shipping. Fused fingers and separate clothing need art work. A different skeleton or nonhuman limb arrangement needs its own rig and animation pass.
