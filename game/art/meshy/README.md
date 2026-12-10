# Meshy wave 1 models

Made by Claude with Meshy (Nick's paid Ultra plan, private commercial license) on 2026-12-10.
Each model is one mesh with one baked color texture (meshy-7 texture). Source reference images are in `art/meshy/refs/`; contact sheets in `art/meshy/cast.png` and `art/meshy/props.png`.

| File | What | Triangles | Rig | Meshy task |
|---|---|---|---|---|
| characters/bramble.glb | Old Bramble, banjo player | 8,374 | Mixamo humanoid, 28 joints, no clips | rig 01a25dde-5040-7353-9efb-9eb31a4afe2e (model 01a25ddb-e1de-7400-9a3a-859997946392) |
| characters/clem.glb | Clem Dooley, fiddler | 8,498 | Mixamo humanoid, 28 joints, no clips | rig 01a25dde-54b6-73b1-a6f6-a2dd8dad765d (model 01a25ddb-d41c-7598-94f9-fb15cd4ce54b) |
| characters/mayor.glb | Mayor Barnaby Hale | 8,126 | Mixamo humanoid, 28 joints, no clips | rig 01a25dde-5ae1-7332-8e53-fb673b2ed008 (model 01a25ddb-db4f-755c-9512-b460adb17adf) |
| characters/ox.glb | Wagon ox | 6,034 | Meshy quadruped, 39 joints, `Walking` clip | rig 01a25de3-06aa-72ac-ab2b-d9673b28550b (model 01a25de1-b15d-76ab-a147-015b2586798e) |
| props/banjo.glb | Bramble's banjo | 1,968 | none | 01a25ddd-6185-7724-b0a6-bc236c3f57ae |
| props/fiddle.glb | Clem's fiddle (no bow; make a simple bow in code) | 2,584 | none | 01a25de0-6438-7156-9a77-3288a5441be0 |
| props/wagon.glb | Mayor's covered wagon with bunting | 5,772 | none | 01a25ddd-6adc-77c4-8a99-621b99621b2c |
| props/request_board.glb | Roofed request board with bell | 2,903 | none | 01a25ddd-703f-7181-89ba-671418ea06c4 |
| props/garden_bed.glb | Raised 2x2 m garden bed with sprouts + plant tag (mission 3 piece) | ~2,500 | none | 01a25df7-d140-7596-8c75-ac2803a2c6ab |
| props/homestead_marker.glb | Homestead flag + mailbox + name plank | 2,682 | none | 01a25de1-b62d-755f-8d67-31c46012b9dd |

Scale: Meshy exports are normalized to about 1 unit on the longest side. Scale in Godot: people ~1.75 m (Bramble a bit stooped ~1.65 m), Mayor ~1.8 m, ox ~1.6 m at shoulder, wagon ~2.4 m tall, board ~2.2 m, marker ~1.4 m, garden bed 2 m square x ~0.55 m tall, banjo ~0.95 m, fiddle ~0.6 m.

Humanoid clips: the characters have Mixamo bone names. Retarget the Quaternius Universal Animation Library clips already in the game through Godot's humanoid BoneMap / SkeletonProfileHumanoid.
