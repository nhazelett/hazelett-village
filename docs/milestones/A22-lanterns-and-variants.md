# A22: lantern posts, sacks and enemy variants (v0.5.6, Claude)

Nick browsed the Meshy community library and picked a lantern post, a fancier stone lantern post, burlap sacks and an idea for enemy variants. Claude remade them in Meshy (see `game/art/meshy/README.md`) and wired them in. Codex: read this before touching lanterns, Hearth decor or creature spawning.

## What changed

- **Buildable lantern** (`lantern` piece) is now the rustic Meshy post, 2.3 m tall, lantern on a side arm. `world/lantern_post.gd` bakes the mesh once (`mesh(kind, height)`), so the ghost, the placed body and the instanced batch share it. Collision is only the upright (0.24 m box); footing stones and the lantern are walk-through. The light sits in the lantern (`lamp()`), plus an additive halo (`LanternGlow`) because the Meshy glass is opaque. Saves are unchanged: same piece id, same records.
- **Hearth posts**: the 4 lanterns and the 4 light-string poles in `hearth_decor.json` use `post:rustic` (arm turned toward the fire, `turn: -90`). New `upgrade` field `{level, model}` swaps a piece in place at a Hearth level: all 8 become `post:stone` at level 11 (village square era). `HearthDecor.model_for(piece, level)` decides. Ids never change, so "levels never take pieces back" still holds.
- **Sacks**: two burlap sacks lean on the stockpile crate (decor only, in `stockpile_display.gd`).
- **Enemy variants** (Nick's rule): one kind of enemy spawns with a random look from `art/meshy/creatures/variants.json`. Same stats, behavior and animations; only the skin differs. Mossback has a bare-hide look (rigged, `Walking` clip), Thornling a dry autumn look. No spawner exists yet: whoever builds combat/creature spawning picks the look from that file, deterministically from the creature's id so every player sees the same one.

- **Felled pines** leave the Meshy "timeworn stump" (CC0 community model) instead of a plain cylinder (`gather_effects.gd`, same collision).
- **Ready but not placed yet** (community CC0, see the README table): frozen lantern post (`LanternPost` kind `frozen`, for a winter area), solitary pine, snowy pine, wall torch, potato sack, rope coil, book stack. Place them when their area or job lands.

## Tests

- `tests/test_lantern_posts.gd`: post bake height and footing, lamp inside the model and off to the side, buildable lantern uses the rustic post and lights its lamp, Hearth posts turn to stone at 11 in place.
- `tests/test_hearth_decor.gd` accepts `post:` models.
- Shots: `tests/network/lantern_capture.tscn` (Hearth 7 and 11 at dusk and night, a built lantern by the stockpile, the variant lineup).
