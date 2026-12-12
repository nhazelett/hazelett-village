# C4d Forge bench (Claude, 2026-12-12)

A testing tool (F12, testing tools on) so Nick can try every sword before the
real Blacksmith exists.

- Pick a **whole sword** (levels 1 to 150 from `world/data/swords.json`), or
  mix a **blade, guard, grip and pommel** from different swords
  (`world/sword_forge.gd` cuts them, PR #109). Same tier on all four = that
  whole Meshy sword.
- **Hold this sword** puts it in your hand (`SettlerVisual.set_sword(pick)`,
  `sword_pick`); swing with left click to see it. **Starter sword** goes back
  to feel.json's sword. The pick is kept in `user://forge_bench.json`.
- Looks only, and only on your own screen: damage, reach, parry, speed and
  perks per part, and other players seeing your sword, come with the real
  Blacksmith + gear bag (see "Not yet").

## Not yet (needs a decision or a bigger system)
- Gear bag / owned swords (found, kept whole, or taken apart for parts).
- Blacksmith villager + forge screen in the village (this bench's UI is the
  starting point).
- Part stats (bible: blade = damage/reach, guard = parry, grip =
  speed/stamina, pommel = perk) and the "Made by" tag.
- Syncing the held sword to other players (host-side reach should follow the
  blade).

## Checks
- `tests/test_forge_bench.gd` (spec for whole/mixed, hold in hand, remembered).
- `tests/network/forge_bench_capture.tscn` stills (`screens/forge-bench.jpg`).
