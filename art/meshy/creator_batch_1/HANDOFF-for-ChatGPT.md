# Meshy batch 1 for the presets-only creator (Claude, 2026-12-13)

Everything here is Meshy output owned by the project (Ultra plan, private licence). Source bodies are the 7 named T-pose bodies in /mnt/project-files/bodies/.

## What is here
- bodies_walk/<look>.glb: 21 rigged characters (Meshy rig, Mixamo skeleton, ~12k tris, 2K PBR textures, about 9 MB each). Each file holds the character plus Meshy's Walking clip.
  - settler_<body>: shirt + leather vest + trousers + boots (7 bodies)
  - wood_<body>: plaid flannel + suspenders + canvas trousers + boots (7 bodies)
  - elder_<body>: about 70 years old, gray hair, same underwear as the base body (7 bodies)
  - body ids: lean_man, man, muscular_man, woman, muscular_woman, strong_woman (large), heavy_strong_woman (large, strong)
- hair/hair_{crew,long_straight,afro,bob}.glb: 4 new rigid hair pieces in neutral gray (meshy-t2 5k tris, 2K texture). Fit them like the 16 pieces in game/art/meshy/wear/ (Head-bone space, +Y up, +Z face, gray so the color slider tints them). They still need under-hat crops and wear.json rows.
- pictures/: the reference picture behind every model (including the unused "b" options).
- renders/: 4 walk frames + a face close-up for each look (Blender, Cycles).
- models3d.txt, rig_task_ids.txt, pictures_task_ids.txt: Meshy task ids.

## For your fit check (eyes needed)
1. Shrink each body to fit the game: textures to 1K JPEG, keep about 10k tris.
2. Retarget the game's own clips (player_clips.res) onto the Mixamo skeleton through the humanoid BoneMap. Meshy's walk is only a preview.
3. Watch for these:
   - elder_muscular_man and elder_woman: the legs and feet smear in Meshy's walk frame (renders/*_walk1.png). This could be bad skin weights. Tell me if it also shows with our clips, and I'll re-rig or regenerate.
   - Faces drift slightly between outfits of the same body. The muscular woman reads a bit more masculine in outfits.
   - settler_woman has a small black speck on the chest texture.
   - wood_man has a stray thin line by the feet in one frame.
4. In the creator these are presets: body → outfit (settler / woodsman) → age (adult / elder). Hair, beards and hats come from wear.json.

There is no large man and no petite body yet, so we have 7 bodies, not 8. Ask Claude if you want those (about 45 credits per body, plus its outfits).
