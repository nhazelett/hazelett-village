# C4e Red box: the look and the grab (Claude, 2026-12-12)

Nick picked the look: a small red lacquered wooden chest with dark iron bands
(our own frontier design, not a sci-fi crate). It works the way Nick remembers
red boxes from old games: **a small box sits on the ground, turning slowly and
glowing, and you pick up the whole thing.** Rules live in the bible (Red boxes).

## What's in

- `game/art/meshy/decor/red_box.glb`: Meshy image-to-3D (meshy-t2, 3000 faces,
  meshy-7 PBR texture), task `01a26a9c-037f-706d-b94a-fcc4e3771b64`, from
  concept `01a268f5-bfe2-77ab-b4e9-c10278f30cb3`. Textures 1024 jpeg.
- `game/world/red_box.gd`: the box on the ground. 0.38 m wide, floats 0.32 m up,
  bobs 6 cm, one turn every 3.6 s, breathing red-gold rim glow, a red light,
  rising sparks and a red pool on the grass. `taken()` = a short hop and shrink.
- Host-owned data in `combat_world.gd`: `red_boxes` (saved, optional so older
  saves load), `drop_red_box(at)`, `take_red_box(id, owner, origin)`,
  `red_boxes_held(owner)`. The finder gets one item
  `{"id":"red_box","kind":"red_box","unique":true}`: never dropped on defeat,
  opened later at home.
- `combat_session.gd`: E near a box grabs it (checked before satchels and critter
  loot). **Race:** the host accepts the first request; everyone else's fails. All
  copies see the box hop away; the finder sees "Got a red box!", everyone else
  sees "<name> got the red box!". Events: `red_box_found` (and
  `red_box_dropped` for testing drops).
- Testing tools only: F7 feel lab, Getting hit row, **Drop a red box** puts one
  two steps ahead of you.

## Checks

- `tests/test_red_box.gd`: race (one finder), reach, kept on defeat, save and
  reload, old saves, the box turns/floats/hops away.
- `tools/verify_red_box.py --players 4`: four connected copies, two players press
  E at the box at once, exactly one keeps it, every copy sees it go and the
  same finder name, one `red_box_found` event. Run locally (passes); not yet a
  CI step.
- Look: `tests/network/red_box_capture.tscn` (day, dusk, close, taken) to
  `HV_RED_BOX_SHOTS`.

## Not yet (needs other systems first)

- **Where boxes drop:** needs run levels (none before level 25; only when the
  run is harder than the weakest player; about 1 per 2 to 3 hard runs, sure by
  the 4th). Call `combat.world.drop_red_box(spot)` on the host and publish.
- **Opening it** at home with the Blacksmith, Miner or a new character, the
  unique item inside, and the chronicle line.
- A sound for the glow and the grab (sounds are top priority; Nick to pick).
