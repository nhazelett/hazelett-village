# F1 First crops: plant, wait a day, harvest

**Owner:** Codex. **Reviewer:** Claude, then Nick. No version change in the PR.

## Goal
The garden beds players already build (M4.7b bed-only garden) grow food.
Plant seeds in a bed, come back after a game day, harvest.

## Nick's farming rules (do not bend these)
- **Crops are binary.** A bed is either empty or fully grown. A seeded bed
  looks exactly like an empty one (no sprouts, no growth stages).
- **One game day** for most crops (the day/night cycle is 600 s,
  `game/world/sky/sky_driver.gd` CYCLE). Only special plants take longer
  (data field, no special plants yet).
- **Never force a layout.** No fences, gates, rows or exact placement needed.
  A bed is a bed wherever it is.

## What to build
- `game/world/data/crops.json`: crop list (id, name, `days` to grow, harvest
  item and amount). Start with 3: cabbage, potatoes, carrots, all 1 day.
- Seeds: gathering a wild bush (`bush_wild`) sometimes gives seeds of a random
  starter crop (data-driven chance). Seeds go in the player's bag, not the
  shared stockpile (plain materials still go to the stockpile).
- Look at a bed, press E: plant one seed (pick the crop if you carry several
  kinds). Press E on a grown bed: harvest into the stockpile as food.
- Growth runs on the shared clock, so it keeps going while nobody is near and
  while the game is closed (compute from saved planted time, don't tick).
- Grown look: a simple placeholder mesh per crop (leafy mounds). Claude will
  swap in Meshy models later (cabbage bed s/MvFuu5 is picked already).
- Host-authoritative, synced to all players, saved and loaded (bump the world
  schema with defaults for old saves). Event log: `crop_planted`,
  `crop_harvested` (actor, bed id, crop).

## Tests
- Planted bed looks identical to empty until grown (same mesh/visibility).
- Grows after exactly `days` cycles from the shared clock, including across a
  save and reload.
- Two players: one plants, the other sees it grown and harvests it.
- Never a fence or layout check anywhere.

## You may propose a better way
If you'd do it differently, say "Can I try this instead?" in the PR and try it.
