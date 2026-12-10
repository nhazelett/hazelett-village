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

## Wave 2 (2026-12-10): sessions 2-5 cast

| File | What | Triangles | Rig | Meshy task |
|---|---|---|---|---|
| characters/hazel.glb | Hazel, farmer | 8,291 | Mixamo humanoid, 28 joints, no clips | rig 01a25e0c-92fd-77ce-a4d8-7c2c03c9cd45 (model 01a25e06-b2a6-7235-9e2d-0656efe7a3a4) |
| characters/mags.glb | Mags, cook (horned beast-folk) | 8,426 | Mixamo humanoid, 28 joints, no clips | rig 01a25e0a-8bc7-7321-b302-c46efd4b1448 (model 01a25e06-b956-76ae-ba2a-fecd7ec6009f) |
| characters/tobin.glb | Tobin Ashgrove, dwarf smith | 8,370 | Mixamo humanoid, 28 joints, no clips | rig 01a25e0a-8ede-707d-b348-14eda1931144 (model 01a25e06-c06e-7337-92f0-40aa2c42b91e) |
| characters/wren.glb | Wren, elf hunter | 8,370 | Mixamo humanoid, 28 joints, no clips | rig 01a25e0f-1506-7694-bf0a-09f0e968d5d6 (model 01a25e06-c6df-715a-a180-70164d919ee5) |
| characters/buttons.glb | Buttons, Hazel's goat | 5,254 | Meshy quadruped, 47 joints, `Walking` clip | rig 01a25e0b-e293-77ef-a726-bb5bbad8953a (model 01a25e06-ce02-7488-8f35-35cbc518c30d) |
| characters/soot.glb | Soot, Tobin's orange cat | 4,116 | Meshy quadruped, 47 joints, `Walking` clip | rig 01a25e0a-9203-7122-80a9-ea8c10bb10b2 (model 01a25e06-d154-7384-9b82-8490c573bcbb) |
| characters/pip.glb | Pip, Wren's owl (perched; animate with a simple bob/head turn in code) | 3,162 | none | 01a25e06-d688-712b-aa8b-641f8fb1fbb0 |
| props/drum.glb | Mags' hand drum | 1,841 | none | 01a25e07-3cf9-71d9-bc6e-9dd413cd4efe |
| props/bass.glb | Tobin's upright bass (no bow) | 2,629 | none | 01a25e07-455a-7391-a861-bcfc661a0355 |
| props/whistle.glb | Wren's tin whistle | 1,042 | none | 01a25e07-4898-739a-ad01-e2070a01f8c4 |
| props/cart_kitchen.glb | Mags' cart-kitchen | 6,871 | none | 01a25e07-4d5c-727e-90bb-d29a99a32226 |

Scale: Hazel ~1.68 m, Mags ~1.6 m (wide), Tobin ~1.35 m (dwarf, stocky), Wren ~1.8 m; Buttons ~0.8 m at shoulder, Soot ~0.3 m, Pip ~0.3 m; drum ~0.45 m across, bass ~1.8 m, whistle ~0.32 m, cart-kitchen ~2.4 m tall.

## Wave 3 (2026-12-10): Whisperwood, nature, weapons

