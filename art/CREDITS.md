# Hazelett Village art credits

## A4 cabin kit

All cabin pieces, the lanterns, gate, benches, notice board, supply crate and stone-ring hearth are original to Hazelett Village. They were modeled in scripted Blender from Nick’s approved wood-building concept sheet. The hand-cut grain, log rings and colours share one original palette atlas. The shutters, ironwork, notices, bell and fire use the same atlas.

The editable Blender scene, palette and generators live in `art/cabin/`. The game loads the exported meshes from `game/art/cabin/cabin-kit.glb`.

## Garden bed

The raised garden bed comes from Nick's Meshy Ultra art wave, generated under his private commercial license. The original model is `game/art/meshy/props/garden_bed.glb`, Meshy task `01a25df7-d140-7596-8c75-ac2803a2c6ab`.

## Clearing

The clearing geometry, pine and rock meshes, ground cover, sparks and sky were authored for Hazelett Village with Godot primitives and GDScript. Their source is in `game/world/`.

The Whisperwood sign, trail and low mist are original Godot work for Hazelett Village. The gateway reuses the crag and slate meshes and the cabin kit hanging lantern. The forest reuses the credited spruces, firs and rocks with a regional palette.

`game/world/camp_sounds.gd` synthesizes the fire loop, as well as the axe strike, ringing pick, breaking rock and falling-tree thud. The loose-item pickup pop uses a short rising tone. The tree impact combines a falling bass tone with filtered noise. The stone tools, stumps and gathered material effects are original Godot geometry.

## Settler footsteps

