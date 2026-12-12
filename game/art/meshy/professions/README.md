# Profession workshop props (2026-12-12)

Made by Claude with Meshy for Nick's ask: a visual identity for each village profession. Same look as the weapon rack (weathered wood, dark iron, rope).

Pipeline: text_to_image nano-banana-pro reference, then image_to_3d meshy-t2 (2,000-4,000 triangles) + meshy-7 PBR texture, textures shrunk to 1024 JPEG. The extracted `<name>_*.jpg` files are committed next to each glb so CI's fresh import finds them. Each model is normalized to about 1 m on its longest side: scale it in Godot. Not placed in the world yet.

Reference sheets: `art/meshy/professions_<profession>_refs.jpg`. Renders: `art/meshy/professions_renders.jpg`.

| file | profession | what it is | reference task | 3D task |
|---|---|---|---|---|
| forge.glb | blacksmith | stone hearth, coal bed, bellows frame, chimney hood | 01a26b5c-4060-7626-b7ff-87c128861272 | 01a26b5e-ba2f-7695-a9c3-7e54aa616a36 |
| anvil.glb | blacksmith | horned anvil on banded stump | 01a26b5c-46fe-76bb-80fe-777cbfd25d56 | 01a26b5e-c024-741d-a937-7d95ef283d22 |
| workbench.glb | blacksmith | plank bench, vise, hanging tools | 01a26b5c-4ea6-7010-a99a-b8b51f6a92cd | 01a26b5e-c3ee-7773-954a-ebec0d63b5fe |
| quench_trough.glb | blacksmith | iron-banded water trough on log feet | 01a26b5c-5454-7086-b0fa-96c769c34cf3 | 01a26b5e-c842-736e-8e41-9957ad57d042 |
| armor_display.glb | blacksmith | armor stand with helmet and chest piece, small tool rack | 01a26b5c-5a45-776f-b6a9-a4be34672a98 | 01a26b5e-cbeb-7662-96e7-f1738a4e14ac |
| cooking_station.glb | cook | stone fire ring, spit and cauldron under a lean-to roof | 01a26b5c-621d-744f-a610-50dadd895acd | 01a26b5e-d001-74b0-9bf1-8aa3adbfc6fa |
| brick_oven.glb | cook | domed brick oven on stone base, peel, firewood | 01a26b5c-68aa-7415-8b6d-aeaf5c1b3842 | 01a26b5e-d349-7798-b7d0-c705e7bff5fd |
| prep_table.glb | cook | butcher-block table with vegetables, cleaver, bowl, baskets | 01a26b5c-6e87-7782-92b1-c3c448101986 | 01a26b5e-d74f-70b9-a6d6-5bde0503a847 |
| cookware_rack.glb | cook | free-standing rack with pans, pots, kettle, herbs | 01a26b5c-7488-7284-a1a0-80eaeb1df7ea | 01a26b5e-db69-7618-8ae2-a6cdeb202317 |
| scarecrow.glb | farmer | friendly burlap scarecrow on a dirt mound | 01a26b5c-7d4e-74b7-808a-00a2b0a69efe | 01a26b5e-def8-7679-8c60-8c1978b71ff3 |
| produce_stand.glb | farmer | roofed market stall with produce crates and blank sign | 01a26b5c-85b4-74d3-a7d9-ad850c2ecdf2 | 01a26b5e-e468-729e-9a5a-4bd44767b58e |
| seed_cabinet.glb | farmer | many-drawer seed cabinet with sacks and jars | 01a26b5c-90cf-75aa-ad01-fb5dd954d73b | 01a26b5e-e8a9-744e-a4a3-ad184c846439 |
| irrigation.glb | farmer | rain barrel with hand pump, trough, can and bucket | 01a26b5c-9760-743f-aa01-08d681daa7e6 | 01a26b5e-ecf6-7686-a1ef-fd4a82cc2041 |
| spinning_wheel.glb | clothier | spinning wheel with wool and yarn basket | 01a26b5c-9db1-700e-b097-066249cd0afc | 01a26b5e-f094-703f-8b82-eb9afc910e22 |
| loom.glb | clothier | floor loom with half-woven striped blanket and bench | 01a26b5c-a3c9-72f3-86ad-ba8a140d1a8f | 01a26b5e-f432-71d3-aa5d-0d69407ecb29 |
| sewing_station.glb | clothier | sewing table, pegboard, fabric bolts, chair | 01a26b5c-aa44-7564-8e34-7f346ad3bb6e | 01a26b5e-f88f-7640-94b9-09b7d5b5b38b |
| mannequins.glb | clothier | two dress forms on one base (vest, blouse and shawl) | 01a26b5c-b2c1-73ba-a5b5-4672cb70e6a3 | 01a26b5e-fbf0-7272-bd01-7919dd1748de |
| ore_cart.glb | miner | loaded ore cart on a short track piece | 01a26b5c-b900-77f3-a1de-f02053804ea1 | 01a26b5e-ffbb-777d-a666-49d502367d42 |
| mine_entrance.glb | miner | timber portal in a rock face with lantern and track | 01a26b5c-c156-77ab-b399-f884f0bbc178 | 01a26b5f-0354-72bb-bf6e-9c3549342a96 |
| ore_sorter.glb | miner | sorting table with mesh screen and three bins | 01a26b5c-c7f4-72f6-81bb-7ac3881335e4 | 01a26b5f-06ef-70dd-be58-a088732abefc |
| smelter.glb | miner | tall stone furnace pouring into an ingot mold, bellows, ladder rack | 01a26b5c-cdd2-71b9-9f38-887c87367655 | 01a26b5f-0af6-7257-8dae-0f8342c852f5 |
