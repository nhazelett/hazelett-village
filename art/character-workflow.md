# Character art workflow

Use this for a new face, hair, facial animation or a body fit. Nick approved **Ridge 02** on December 13, 2026. Its neutral pose has a closed mouth and the lower jaw follows the stubble. Keep the exact original and use a new working copy for each study. The private study is a quality reference. Production decisions stay with Nick and Fable.

## Start from a known copy

The private project folder is `Character-Workflow` next to the game workspace. Keep the master ZIP, the source texture, personal references and exports outside the public repository. If the folder is absent, get the private master from the project owner before claiming a match. The archive is called `Ridge-02-Master.zip` and its SHA-256 is `05459ecdb242285616433f51afaf1093e4183b2e067989bea8b303f6e9167772`.

Extract it separately. From the extracted master root, run the following with Python 3.13, NumPy 2.5.5 and bpy 5.3.0. The comparison script also uses Pillow.

```powershell
python verify.py --rebuild --new ../NextCharacter
```

This checks the manifest, rebuilds in a temporary folder and makes a new working copy at an unused path. Use the Kit recipe for rebuilding. The exact Swept style was fitted against `input/swept_fit.dat` before the jaw revision. Rebuilding that style on the later skull changes its files. Use the archived PNG bytes in `frontier.dat` for an exact match. A prompt alone cannot recover them.

## Build and review

1. **Set the target.** Record provenance, rights and the features Nick wants preserved. A single front view leaves the side and back uncertain. Mark those assumptions. Record third-party credits in the study. Check rights before importing any production art.
2. **Sculpt the bald head.** Compare front, three-quarter, profile, crown and back in neutral clay. Fit eye sockets, brow, bridge and tip, lips, chin, jaw and neck before adding color. Use a real mesh change when the silhouette is wrong. Keep the eye surfaces, lash placement and mouth closure in sync with the sculpt.
3. **Fit the skin.** Use a straight-on, evenly lit, neutral, bare-scalp color reference. Preserve eyebrows, stubble and distinguishing marks. Match the irises, nose base, lips and beard boundary. Inspect under reversed light. Keep texture bytes, landmark values, units, vertex order and the sculpt script with the signed-off version.
4. **Fit hair separately.** Use the untextured head guide in metres, Y up, face toward +Z. Preserve the origin. Export only the new style, place its GLB or scene in the working project's `lab/styles` and reimport in Godot. Swap bald, Swept, new style, then bald again. Check roots, temples, crown, behind ears and nape during head turns. Brows, lashes and stubble belong to the face. A different skull needs a fresh fit. Check one style before starting a batch.
5. **Animate from neutral.** Store an unmodified rest pose. Animate gaze, lids and lashes together, then brows, cheeks and closed lip corners. Let the eyes lead the head. Layer movement onto the player's existing skeleton once. Check the neck seam and collar through idle, walking and turns. Test with and without hair. Keep the neutral comparison available.
6. **Capture evidence.** Use the pinned Godot version, same camera and same lights. Ridge's portrait is 900 × 960, orthographic height 0.334 m, yaw 6°, tilt −1.8°. Check the lip seam, scalp, side profile and clay. For the unchanged kit run `--check`, `--shots`, then `python compare.py ../Ridge-02-Master/Approved/reference` from the working folder. See Kit/README.md for the full commands. Compare animation in its own neutral pose under matching conditions. Give Nick a JPEG, short MP4 and a tested Windows viewer.
7. **Keep approvals recoverable.** Make only the requested revisions. On approval, version the source, exact inputs, credits, references, build, tests and hashes together. Reopen the archive and reproduce the result before starting another copy. Keep the previous approval.

## Moving into the game

The player path is `game/world/player.tscn` → `game/world/settler_visual.gd` → `game/characters/settler.glb`. Check the current rig and appearance code before fitting. Avoid drawing both the original head and the replacement. Keep the camera, controls, body, outfit and existing movement clips usable. Test different frames and extremes of scale, shadows, distance and eight-player rendering cost.

An art preview is separate from a playable feature. Use the current milestone and review process for integration. Apply existing appearance IDs, validation, host authority, versioned event logging, save/reload and multiplayer tests to player choices. Demonstrate four clients agree after rejoining, run the full CI suite and attach logs. Do not send per-frame cosmetic movement as player actions.
