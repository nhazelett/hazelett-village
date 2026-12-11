# C5 · Wild critters

Version 0.6.2 brings hares, deer, stags, and home boars to the valley. Look for deer in the meadow west of the village. Hares and deer run from nearby players. Home boars go about their business until a player hits them. The Whisperwood boar profile charges unprovoked. That profile is ready for a future Whisperwood zone.

## Playtest

In Settings, unlock Testing. Head into the wilds beyond the homestead ring. **F11** tries to place a home boar 10 m in the direction your character is facing. The spot must be clear of plots, trees, structures, the river, and other critters. **F10** hits the nearest critter within 4 m. Every third successful press is heavy. A home boar fights back when you hit it. Try dodging through a strike. When the boar falls, stand near the bundle and press **E** to collect the loot.

Hurt critters briefly show a thin health bar. Corpse animations settle on the ground for a few seconds and fade out. The loot bundle appears beside the body when there's room. Hares drop hide scraps and meat. Deer and stags drop hide and meat. Boars also drop a tusk. C5 uses the hare, deer, stag, and boar models from the art branch when present. Missing models use low-poly bodies. The current models use a short procedural recoil for hits and measured ground offsets for the grazing and fall clips.

## Gameplay and networking

- `NetTransport.damage_critter(critter_id, amount, attacker_peer, kind) -> bool` runs on the host. Pass `"light"` or `"heavy"` after the attack system confirms a hit. A heavy hit staggers a critter and interrupts its current attack. The attack system supplies its own reach and contact checks.
- Every critter view has a stable `critter_id` and belongs to the `critter` group. A critter pursuing or attacking a player also belongs to `hostile`. The `target` field is that player's current peer ID.
- A critter reserves an attack token for its target before winding up. The default is two tokens per player. A third critter can circle at short range. Tokens release when the attack ends, is interrupted, or loses its target. The actual strike goes through C3's `apply_hit`, including the dodge safe window.
- The host simulates idle, wander, graze, alert, flee, chase, attack, recover, and dead states. It steps nearby critters frequently, distant critters slowly, and puts critters beyond every player to sleep. The host sends state changes and one-shots reliably and sends compact position and facing updates for interpolation. Late guests get a current roster.
- The event log keeps version 1 and adds `critter_hit`, `critter_killed`, `critter_loot_collected`, and `critter_spawned` for F11. It records the acting player, stable critter or loot ID, position, and sector.

## Data and saves

Gameplay, model scaling, and zone definitions live in `game/world/data/critters.json`. Run `python tools/generate_wilds.py` after editing zones. The resulting zone layer ships in `wilds.json`. The attack limit is `critters.max_attackers` in `game/world/data/feel.json`. Normal play has 22 authored sites and a total simulation cap of 24.

Loot tables live in `game/world/data/drops/010-critter-loot.json`. The existing numbered-drop loader reads optional loot tables. A defeat materializes the table as a pickup in the saved object layer and syncs that placement through the existing object event. Taking loot puts it in the player's carried items. Save schema 15 persists living critters' health and locations, defeated critters' respawn deadlines on the world clock, and placed loot. On load, critters re-evaluate nearby players before attacking. The temporary F11 boars disappear after their corpse fades and are left out of the save.

`tests/test_critters.gd` covers behavior, attack limits, dodge safety, protected spawn areas, and loot and event persistence. `tools/verify_critters.py` checks a guest hitting a boar and the shared chase, death, and loot after a restart. The scene `tests/network/critter_capture.tscn` captures the wildlife with the same game scenes and HUD.
