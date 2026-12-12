# Animation Studio

An isolated Godot 4.6.1 review scene for a local cast. The shipping game keeps its ordinary entry point and shared animations. The studio reads the current villager scripts from the test checkout. The December Windows evaluation copy used the combined Clem and Hale revisions from #128 and #129. Earlier game versions show the corresponding earlier performances.

## Run it

1. Use a clean test checkout. Stage the repository's tests under `game/tests` as in the existing CI workflow. Keep this copy out of version control.
2. Import `game` using the pinned Godot editor. Set `HV_CHARACTERS` to a private folder with the eight rigged GLBs. Without the folder, the three villagers still work.
3. Run `godot --path game res://tests/network/animation_studio/studio.tscn` on a machine with graphics. Prefer a window at least 1280 by 720. The standalone study reads `Characters` next to its executable by default. For an isolated local Windows export, use a test copy with this scene as its main scene and all game resources, including the music maps and face JSON.

Core names follow `HV_M_Lean.glb` through `HV_F_Petite.glb`. The [Blender pipeline](pipeline/README.md) checks the original sculpts and builds these files. Keep all GLBs, private reports and exported binaries local. To compare a revision with a baseline, put an additional trusted GLB under `Characters/Takes` with a short, distinct filename. It needs one skeleton, one animation player and at least one named action. The studio reads the calibrated speed and height fields from new exports. Latest generation profiles use the same native height scale as the supplied review models. Fallbacks for older exports are in studio.gd.

## Review

Solo selects a rig and action. Compare runs both on the same time in seconds with A setting the playback range. A shorter B repeats. Lineup aligns each settler by percentage of the same action. Gait changes is a repeatable exercise using stand, walk and run with a 240 ms blend. It tests the imported poses without changing player movement. Jump and fall are displayed above the platform without controller travel. The performers use their real instrument solver, face projection and song clock. Isolated samples deliberately reset crossfade history, blink timing and breathing. They do not reproduce multiplayer transitions or collisions.

Use the mouse to inspect the figures. Space toggles play. Arrow keys move a frame. Square brackets set a loop. H hides controls. Music plays at normal speed with Sound on. Mark spot, click the image, type a note and press Ctrl+S. Reports opens the local folder. Open frame restores the paired JSON with the same actors and clips. A saved frame contains configuration and a screenshot, not a copy of the models. Review with the same version of the assets.

## Clem’s movement

With the performance scripts from #128, select Clem as the first actor. **Compare original** keeps two copies on one clock. A uses zero strength and B uses the current mood and strength. **Replay cue** loops 36.5–48.5 seconds of *Two Old Friends* at normal speed. Enable **Sound** to hear both parts. Use **Full** to leave the loop. Older game checkouts skip the movement controls.

Auto responds to the score. Quiet softens the accents. Bright lifts them. Focused keeps the player's attention on the instrument. The slider blends the character layer between zero and full strength. Saved frames include the mood, strength and comparison switch. Older frames open with the layer off. Each reported check in a comparison identifies the take.

The studio accumulates the seated animation time at 60 Hz using the score's actual rest rules. A held bow should be stationary on a short rest even when dragging the timeline backwards. After lowering, the seated animation can move again. Look for consecutive frames on either side of a hold, especially around 50.48 s.

## Checks

Check clip evaluates the visible actors at 60 Hz and writes JSON. In Compare the check covers the time common to the takes. Next jumps to a flagged sample. All runs every installed primary build on the five actions and the blend, all villager clips, and additional takes. A report distinguishes available measurements from unsupported checks. Warnings are intervals for visual inspection. A heel roll, a gesture or an estimated contact speed can generate a flag.

- Foot checks use the lowest skinned vertex, then follow that material point until release. They use a level floor and estimated straight-line travel. Airborne poses, the blend exercise and motions with an unknown ground speed skip floor checks.
- Torso checks use the actor's guard where available, otherwise a fitted spine approximation. The hand test measures rotation between samples. A musician's wrist is compared with its requested target. The face check measures the portrait projection against the source-pose reference where provided. It cannot evaluate the artistic quality of a smile.
- The field hat and lantern are temporary fit references. The current external figures have sculpted hair and clothing. Nothing in this scene edits a rig or persists equipment to a character.

## Repeatable local jobs

For a development run, set `HV_STUDIO_JOB` to one of the following and `HV_FRAMES` to a new private output directory. Use a graphical viewport with the eight standard rigs and a separate output directory for each run. Clear the environment variables after the job.

| Job | Output |
| --- | --- |
| actorproof | Requires #128. Checks all moods, zero strength, replay and restoring new and old frames. Captures both takes |
| person | Includes actorproof and renders 720 consecutive comparison frames at 60 fps starting at 36.50 s |
| proof | Checks audio, action changes, repeatable camera and marker restoration, timeline, props, all eight builds, and captures labeled PNGs |
| batch | Writes the combined cast measurements and exits. Pose warnings are reported separately from runtime errors |
| benchmark | Measures one and eight visible figures after 30 warmup frames over 180 rendered frames. Disable vsync for this run |
| reel | Writes 480 review JPEGs intended for 30 fps |

The GUT cases in `tests/test_motion_audit.gd` exercise the measurements without needing artist assets. Run the eight Python tests from the pipeline directory. A release check also inspects the graphics log for script, resource and image errors, verifies the check count, and reopens a saved frame from an extracted copy.
