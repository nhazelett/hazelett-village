# A5 Meshy cast in the first evening (v0.4.3)

Visual swap only. No mission, save or network changes. Bump the version to 0.4.3.

## Nick's 5-minute test
1. Start a fresh world. The Mayor's wagon rolls in pulled by a real walking ox (legs moving, not sliding).
2. Old Bramble and Clem look like their concept sheets (docs/characters/old-bramble.png, clem-dooley.png): Meshy models, not the recolored settler.
3. Bramble sits on the bench strumming a real banjo; Clem plays a real fiddle with a bow. Hands stay on the instruments while playing.
4. Bramble still walks, sits, snores and talks exactly as in v0.4.2.
5. The request board is the new roofed board with the little bell.
6. Frame rate on Nick's laptop stays where it was (log the median frame time like M4.1).

## Assets (already on main, see game/art/meshy/README.md)
- characters/bramble.glb, clem.glb: single skinned mesh, Mixamo bone names (`mixamorig:Hips` etc.), 28 joints, A-pose, no clips.
- characters/ox.glb: quadruped rig with a `Walking` clip.
- props/banjo.glb, fiddle.glb (no bow), wagon.glb, request_board.glb.
- Exports are normalized to about 1 m on the longest side. Target sizes are in the README.

## Build notes
- Write one shared helper (e.g. `game/characters/meshy_humanoid.gd`) that loads a Meshy Mixamo character, maps its skeleton with a Godot `BoneMap` to `SkeletonProfileHumanoid`, and plays the Quaternius Universal Animation Library clips the settler already uses (Idle, Walk, Sit, plus whatever the evening uses). Prefer import-time retargeting (`.import` settings with the BoneMap, so clips are shared by name). M4.6's Mayor and every later villager will reuse this helper, so keep it generic: `setup(glb_path, height_m)`.
- `musician.gd`: replace the settler + hat/hair/skirt primitives with the Meshy model. Keep the procedural playing motion, but drive it from humanoid profile bone names so it works on both rigs. Attach banjo/fiddle to the right hand/chest with a BoneAttachment3D and tune offsets so the instrument sits naturally. Keep the code-made bow for Clem (thin dark stick + pale hair line), held in the right hand.
- Delete the now-unused primitive costume code; don't leave dead branches.
- `evening_props.gd wagon()`: replace the primitive wagon with wagon.glb, the ox in front with a simple yoke beam. Play `Walking` while the wagon moves, scaled to ground speed; idle (stop at frame 0 or slow breathing bob) when parked. Wheels: if the wheel can't be separated, skip spinning, that's fine.
- Request board: swap the mesh, keep its collision footprint and the M4.5b reserved-footprint rules.
- Materials: keep Meshy's baked color texture, set roughness ~0.9, metallic 0, so they sit in the dusk lighting like the cabin kit. If textures are 2k, set import to compress (VRAM) and allow mipmaps; downsizing props to 1k is fine.
- If Bramble or Clem look visibly wrong after retargeting (twisted wrists, collapsed shoulders), fix with per-bone rest adjustments in the helper, don't fall back to the settler.

## Tests
- GUT: helper loads each of bramble/clem/mayor, finds a Skeleton3D, maps Hips/Head/LeftHand/RightHand, plays Idle without errors.
- GUT: ox has the `Walking` clip and the wagon scene instantiates.
- Existing first-evening tests still pass.
- Screenshot to /screens: Bramble + Clem playing at the fire at dusk, and the wagon with ox.