| File | What | Triangles | Rig | Meshy task |
|---|---|---|---|---|
| creatures/thornling.glb | Thornling (bramble ball, glowing eyes). Animate in code: bounce/skitter, squash on hit | 4,453 | none | 01a25e1c-7c9e-73d7-ab01-249beeedbc0d |
| creatures/mossback.glb | Mossback (bark boar) | 8,558 | Meshy quadruped, 83 joints, `Walking` clip | rig 01a25e21-ba5f-73d4-85c3-a9b418b39c21 (model 01a25e1c-8002-72c1-99c0-8a8169868a9d) |
| creatures/wisp_lantern.glb | Wisp Lantern (floating lantern, teal flame: add emissive + OmniLight in code) | 1,650 | none | 01a25e1c-8402-7530-a4f2-3ddfa6a388f4 |
| creatures/old_stump.glb | The Old Stump boss. Unrigged: animate with code sway/stomp for now; rig later if needed | 12,387 | none | 01a25e1c-8770-7385-a337-12890d123f11 |
| nature/pine.glb | Pine tree (chop: tip + fade in code; swap to cut_stump) | 1,610 | none | 01a25e20-1ac8-70de-b63b-5462f4046b35 |
| nature/oak.glb | Oak tree | 2,719 | none | 01a25e1c-8c26-731c-94b7-b5935c69df3d |
| nature/cut_stump.glb | Cut stump left after chopping | 1,086 | none | 01a25e1d-31c5-7110-ac40-24a0855de174 |
| nature/boulder.glb | Mineable boulder with moss + ferns | 1,533 | none | 01a25e1d-2ba6-76be-9154-eac4a82b09d7 |
| weapons/sword.glb | Village sword (Tobin's name-etched starter) | 868 | none | 01a25e20-1f5e-779c-999f-fe1296ae1898 |
| weapons/shield.glb | Round oak shield | 842 | none | 01a25e20-229f-7420-8420-39ee0307cede |
| weapons/great_axe.glb | Great axe | 880 | none | 01a25e20-2640-7327-b480-96e110fccfc9 |
| weapons/spear.glb | Spear with tassel | 636 | none | 01a25e20-29aa-757a-93ac-c31bd0e37e02 |
| weapons/bow.glb | Longbow | 854 | none | 01a25e20-2d8c-75be-881c-64e4adb1d18c |
| weapons/greatsword.glb | Greatsword (slab blade) | 824 | none | 01a25e20-30e4-7608-93c9-06dacd526c67 |
| weapons/staff.glb | Gnarled staff with crystal | 1,086 | none | 01a25e20-352f-73c3-a160-d1f0a3a0ef63 |

Scale: Thornling ~0.6 m, Mossback ~1.3 m at shoulder, Wisp Lantern ~0.7 m, Old Stump ~5 m tall; pine 8-12 m (vary), oak ~7 m, cut stump ~0.6 m, boulder ~1.6 m; sword ~0.9 m, shield ~0.7 m across, great axe ~1.4 m, spear ~2.2 m, bow ~1.5 m, greatsword ~1.7 m, staff ~1.7 m.

## Wave 4 (2026-12-10): sessions 7-10 + Ambrose

| File | What | Triangles | Rig | Meshy task |
|---|---|---|---|---|
| characters/mort.glb | Mort Grubb, miner (rough look, sweet soul) | 8,430 | Mixamo humanoid, 28 joints, no clips | rig 01a25e22-f2ec-7193-a281-485900a3b7af (model 01a25e20-e3bc-70e4-87d7-8fc0f82ebcc7) |
| characters/gus.glb | Gus Holloway, stable keeper | 8,475 | Mixamo humanoid, 28 joints, no clips | rig 01a25e22-f639-7759-a13f-ff2c707fcad7 (model 01a25e20-ec67-7696-a4cd-9053ea9ac907) |
| characters/fen.glb | Fen Quill, fox tailor | 7,925 | Mixamo humanoid, 28 joints, no clips | rig 01a25e22-f93e-733c-970e-07798eb83095 (model 01a25e20-f4da-7159-a6ef-15f5d1a4cabf) |
| characters/hamish.glb | Hamish Pike, opera butcher | 8,412 | Mixamo humanoid, 28 joints, no clips | rig 01a25e22-fcd4-74c7-961b-3e6135754686 (model 01a25e20-fbfb-722a-8f96-03b0d3712a1d) |
| characters/ambrose.glb | Ambrose Thistlewick, wandering wizard | 8,185 | Mixamo humanoid, 28 joints, no clips | rig 01a25e23-0011-7753-8e92-9fbcade9b469 (model 01a25e21-0314-7728-9364-36494e6e7ba5) |
| characters/duchess.glb | Duchess, Gus's goose (waddle in code) | 3,155 | none | 01a25e21-0a44-704a-a900-d033c52668ee |
| characters/pony.glb | Highland pony | 6,407 | Meshy quadruped, 65 joints, `Walking` clip | rig 01a25e23-0359-7401-9ba8-0ec5adc37f7e (model 01a25e21-0e25-71ff-bb2f-bad05d8635d8) |
| characters/donkey.glb | Donkey | 5,803 | Meshy quadruped, 50 joints, `Walking` clip | rig 01a25e23-06d3-7613-b057-28b727804d85 (model 01a25e21-bd69-7318-a33d-f8590919f431) |
| characters/tortoise_tower.glb | Ambrose's giant tortoise with tower (walk clip not offered; slow code plod) | 14,602 | Meshy quadruped, 33 joints, no clips | rig 01a25e23-0a56-7400-8119-e65e3558d246 (model 01a25e21-11e7-7597-98f6-3c42f9e64143) |

Scale: Mort ~1.95 m (big), Gus ~1.75 m, Fen ~1.7 m, Hamish ~1.7 m (stout), Ambrose ~1.7 m; Duchess ~0.8 m, pony ~1.3 m at shoulder, donkey ~1.2 m, tortoise ~3 m tall with tower.