Nick supplied the soft boot and grass walking effects from his paid [ElevenLabs](https://elevenlabs.io/) subscription. Five boot strikes and six grass brushes were edited and combined with original Hazelett Village Foley for the meadow, dirt road and pine floor. The sixth boot combines two different heel and toe recordings. Wood, stone and water use the original synthesis.

The finished mix is part of the playable settler in `game/world/player.tscn`. The source recordings stay private. See [ElevenCreative Terms, Exhibit 4](https://elevenlabs.io/creative-terms) for permitted uses. Keep these effects integrated in the game.

## A0 placeholder settler

Quaternius created the character, clothing, and animations. Each official pack page lists CC0, and the free Standard packs include the CC0 1.0 Universal public-domain dedication. [License](https://creativecommons.org/publicdomain/zero/1.0/)

- The head, eyes, eyebrows and parted hair come from the male base in [Universal Base Characters](https://quaternius.com/packs/universalbasecharacters.html).
- The shirt, sleeves, trousers and boots use the male peasant outfit from [Modular Character Outfits – Fantasy](https://quaternius.com/packs/modularcharacteroutfitsfantasy.html).
- The five in-place clips come from the free Standard edition of [Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html). The source clips are `Idle_Loop`, `Walk_Loop`, `Sprint_Loop`, `Jump_Start` and `Jump_Loop`.

The game combines the visible parts into one skinned mesh on the outfit's humanoid rig. The covered base body was removed and the color textures were reduced. The tunic takes each player’s slot color, and the hair uses a chestnut tint. The source exports were obtained from this [pinned copy of the Standard assets and license files](https://github.com/OpenAgentsInc/openagents/tree/61053682b12462d5a0d847a0a819980222aabcce/assets/verse/characters/quaternius).

## First evening

Old Bramble and Clem Dooley use the Meshy models credited below. Their animation clips come from the Quaternius Universal Animation Library. The seated pose, instrument motions, fiddle bow, ox yoke and shafts were made for Hazelett Village. The banjo, fiddle, wagon, ox and roofed request board come from the same Meshy wave. The benches and roadside lanterns come from the village cabin kit.

Nick supplied “First Embers” and “Two Old Friends” from his paid Suno Pro plan. The three individual part credits and recording IDs are in the [campfire music README](../game/audio/music/README.md).

Tobin joins at night with Nick’s existing Suno Pro bass part for “Two Old Friends”, take 2 (`d734faea-f058-4384-9b27-0d88120ce09b`). His guitar stem (`7e79800a-ce47-45b8-9786-07305a774944`) served as a timing reference. The recordings stay private.

## Meshy wave 1 (2026-12-10)

Old Bramble, Clem Dooley, Mayor Barnaby Hale, Mort Grubb, Gus Holloway, Duchess, Fen Quill, Hamish Pike, Ambrose Thistlewick and his tortoise, the pony, the donkey, the Whisperwood creatures (Thornling, Mossback, Wisp Lantern, Old Stump), the trees, stump and boulder, the seven weapons, Hazel, Mags, Tobin Ashgrove, Wren, Buttons, Soot, Pip, the ox, the drum, the upright bass, the tin whistle, the cart-kitchen, the garden bed, the banjo, the fiddle, the wagon, the request board, the homestead marker, the wave 5 mounts (horse, elk, fire elk, bear, ram, red fox, frost fox), farm animals (cow, calf, sheep, lamb, hen, chick, duck), village dog and companion dogs and cats, Baxter, Ezgi, Coralad and his axe, Tully and his ladder, satchel and notebook, the four test homes in `game/art/meshy/buildings/` (home_*.glb), the four Hearth fire pits (`game/art/meshy/decor/hearth_pit_*.glb`), the kettle tripod, stump table, musician seats and the four Hearth Tree stages (`game/art/meshy/nature/hearth_tree_*.glb`, from Nick's concept), the forest spruce, firs, granite and slate rocks and wild bush (`game/art/meshy/nature/forest_*.glb`, `rock_*.glb`, `bush_wild.glb`), the lantern posts and burlap sacks (`game/art/meshy/decor/lantern_post*.glb`, `burlap_sacks.glb`, remade from Nick's picks in the Meshy community library, which is CC0), the Mossback and Thornling variants (`creatures/*_bare.glb`, `*_dry.glb`), the C5 wild critters (`animals/hare.glb`, `deer.glb`, `stag.glb`, `boar.glb`, animated with Meshy's quadruped animation library), the Hearth decor and food props in `game/art/meshy/decor/` and `game/art/meshy/food/`, and the wearable hair, beards and hats in `game/art/meshy/wear/` (P1c, ids in `wear.json`) were generated by Claude with [Meshy](https://www.meshy.ai) on Nick's paid Ultra plan (Baxter, modeled from a photo of Nick's own dog, Ezgi, Coralad's original design, the firewood stack, Ambrose's four test objects, the Bitten Moon charm, the level 1 sword (`weapons/sword_l1.glb`), the sky whale and calf, and the Naming Pavilion were made by Nick in the Meshy 3D Agent on the same plan), which grants a private commercial license to the output. Reference images were generated in Meshy from Nick's own concept sheets (`docs/characters/`). Task ids and details are in [game/art/meshy/README.md](../game/art/meshy/README.md).

The talking gestures in `game/characters/villager_clips.res` (A21, Meshy text_to_motion) and the painted expressions in `game/art/faces/` (A20) were made by Claude from in-game renders of the Meshy characters, edited with Meshy image_to_image on the same paid plan.

C2 chopping and mining (2026-12-11): the stone axe and stone pickaxe (`game/art/meshy/tools/`, image 01a26666-a3bb / 01a26666-af24, models 01a26667-4345 / 01a26667-4745) and the side chop and overhead mining swings in `game/characters/player_clips.res` (Meshy text_to_motion 01a26666-814e / 01a26666-869a, applied to Hazel's rig) were made by Claude with Meshy on the same paid plan. The gathering sounds in `game/audio/sfx/gather/` were generated with Suno Sounds on Nick's paid Suno Pro plan (commercial use allowed) and picked by Nick: axe chop e4e6b849, tree fall 0da0ab09, rock break 45bf041e, swing 98b790a4. Claude trimmed each into single hits. Round 4 tools (2026-12-11): felling axe (`felling_axe.glb`, image 01a266ab-b1e6, model 01a266ae-452c) and iron pickaxe (`iron_pick.glb`, image 01a266ab-ba9b, model 01a266ae-487a), made by Claude with Meshy on the same paid plan. The pickaxe hit (`mine_1.wav`, round 2) is an ElevenLabs sound effect Nick made and picked ("Indie game sfx, stone"); commercial use needs it to have been made on a paid ElevenLabs plan (free-plan sounds need attribution and are non-commercial).

- Title lettering uses Caveat by the Caveat Project Authors, distributed under the SIL Open Font License 1.1. The font and its license are in `game/ui/fonts/`. Source: https://github.com/google/fonts/tree/main/ofl/caveat
- Map, compass and signpost lettering uses Alegreya Sans (Medium and Bold) by the Alegreya Sans Project Authors, distributed under the SIL Open Font License 1.1. The fonts and license (`OFL-AlegreyaSans.txt`) are in `game/ui/fonts/`. Source: https://github.com/google/fonts/tree/main/ofl/alegreyasans

The December 20 Unreal practice post, anvil on a stump, tool rack, wild hare and archery target were made with Meshy on Nick's paid Ultra plan for the project. The private build uses repaired and repainted versions. The weighted arm is separate from the post. Wren uses the project's female body, shared rig and a new outfit, with the old design as a visual reference. Pip, the meadow and woodland companions and the yew bow are original project models. The files and model records stay in the private art archive.

## Meshy community library (CC0)

Downloaded from the Meshy community library, where shared models are CC0 (public domain, commercial use allowed); shrunk for the game. Listed with their links in game/art/meshy/README.md: timeworn stump (felled pines), frozen lantern post, solitary pine, snowy pine, wall torch, sack of potatoes, coiled rope, leather book stack.


## Make your settler • mountain porch

The dusk porch backdrop (`game/ui/porch/valley.png`) was made for Hazelett Village with OpenAI image generation on December 12, 2026. The frame, glass, fitting step and silhouette drawings are original. The existing animated settler and fitted headwear appear in both cameras.

## Oren in Porch Swing

The family project's Character Studio 19 human Oren (roster 3), Swept, Form 06 and Wardrobe 18 Porch Swing (#013, homespun_09) supply this reduced game mesh and facial tile. The fitted clothes, sculpt revisions, generated portrait detail, grooming and skin transfer are project work. The head studies use the [MPFB base](https://github.com/makehumancommunity/mpfb2/blob/master/src/mpfb/data/3dobjs/base.obj) and [MakeHuman young adult target](https://github.com/makehumancommunity/makehuman/blob/master/makehuman/data/targets/macrodetails/caucasian-male-young.target) under [CC0](https://creativecommons.org/publicdomain/zero/1.0/). Uses the existing credited settler rig and clips. No new Meshy asset or private reference archive is included.

## The field and the forge

The new Buttons, seated Soot, noticeboard, garden crate, straw hat, iron outcrop and flat rock started with original Hazelett Village reference images made with OpenAI image generation. Nick supplied new textured models made from these references with [Meshy](https://www.meshy.ai/) on his paid plan. The game versions include a reduced goat, new animal rigs and motion, fitted board timbers and separate hat and ore states. The working models, paint, animation and references remain private.

## Mags' kitchen

The brick oven, kitchen cart, market stand and stew pot come from Nick's December 20 batch on his paid plan. Meshy, generated for Hazelett Village. [Meshy](https://www.meshy.ai/) supplied the textured starting models. The working versions have separate wheels, a rebuilt kettle frame and moving parts. Mags, her wardrobe and motion, pies, bowls, copper pots and spoons are original project work. The new spoon and pan rhythm was composed and synthesized for the existing Two Old Friends performance. The models, recordings and sources stay private.

## Player building kit

All 57 building patterns, their pieces and the workshop pictures (`unreal/World/build_sheet.png`) are original Hazelett Village work, generated by the scripts in `unreal/Tools` (`make_build_kit.py`). No outside models, textures or photographs are used.
