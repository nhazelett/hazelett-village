# Hazelett Village art credits

## A4 cabin kit

All cabin pieces, the lanterns, gate, benches, notice board, supply crate and stone-ring hearth are original to Hazelett Village. They were modeled in scripted Blender from Nick’s approved wood-building concept sheet. The hand-cut grain, log rings and colours share one original palette atlas. The shutters, ironwork, notices, bell and fire use the same atlas.

The editable Blender scene, palette and generators live in `art/cabin/`. The game loads the exported meshes from `game/art/cabin/cabin-kit.glb`.

## Garden bed

The raised garden bed comes from Nick's Meshy Ultra art wave, generated under his private commercial license. The original model is `game/art/meshy/props/garden_bed.glb`, Meshy task `01a25df7-d140-7596-8c75-ac2803a2c6ab`.

## Clearing

The clearing geometry, pine and rock meshes, ground cover, sparks and sky were authored for Hazelett Village with Godot primitives and GDScript. Their source is in `game/world/`.

The clearing sounds are original to Hazelett Village. `game/world/camp_sounds.gd` synthesizes footsteps and the fire loop, as well as the axe strike, ringing pick, breaking rock and falling-tree thud. The loose-item pickup pop uses a short rising tone. The tree impact combines a falling bass tone with filtered noise. The stone tools, stumps and gathered material effects are original Godot geometry.

## A0 placeholder settler

Quaternius created the character, clothing, and animations. Each official pack page lists CC0, and the free Standard packs include the CC0 1.0 Universal public-domain dedication. [License](https://creativecommons.org/publicdomain/zero/1.0/)

- The head, eyes, eyebrows and parted hair come from the male base in [Universal Base Characters](https://quaternius.com/packs/universalbasecharacters.html).
- The shirt, sleeves, trousers and boots use the male peasant outfit from [Modular Character Outfits – Fantasy](https://quaternius.com/packs/modularcharacteroutfitsfantasy.html).
- The five in-place clips come from the free Standard edition of [Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html). The source clips are `Idle_Loop`, `Walk_Loop`, `Sprint_Loop`, `Jump_Start` and `Jump_Loop`.

The game combines the visible parts into one skinned mesh on the outfit's humanoid rig. The covered base body was removed and the color textures were reduced. The tunic takes each player’s slot color, and the hair uses a chestnut tint. The source exports were obtained from this [pinned copy of the Standard assets and license files](https://github.com/OpenAgentsInc/openagents/tree/61053682b12462d5a0d847a0a819980222aabcce/assets/verse/characters/quaternius).

## First evening

Old Bramble and Clem Dooley use the Quaternius settler credited above with original colors, seated poses and instrument motions. The instruments, wagon, bunting, snore and garden markers were created for Hazelett Village. The roofed board, bench and lanterns come from the village cabin kit.

Nick supplied “First Embers” and “Two Old Friends” from his paid Suno Pro plan. The three individual part credits and recording IDs are in the [campfire music README](../game/audio/music/README.md).
