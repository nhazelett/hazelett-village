# Meshy wave 1 models

Made by Claude with Meshy (Nick's paid Ultra plan, private commercial license) on 2026-12-10.
Each model is one mesh with one baked color texture (meshy-7 texture). Source reference images are in `art/meshy/refs/`; contact sheets in `art/meshy/cast.png` and `art/meshy/props.png`.

| File | What | Triangles | Rig | Meshy task |
|---|---|---|---|---|
| characters/bramble.glb | Old Bramble, banjo player | 8,374 | Mixamo humanoid with fingers (66 joints, mixamo_fingers.tres), no clips | rig 01a26725-18e7-77d6-aa8b-a674c13f6a20 (old 28-joint rig 01a25dde-5040-7353-9efb-9eb31a4afe2e) (model 01a25ddb-e1de-7400-9a3a-859997946392) |
| characters/clem.glb | Clem Dooley, fiddler | 8,498 | Mixamo humanoid with fingers (66 joints, mixamo_fingers.tres), no clips | rig 01a26725-1c1f-773a-9462-3d2539e06fa4 (old 01a25dde-54b6-73b1-a6f6-a2dd8dad765d) (model 01a25ddb-d41c-7598-94f9-fb15cd4ce54b) |
| characters/mayor.glb | Mayor Barnaby Hale | 8,126 | Mixamo humanoid with fingers (72 joints, mixamo_fingers.tres), no clips | rig 01a26725-14f8-75a7-8539-1f90564aaaa8 (old 01a25dde-5ae1-7332-8e53-fb673b2ed008) (model 01a25ddb-db4f-755c-9512-b460adb17adf) |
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

## Wave 5 (2026-12-10): mounts, farm animals, companions, Hearth decor and food

Contact sheets: `art/meshy/animals_mounts.png`, `art/meshy/hearth_decor.png`; references `art/meshy/refs/w5_*.jpg` (mounts from `docs/concepts/mount-lineup.png`, the rest text-to-image).
Textures: props, food, birds, cats, dogs, lamb and calf were re-encoded to 1024 px JPEG to keep the repo small (about 0.2-0.6 MB each). Mounts, cow and sheep keep Meshy's 2k texture.

| File | What | Triangles | Rig | Meshy task |
|---|---|---|---|---|
| mounts/horse.glb | Chestnut riding horse, saddled | 7,707 | Meshy quadruped, 63 joints, `Walking` clip | rig 01a25e44-cf8b-7288-a22f-02f01669de17 (model 01a25e43-171a-74f2-80c7-5f6fb944c33c) |
| mounts/elk.glb | Mossy elk, saddled | 9,507 | Meshy quadruped, 72 joints, `Walking` clip | rig 01a25e3d-09e9-7699-89c3-ca3c68e3cc69 (model 01a25e39-6977-702c-8a5e-fd6cde4dfbaf) |
| mounts/fireelk.glb | Fire elk (elemental variant), saddled | 9,482 | Meshy quadruped, 60 joints, `Walking` clip | rig 01a25e3d-152d-70be-b17c-838cde2f4acd (model 01a25e39-7a1f-732d-a96e-b78f552f701d) |
| mounts/bear.glb | Brown bear, saddled | 8,423 | Meshy quadruped, 39 joints, `Walking` clip | rig 01a25e3d-0cbe-7441-9af6-8f4cfe4c276d (model 01a25e39-6cef-712a-ac72-823fc2180a11) |
| mounts/ram.glb | Mountain ram, saddled | 8,451 | Meshy quadruped, 49 joints, `Walking` clip | rig 01a25e3d-12b7-7617-85a8-d7d1c6077c13 (model 01a25e39-7528-77c5-9a5b-5ff4aa1c576a) |
| mounts/redfox.glb | Giant red fox, saddled | 8,430 | Meshy quadruped, 42 joints, `Walking` clip | rig 01a25e3d-0f98-750a-8682-2786de81c438 (model 01a25e39-70c9-70e2-9a20-80735817b902) |
| mounts/frostfox.glb | Frost fox (elemental variant), saddled | 8,295 | Meshy quadruped, 48 joints, `Walking` clip | rig 01a25e3d-17e7-7405-8218-9d771e1029c6 (model 01a25e39-7f6d-71f9-a0bc-b64f43677a94) |
| animals/cow.glb | Dairy cow with bell | 5,244 | Meshy quadruped, 55 joints, `Walking` clip | rig 01a25e3d-1a90-704a-b860-5947eb8b87a9 (model 01a25e39-8527-7409-8b0b-a2da47364dea) |
| animals/calf.glb | Calf | 4,208 | Meshy quadruped, 36 joints, `Walking` clip | rig 01a25e3d-1dd9-7461-ac71-87c7aef9ffd4 (model 01a25e39-89fd-73c0-a76f-7d01b1c014d9) |
| animals/sheep.glb | Sheep | 5,261 | Meshy quadruped, 37 joints, `Walking` clip | rig 01a25e3d-206a-703f-a109-855bf8b55ab5 (model 01a25e39-8ed4-73de-b0a9-450fe5cdffb3) |
| animals/lamb.glb | Lamb | 4,174 | Meshy quadruped, 49 joints, `Walking` clip | rig 01a25e3d-2313-75f9-8f49-bd3dd240a110 (model 01a25e39-93bb-73e4-9671-d5228cb666bf) |
| animals/chicken.glb | Hen (animate bob/peck in code) | 2,628 | none | 01a25e39-96b2-7579-9389-523f4d2715a2 |
| animals/chick.glb | Chick (hop in code) | 1,534 | none | 01a25e39-99f2-74a2-8e20-cef3d180d402 |
| animals/duck.glb | Duck with little hat and satchel (waddle in code) | 2,622 | none | 01a25e39-9d9c-751b-9cc3-89125f41f173 |
| animals/village_dog.glb | Shaggy village dog, red bandana | 5,275 | Meshy quadruped, 31 joints, `Walking` clip | rig 01a25e3d-25e0-74ed-9372-d5e5867e0d91 (model 01a25e39-a0c7-733d-80cc-aaa7633d107c) |
| animals/dog_collie.glb | Companion collie | 4,721 | Meshy quadruped, 40 joints, `Walking` clip | rig 01a25e3d-28d9-726f-9aa6-963229da819c (model 01a25e39-ab63-7083-92f2-8a963355ee2a) |
| animals/dog_terrier.glb | Companion terrier | 4,124 | Meshy quadruped, 29 joints, `Walking` clip | rig 01a25e3d-2ba3-73a2-ad89-ba2bc818772e (model 01a25e39-af45-7591-a3ee-c7cf1f06948d) |
| animals/cat_tabby.glb | Companion tabby cat | 4,097 | Meshy quadruped, 33 joints, `Walking` clip | rig 01a25e3d-2e71-729a-9a6e-9bb76cd2ed4e (model 01a25e39-b2c7-7535-9af1-b3e6e1115e85) |
| animals/cat_black.glb | Companion black cat | 4,212 | Meshy quadruped, 40 joints, `Walking` clip | rig 01a25e3d-310a-7596-a7b8-5bdd0559b1ec (model 01a25e39-b78a-7362-b1c1-6ac5a29640ad) |
| decor/string_light_post.glb | Post with hook for string lights (run the light strings between posts in code) | 2,060 | none | 01a25e3b-6495-74af-a76b-3afb3c5f391f |
| decor/firefly_jar.glb | Firefly jar (glass came out opaque: give it a translucent glass material + firefly particles in code) | 1,028 | none | 01a25e3b-6818-77ae-91d0-1fb75c664bec |
| decor/flower_bed.glb | Flower bed | 2,584 | none | 01a25e3b-6bce-77ec-aaa1-2abf33d08441 |
| decor/roasting_stick.glb | Roasting stick with marshmallow | 880 | none | 01a25e3b-708f-7779-a6cb-085693aa4f0f |
| decor/feast_table.glb | Long feast table | 2,127 | none | 01a25e3b-73d5-7513-bfd5-50751a718867 |
| decor/storyteller_chair.glb | Storyteller rocking chair | 3,191 | none | 01a25e3b-7768-7168-8232-03b3b634c054 |
| decor/memory_board.glb | Memory board with keepsakes | 2,995 | none | 01a25e3b-7b9e-717c-9cb4-8e77c793252f |
| decor/banner_pole_bell.glb | Banner pole with bell | 2,106 | none | 01a25e3b-7f6f-74ad-8f48-04c4fc6dac1b |
| decor/wish_tree.glb | Wish tree with ribbons | 4,348 | none | 01a25e3b-8272-7655-abd1-2cbfb4e07ba6 |
| decor/sky_lantern.glb | Sky lantern (emissive in code) | 1,057 | none | 01a25e3b-864f-7259-976b-1fe9accf3262 |
| decor/telescope.glb | Telescope on tripod | 1,968 | none | 01a25e42-be1a-7279-ba9a-3f4009d93bbc |
| decor/stargazing_blanket.glb | Stargazing blanket + pillows | 2,034 | none | 01a25e3b-8d1d-7073-8f02-e4da7523eaf6 |
| decor/braided_rug.glb | Round braided rug | 1,326 | none | 01a25e3b-90ed-72d7-ba68-7020a4b6dc7e |
| decor/floor_cushions.glb | Stack of floor cushions | 2,162 | none | 01a25e3b-94d8-7618-9caf-ff1d390da1ff |
| decor/wagon_wheel_chandelier.glb | Wagon-wheel chandelier (add point lights at the 6 lanterns) | 2,879 | none | 01a25e3b-988d-7618-9095-fc16192bf2f1 |
| decor/shop_shelf.glb | Empty shop shelf (living shops place goods on it) | 1,552 | none | 01a25e3b-9d36-73cd-90d2-8cefc113d5e2 |
| decor/hay_bale.glb | Hay bale | 1,505 | none | 01a25e42-91c9-7474-8f8c-5b7c3d70da0c |
| decor/log_bench.glb | Split-log bench | 1,258 | none | 01a25e3b-ae66-76e8-ad06-ed4e13d8d826 |
| food/apple_pie.glb | Apple pie | 1,523 | none | 01a25e3b-a0c6-731b-99c8-91ab393793d1 |
| food/stew_pot.glb | Stew pot | 1,596 | none | 01a25e3b-a45c-729a-a5a1-0abd7b5fe043 |
| food/bread_loaf.glb | Bread loaf on board | 1,071 | none | 01a25e3b-a79c-743d-99df-c9704283c2fa |
| food/sausages.glb | Sausages on plate | 973 | none | 01a25e3b-ab1f-75d3-81fc-614c367474b4 |

Scale: horse ~1.6 m at shoulder, elk and fire elk ~1.8 m at shoulder (~3 m to antler tips), bear ~1.5 m at shoulder, ram ~1.3 m, red fox and frost fox ~1.3 m (mount-sized); cow ~1.4 m, calf ~0.9 m, sheep ~0.9 m, lamb ~0.55 m, hen ~0.4 m, chick ~0.12 m, duck ~0.45 m, village dog ~0.7 m, collie ~0.55 m, terrier ~0.35 m, cats ~0.3 m. String-light post ~2.8 m, firefly jar ~0.25 m, flower bed 1.2 x 0.7 m, roasting stick ~1.1 m, feast table ~3 m long, storyteller chair ~1.2 m, memory board ~2 m, banner pole ~3.5 m, wish tree ~3 m, sky lantern ~0.6 m, telescope ~1.6 m, blanket ~2 m square, rug ~1.8 m across, cushions ~0.6 m, chandelier ~1.2 m across, shop shelf ~1.8 m, hay bale ~1 m long, log bench ~1.8 m; pie ~0.25 m, stew pot ~0.5 m, bread ~0.3 m, sausage plate ~0.3 m.

Mount saddles are part of each mount mesh. Meshy's quadruped skeletons use generic bone names (`joint_01`...) and differ per animal, so each animal uses its own `Walking` clip; extra clips (idle, run, canter, sit, sleep, wag tail, petted) are available from Meshy's quadruped animation library through `animate_model` on these rig tasks, 3 credits per clip, when a milestone needs them.

## Baxter, Ezgi and the firewood stack (2026-12-10)

All three were made by Nick in the Meshy 3D Agent (meshy.ai chat) on the same paid Ultra account. Baxter is Nick's real dog, built from a photo.

| File | What | Tris | Rig / clips | Meshy task ids |
|---|---|---|---|---|
| animals/baxter.glb | **Baxter**, the village dog: senior tan dog, white chest, floppy ears, gray muzzle | 5,199 | Meshy quadruped, 48 joints. Clips: `Walking`, `Idle`, `IdleAlt` (Meshy "dog_over"), `IdleSquat` (Meshy "dog_squat"), `WagTail`, `PettedSitting`, `PettedStanding` | textured model 29d405d4-4a91-51aa-a22f-ce6f12c46d64, rig 6703214d-56bd-4109-b247-7886108083be; clips 01a25fd8-34fe-7540-89a9-18d68d2585aa (squat), 01a25fd8-321e-77e0-874a-bcd1708a429e (over), 01a25fd8-383d-76e1-a93e-3e967a6036f6 (idle), 01a25fd8-3a98-774b-b975-dc3cc4a8a359 (wag), 01a25fd8-2e6b-779d-b7ec-d3f4b33d495c (petted sitting), 01a25fd8-3cf4-7750-8709-af9f36e88368 (petted standing) |
| characters/ezgi.glb | **Ezgi**, the prefab-home seller: long blonde hair, pink rose-print jumpsuit, sandals | 5,221 | Mixamo humanoid, 28 joints, no clips (retarget UAL like the rest of the cast) | model fddd0699-d665-55cb-b71b-df1f2cd98fb1, rig 01a25fdd-abaa-72d8-98a6-82aa5949fbfb |
| decor/firewood_stack.glb | Stacked split firewood | 8,337 | none | a9f3ea84-8d63-5926-adf1-6b85a0648bcd |

All seven Baxter clips share one mesh and skeleton and were merged into a single GLB. Textures re-encoded to 1k JPEG. Scale: Baxter ~0.6 m at shoulder; firewood stack ~1.2 m long.

**Baxter's role (Nick, decided):** he replaces the shaggy `village_dog` as THE village dog. He never goes on adventures or runs. At every bonfire night he trots to a player and lies/sits right beside them. During the day he lounges around the village (porch steps, sunny spots, under the feast table, by the Hearth), and his lounging spots grow as the village grows. Players can pet him (`PettedSitting` / `PettedStanding`). Never in danger, never hungry, never needs care.

**Ezgi's look is on purpose (Nick):** her outfit deliberately does NOT match the frontier style. She is a bit extravagant, a glamorous outsider. Do not restyle or tone her down. Texture re-encoded to 2k JPEG.

## Coralad (2026-12-10)

Nick designed Coralad (Corey's in-game lumberjack) in the Meshy Agent (posed, axe on shoulder: `art/meshy/refs/coralad_nick_original.jpg`). Claude turned that into an A-pose reference without the axe (`coralad_apose.png`) and a separate axe reference, then built both with the standard cast pipeline.

| File | What | Tris | Rig / clips | Meshy task ids |
|---|---|---|---|---|
| characters/coralad.glb | **Coralad**, lumberjack villager: snug red cuffed beanie, glasses, ginger beard, red/black buffalo plaid, suspenders, jeans, work boots | 8,397 | Mixamo humanoid, 28 joints, no clips (retarget UAL) | model 01a26013-8bca-7495-b464-aa3d18a86b9b, rig 01a26014-51c0-7341-9046-31e2221972e7 (v2: snug cuffed beanie; v1 hat puffed into a Santa hat) |
| weapons/coralad_axe.glb | Coralad's felling axe, ash handle, worn steel head | 1,596 | none | 01a2600a-a8fd-77d6-85c1-552e29d18d1b |

**Coralad's role (Nick, decided):** once unlocked he ALWAYS carries his axe (attach to right hand; rest on shoulder when idle/walking) and wanders the land chopping trees, delivering wood to the community stockpile so players never have to grind wood. Textures: body 2k JPEG, axe 1k JPEG. Scale: Coralad ~1.8 m, axe ~0.9 m long.

## Nick's batch 2 (2026-12-10): magic test objects, Bitten Moon, sky whales, Naming Pavilion

All made by Nick in the Meshy 3D Agent (meshy-7.1 high-poly), then remeshed by Claude with `remesh_model` (texture kept) and textures re-encoded to JPEG (1k; pavilion 2k). PBR: base color + normal + metal/rough. Contact sheet: `art/meshy/nick_batch_2.png`.

| File | What | Tris | Agent model -> remesh task |
|---|---|---|---|
| magic/test_match.glb | Ambrose test object: oversized match, ember cracks in the head (Destruction hint) | 800 | 600f94b9-b372-41fa-a1b9-d0e03cc164c7 -> 01a26081-d8f1-700c-821b-e3fdce9cedba |
| magic/test_whistle.glb | Ambrose test object: sleeping-fox bone whistle on cord (Summoning hint) | 1,500 | b0fbcef7-f9a0-4572-b5b3-84b8679f5eac -> 01a26081-db63-7680-adff-eec8d2c0d898 |
| magic/test_seed.glb | Ambrose test object: spiral seed with a sprout (Wild hint) | 1,200 | 43c3544e-7ec4-4add-8a5f-2ddd25a46a0b -> 01a26081-dcdb-7394-8530-f451ac3b156f |
| magic/test_candle.glb | Ambrose test object: crooked candle, wax drips run sideways/up (Trickery hint); unlit, add flame in code | 1,500 | 58370c9f-c895-466e-887d-cb82d046b29b -> 01a26081-df0b-76d2-a381-976f2f6da16a |
| decor/bitten_moon_charm.glb | Bitten Moon folk charm: carved crescent with a bite, sleepy eye, twine, bell, flowers | 1,526 | ad8c3099-888e-4f92-9933-67399c7f68e8 -> 01a26081-e0a4-77f3-af48-9b01c7412ab9 |
| creatures/sky_whale.glb | Sky whale (day wonder), static: swim via shader body wave + fin flap, slow drift | 4,000 | ffd5746d-7fa1-4cf9-887d-d4c09e82ec30 -> 01a26081-e239-71da-b314-da0de562b3ec |
| creatures/sky_whale_calf.glb | Sky whale calf, swims beside the adult | 3,000 | 066b9671-df4e-4600-a336-92414b9f174f -> 01a26081-e473-774e-b5b8-64920c719b1e |
| buildings/naming_pavilion.glb | Naming Pavilion: stone dais w/ steps + brass ring, 7 job pillars w/ emblems & banners, shingle roof, cupola, bell. Ceremonies (Naming Ceremony S6, specialty pick, festivals, Mayor announcements). Place on a reserved town-center lot | 20,000 | d522b883-0f36-4d5e-a631-fbe0931f7822 -> 01a26081-e66b-767f-b51d-c0f3ab6cfc6a |

Scale: match ~0.3 m, whistle ~0.12 m, seed ~0.08 m, candle ~0.18 m, moon charm ~0.25 m; sky whale ~25 m long, calf ~8 m; pavilion ~12 m across, ~10 m tall.

Lore notes: the Bitten Moon (sky moon has a bite out of it; villagers each tell a different tale, never answered). Ambrose's four objects secretly pick the player's magic school; he never says "magic" before the reveal.

## Test homes for Ezgi's catalog (2026-12-10)

First test of Meshy-made house shells (exterior only, no interior) to see if bought homes fit the village. Pipeline: nano-banana-pro reference picture -> image_to_3d meshy-t2.5 (smart topology) + meshy-7 texture -> 2k JPEG textures. Lesson: detail comes mostly from a rich, busy design picture; for buildings use meshy-t2.5 at target 30000 (a 30k remake of the plain log cottage looked about the same as 8k). Normalized ~1 m; scale in Godot (about 5-7 m footprint). Reference sheet: `art/meshy/refs/test_homes_refs.jpg`, contact sheet: `art/meshy/test_homes_sheet.jpg`.

| File | What | Tris | Task id |
|---|---|---|---|
| buildings/home_townsfolk_log.glb | Townsfolk log cottage, shake roof, lantern, porch step | 7,555 | 01a260a7-0bfb-72d0-9694-382702be6b6d |
| buildings/home_townsfolk_timber.glb | Townsfolk timber-frame townhouse on a stone base, balcony | 7,086 | 01a260a7-1030-7692-bd35-92243ac09a6d |
| buildings/home_mags_kitchen.glb | Mags option v2: kitchen cottage with a clean layered thatch roof, striped awning, bread oven, pie bench (ref `art/meshy/refs/mags_home_v2_ref.png`). Made at 30k target: noticeably better than the 8k v1 (task 01a260a7-157e-7046-a810-2a5cb8eeee3b, spiky roof) and than a meshy-7.1 + remesh 40k test (01a260af-85fe-7599-a68e-d45e1f7999e7) | 26,688 | 01a260ae-21ca-7394-a701-62ba42de6036 |
| buildings/home_mort_boulder.glb | Mort option: stone cottage dug into a mossy boulder, mine-cart of gems | 8,225 | 01a260a7-1b71-7128-ba8f-3c371c1df13d |

## Tully (2026-12-10)

Tully, the man with the notebook (bible: Family-made characters). Look from Nick's ChatGPT concept sheet, based on a photo Nick shared; reference picture made with nano-banana-pro (`art/meshy/refs/tully_ref.jpg`).

| File | What | Tris | Task id |
|---|---|---|---|
| characters/tully.glb | Tully v2, A-pose, rigged (mixamo, 28 joints), 2k JPEG. Soft closed-mouth smile, stylized head (v1 model 01a260cf-521a-7193-9708-b90462db8a40 had a frozen toothy grin Nick found creepy) | 8,417 | model 01a260d4-3655-7216-b6e9-7a37a65728ea, rig 01a260d5-aea9-75d9-a2f7-375b01c3cd1f |
| props/tully_ladder.glb | Small ladder with carry straps, worn on his back | 2,070 | 01a260cf-5976-765f-a973-9f0f2211ceb4 |
| props/tully_satchel.glb | Satchel of acorns and oak saplings | 3,245 | 01a260cf-5d0e-72f8-bf75-ad7b9363253e |
| props/tully_notebook.glb | "Things That Could Be Better" notebook | 768 | 01a260cf-631b-7444-9a50-b9a93de47ea9 |

## Hearth fire pits (2026-12-10)

The village Hearth's fire pit grows with the Hearth level (stages in `game/world/data/hearth_pits.json`, code in `game/world/campfire.gd`). Reference pictures made with nano-banana-pro (`art/meshy/refs/hearth_pit_*_ref.jpg`), Nick approved them before 3D. meshy-t2 + meshy-7 texture, 1k JPEG.

| File | What | Tris | Task id |
|---|---|---|---|
| decor/hearth_pit_1_dying.glb | Level 1: mossy broken stone ring, charred logs, ash | 3,956 | 01a26141-e829-7227-8686-2016be776278 |
| decor/hearth_pit_2_ring.glb | Level 2: neat two-course stone ring, log teepee, spare logs | 5,256 | 01a26141-eceb-76f7-b684-e281687462b5 |
| decor/hearth_pit_3_village.glb | Level 6: mortared round village hearth with sitting cap, iron grate, poker | 8,283 | 01a26141-f2b4-727f-a929-02ca061823b9 |
| decor/hearth_pit_4_runes.glb | Level 16: ring of carved rune hearthstones around a wide stone ring | 10,762 | 01a26141-f810-738b-aadc-ac35d9d7dd6b |

## Hearth area pieces (2026-12-10)

Missing pieces for the Hearth ladder (docs/hearth-levels.md levels 3 and 6). nano-banana-pro reference pictures in `art/meshy/refs/`, meshy-t2 + meshy-7, 1k JPEG. Placed by `game/world/hearth_decor.gd` from `game/world/data/hearth_decor.json`.

| File | What | Tris | Task id |
|---|---|---|---|
| decor/kettle_tripod.glb | Lashed-pole cooking tripod with chain and iron kettle (level 3) | ~2,500 | 01a2614f-89f8-72de-9dd3-58de13af775b |
| decor/stump_table.glb | Sawn stump table with mismatched mugs and a little lantern (level 3) | ~3,000 | 01a2614f-8dcf-75ff-b419-40dd2e702719 |
| decor/musician_seat.glb | Musician's carved seat (music note + leaf) with an empty instrument stand (level 6) | ~2,500 | 01a2614f-97dc-75f8-ab21-64420e0c96f8 |

## The Hearth Tree (2026-12-10)

Nick's idea and concept art: a tree by the bonfire that grows from a sapling into a giant whose canopy shelters the fire. Four stages, Nick approved the reference pictures (`art/meshy/refs/hearth_tree_*_ref.jpg`). Stages, heights and placement: `game/world/data/hearth_decor.json` (`tree`).

| File | What | Model | Task id |
|---|---|---|---|
| nature/hearth_tree_1_sapling.glb | Oak sapling tied to a stake in a pebble ring (level 2) | meshy-t2 4k, 1k JPEG | 01a26164-5491-72d4-9d37-1439e2b85de6 |
| nature/hearth_tree_2_young.glb | Young oak (level 6) | meshy-t2.5 10k, 1k JPEG | 01a26164-5976-7700-8d3e-75d0e118105c |
| nature/hearth_tree_3_mature.glb | Mature spreading oak (level 11) | meshy-t2.5 20k, 2k JPEG | 01a26164-5f8d-7005-a0c7-c1dcb9cf79c9 |
| nature/hearth_tree_4_ancient.glb | Ancient umbrella oak with faint glowing teal veins, roots over mossy stones (level 16) | meshy-t2.5 30k, 2k JPEG | 01a26164-6591-7511-9573-4ebcbf9e68d3 |

## Forest and rocks (A17, v0.5.1)

The painted forest that replaced the blocky procedural pines and boulders. Baked to meters at load by `game/world/nature_meshes.gd` (heights, widths and palette tints live there). References: `art/meshy/refs/forest_*_ref.jpg`, `rock_*_ref.jpg`, `bush_wild_ref.jpg`.

| File | What | Model | Task id |
|---|---|---|---|
| nature/forest_spruce.glb | Tall old spruce, gold-tipped needles (pine variant 0) | meshy-t2.5 5k, 1k JPEG | 01a2618b-fb4d-70b1-ad4c-e2adf3fa6043 |
| nature/forest_fir.glb | Tall Douglas fir, red trunk (pine variant 1) | meshy-t2.5 5k, 1k JPEG | 01a2618a-e702-7124-841f-6d78fb83b5cf |
| nature/forest_young_fir.glb | Young bushy fir (pine variant 2) | meshy-t2.5 5k, 1k JPEG | 01a2618a-eacc-76ea-b3a9-408c139f252b |
| nature/rock_granite.glb | Rounded granite boulder with moss and lichen | meshy-t2 2k, 1k JPEG | 01a2618a-efaa-71b2-b719-eab20b28513b |
| nature/rock_slate.glb | Flat layered slate rock with thick moss | meshy-t2 2.5k, 1k JPEG | 01a2618a-f4cb-7459-8cab-3ca272d71298 |
| nature/rock_crag.glb | Angular mossy granite crag with lichen and ferns (replaces the round granite in play, Nick 2026-12-11) | meshy-t2 2.5k, 1k JPEG | 01a267b2-cac8-7755-9cd6-f223ac1ba7a7 (image 01a267af-dae1-758e-a6db-46120017967e) |
| nature/rock_stack.glb | Mossy stack of leaning fieldstones with ferns | meshy-t2 2.5k, 1k JPEG | 01a267b2-ce5e-713f-a698-3b4aa6986147 (image 01a267af-e214-732f-8350-1306e5e098a6) |
| nature/bush_wild.glb | Round wild shrub with small white flowers | meshy-t2 1.5k, 1k JPEG | 01a2618a-f97c-735f-aa1a-16a2a5788c65 |

## Lantern posts, sacks and enemy variants (v0.5.6, 2026-12-10)

Nick picked these from the Meshy community library (CC0). We remade our own instead of downloading: a screenshot of each pick went through `image_to_image` (nano-banana-pro) for a clean reference, then `image_to_3d` meshy-t2 + meshy-7 texture, shrunk to 1k JPEG.

| File | What | Tris | Rig | Task |
| --- | --- | --- | --- | --- |
| decor/lantern_post.glb | Rustic rope-lashed log post on stones, lantern on a side arm. The buildable `lantern` piece and the Hearth's posts | 3,022 | none | 01a2628f-ea8e-73c9-8e25-e0d33d7974b9 (ref 01a2628e-cf50-76c1-a5de-7adef3d191fd) |
| decor/lantern_post_stone.glb | Dark post on a carved stone pedestal, wrought-iron lantern. Hearth posts from level 11 | 2,889 | none | 01a2628f-ef23-701f-b319-77c555954345 (ref 01a2628e-d9ec-7328-809f-1d20eda083a6) |
| decor/burlap_sacks.glb | Two burlap grain sacks. Beside the stockpile | 2,209 | none | 01a2628f-f410-733b-ad54-ad9b7b53e659 (ref 01a2628e-e87b-7301-a294-52ef75d1b576) |
| creatures/mossback_bare.glb | Mossback variant: bare bristle hide, no moss (Nick: mix looks in one area) | 8,555 | Meshy quadruped + `Walking` | rig 01a26298-e55a-7355-bb13-323ddf741082 (retexture 01a2628f-7b52-76ad-9936-423ae4f4dd9a) |
| creatures/thornling_dry.glb | Thornling variant: dry autumn bramble | 4,449 | none | retexture 01a2628f-85a8-76cc-9bb2-0ac8c89eee34 |

Variants are the same mesh retextured (`texture_model` on an uploaded GLB), so they fight the same; `creatures/variants.json` lists them.

### Downloaded community models (CC0, as-is; 2026-12-10)

Nick signed in to meshy.ai and these were downloaded straight from the community library, then shrunk (1k JPEG textures; the pine and books simplified with gltf-transform).

| File | What | Tris | Source |
| --- | --- | --- | --- |
| nature/felled_stump.glb | "Timeworn Stump": what a felled pine leaves (gather_effects.gd) | 17,626 | meshy.ai/s/XX9wtU |
| decor/lantern_post_frozen.glb | Frozen lantern post, `LanternPost` kind `frozen` (winter area, not placed yet) | 9,758 | meshy.ai/s/y3DDzD |
| nature/solitary_pine.glb | Solitary pine, hero tree (not placed yet) | 18,804 | meshy.ai/s/GscUND |
| nature/snowy_pine.glb | Snowy pine, winter area (not placed yet) | 29,737 | meshy.ai/s/NHZ5HM |
| decor/wall_torch.glb | Wall torch on an iron bracket (not placed yet) | 10,237 | meshy.ai/s/oG3NEf |
| decor/potato_sack.glb | Burlap sack of potatoes (not placed yet) | 8,401 | meshy.ai/s/egK9tS |
| decor/rope_coil.glb | Coiled rope, docks (not placed yet) | 10,085 | meshy.ai/s/PV7JcB |
| decor/book_stack.glb | Leather book stack (not placed yet) | 8,942 | meshy.ai/s/RAVNr4 |

### C5 wild critters (Claude, 2026-12-11)

Reference picture (nano-banana-2) -> image_to_3d meshy-t2.5 + meshy-n1 texture -> quadruped rig -> one animate_model call per clip, merged into one GLB per species (gltf-transform, 1k JPEG). All clips are roughly in place (the Die clips drift ~0.3 m, the boar Charge lunges ~0.15 m). Every file has `Idle`, `Walk`, `Run`, `Graze`, `Alert`, `Die`; the boar also has `Attack` and `Charge`. There is no `Hit` clip in Meshy's quadruped library: play a short procedural flinch (or `Alert`) instead.

| File | Height | Model | Rig | Clips (Meshy quadruped action ids) |
| --- | --- | --- | --- | --- |
| animals/hare.glb | 0.45 m | 01a26534-9719-7131-8343-79f07c5c1d05 | 01a26535-6f39-7702-85e1-4bd7838ce865 | Idle 1229, Walk 1227, Run 1222, Graze 1226, Alert 1223, Die 1221 |
| animals/deer.glb (doe) | 1.6 m | 01a26534-9b08-73fe-9dd8-a9bab74d72d7 | 01a26535-725f-7597-8c80-c93ce2c843d3 | Idle 1091, Walk 1094, Run 1093, Graze 1110, Alert 1064, Die 1250 |
| animals/stag.glb | 2.2 m (antlers) | 01a26534-9e79-70b2-b199-33eff426951b | 01a26535-7555-731d-84fa-851d2894d5a7 | as the doe |
| animals/boar.glb | 0.95 m | 01a26534-a365-74f3-9e43-96a8d47c7c7b | 01a26535-78ac-74cc-ba61-6bf19ace38be | Idle 1251, Walk 1259, Run 1257, Graze 1151, Alert 1249, Attack 1192, Charge 1196, Die 1250 |

### W1 foe moves (Claude, 2026-12-11)

Both Mossback looks were re-rigged with Meshy's quadruped rig and given library clips, merged into one GLB each (back-to-back parts concatenated, root x/z pinned on Attack, AttackHeavy and Die so the body stays on its collider). Contact times live in `critters.json` `clip_contact`; the view lines each clip's hit up with the host's impact. Thornlings stay unrigged and move in code (`critters.json` `hop`).

| File | Rig | Clips (Meshy quadruped action ids) |
| --- | --- | --- |
| creatures/mossback.glb | 01a26705-d09d-75b3-bfb6-dd0e1dcc62ff | Idle 1253, Walk 1259, Run 1257, Attack 1196 (quick lunge), AttackHeavy 1192 (big pounce slam), Die 1250, Alert 1249 |
| creatures/mossback_bare.glb | 01a26705-d41b-7138-8675-d1895abca95c | same |

## Leveled swords (Nick, Meshy 3D Agent)
- `weapons/sword_l1.glb`: level 1 beginner sword, made by Nick in the Meshy 3D Agent (task d8f2cb0b-c8e2-4a14-88c0-d1978e2ef469), remeshed to ~2.4k verts (task 01a2687c-f874-70fd-86cc-07ed31fe9489), textures 1k JPEG. Held via feel.json `sword` (axis y, head -1: blade points -Y in the file, grip 0.15).
- `weapons/sword_l5 ... sword_l150.glb` (levels 5, 10, 20, 25, 35, 45, 50, 75, 100, 150): Nick's Meshy 3D Agent swords, each remeshed to 3000 faces, textures 1k JPEG. Agent and remesh task ids, hold specs (all head -1) and reach live in `world/data/swords.json`. Levels 100 and 150 are the long blades (1.45 m and 1.6 m). Check them in a hand with `HV_SWORD_TIERS=1` on `tests/network/sword_capture.tscn`.
- `weapons/hammer_l{1,5,10,15,20,25,35,45,50,75,100,150}.glb`: two-handed hammers, made by Nick in Meshy (2026-12-12), remeshed to ~3k faces, textures 1k JPEG. Source and remesh task ids per tier in `game/world/data/hammers.json`. Head points +Y in the file; held via feel.json `hammer` (axis y, head 1, grip 0.1 = lower hand near the butt).
- Red box (C4e): decor/red_box.glb, image-to-3d 01a26a9c-037f-706d-b94a-fcc4e3771b64 (meshy-t2 3000 + meshy-7), concept 01a268f5-bfe2-77ab-b4e9-c10278f30cb3.
