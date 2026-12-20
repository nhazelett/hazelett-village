# Farming, the deeper version

Dec 20, 2026 · Fable · **Decided by Nick, Dec 20.** This is the full farming design. The first pass is built in job T8 (day 5). The rest is job F2 in [the build order](tasks/tutorial-build-order.md), after the tutorial. [trades.md](trades.md) has the short version.

## Rules that never bend

- Put a bed down anywhere, plant, water. No hoeing, no rows, no forced layout.
- No seasons. Everything grows all year.
- No timing and nothing to do "well". You get better by farming a lot.
- A bed is empty or fully grown, nothing in between. A planted bed looks like an empty one until it is grown.
- Nothing is ever lost. No wilting, no pests that eat a harvest, no punishment for skipping a day.
- Higher Farming level: more per harvest (up to double) and better odds of Fine and Prize plants.

## The big idea

Farming is the job that brings the world to life. It grows outward in rings the whole family can see: your garden, your homestead farm, the village, the valley.

## Beds (Nick: 1C)

- A bed holds plants in a square. Small beds (2 by 2, four plants) from the start.
- Building unlocks bigger beds: 3 by 3 at Building 5, 4 by 4 at Building 15. Sizes and levels live in data.
- Planting is one action per bed: pick a seed, the whole bed is planted with it. A bag with fewer seeds than squares plants what it can.
- Beds go anywhere outside public zones, like homestead stakes. Placed beds are saved with their owner.

## Watering (Nick: 2C)

- One splash waters a whole bed. A bed needs watering once after planting, never again for that crop.
- **Rainy days** water every planted bed in the valley. Weather is host-owned and saved; until weather exists, a rainy day is a data-driven chance at morning (start at 1 in 5).
- **Builders unlock automatic watering** (Nick): a rain barrel at Building 10 waters beds within 4 m when they are planted, sprinklers at Building 20 cover 8 m. Placing either is a normal build action and uses shared materials.

## Whose garden it is (Nick: 3C)

- A bed belongs to the player who placed it. Harvests go to the owner's bag.
- Anyone can water a friend's bed or harvest it when it is grown. The harvest still goes to the owner (into their bag, or a delivery crate at their homestead if they are offline or full). The helper gets a small amount of Farming XP and the owner gets a thank-you note in their feed: "Mara watered your carrots."
- Only the owner can plant, pick up or move a bed.
- A small shared crate at the fire lets players give produce to the family stockpile on purpose.

## What can go wrong (Nick: 4B)

Harmless jokes only. Nothing is ever lost.

- A crow sometimes lands on a scarecrow's hat and flies off when someone walks up.
- Buttons eats one hat on day 5 (story), and now and then nibbles a scarecrow's hat later. The hat grows back by morning.
- Once in a while a weed pops up in a grown bed. Pulling it gives a small bonus (a seed or a little XP). Leaving it does nothing.

## Growing time (Nick: 6B)

All in data, per crop.

| Kind | Days to grow |
| --- | --- |
| Most vegetables, herbs, flowers | 1 |
| Pumpkins, grain | 3 |
| Giant fair vegetables | 5 |
| Fruit trees | 7 to grow up, then fruit every day forever |
| Beehives | full every 2 days |

**Ripening (Nick, Dec 20).** A Farming unlock at level 20. The owner can choose to leave a grown bed in the ground longer. Each extra day raises its odds of Fine and Prize, and after as many extra days as the crop took to grow, the whole bed comes up as the best quality the player's level allows, guaranteed. A ripening bed shows a small ribbon so nobody harvests it by accident; friends can't harvest a ripening bed.

## Animals belong to Farming (Nick: 5A)

- Farm animals are part of the Farming job, from Farming 20: cows, sheep, chickens, goats, ducks.
- Hamish (chapter 15) is the butcher and smokehouse. He buys and cooks with what farmers raise, and his first mission still asks for Hazel's first cow.
- Animals get their own planning session with Nick before anyone builds them. Nothing about animals is in T8 or F2.

## Extras (Nick, Dec 20)

| # | Idea | Decision |
| --- | --- | --- |
| 7 | **Seeds come from exploring.** Each place has its own seeds ([biomes.md](biomes.md)). Some creatures drop seeds. Hazel trades starter seeds for vegetables. | Yes |
| 8 | Companion planting (neighbor bonuses) | **No.** Don't build it. |
| 9 | **Compost.** Kitchen scraps and hunting bones go in a compost bin. A scoop on a bed raises its Fine and Prize odds for one harvest. | Yes |
| 10 | **Crop collection.** A journal page: every crop, its best weight, who grew it. A finished page gives everyone a decor piece. | Yes |
| 11 | **Window boxes.** Give a villager flowers and they appear in their window box and garden with the grower's name on a tag. | Yes |
| 12 | **Healing brings things back.** Each greened patch brings one thing back: birds, butterflies, a wildflower path, a rare forage or a shy animal. The map shows the green spreading and the family board counts it. | Yes |
| 13 | **Treats for shy animals.** Farmers grow treats that lure rare animals for hunters and pet friends. | Yes |
| 14 | **Honey by flower.** A hive's honey takes the flavor of the most common flower within 6 m (clover, lavender, glowcap...). One flavor per hive, nothing to manage. | Yes, keep it simple (Nick) |
| 15 | **Pets help with your task (Nick).** Your pet joins in with whatever you're doing: you water, it waters the bed next to you; you plant, it plants one too. Pets arrive at the oath (day 9). Every pet does this, whatever the specialty. | Yes |
| 16 | **Greenhouse.** A Building unlock (Building 25). Holds up to four beds. Crops inside take one day less to grow (never under one day). | Yes |

## Stored (contract)

Per bed: id, owner, position, facing, size, crop, planted time, watered, compost, ripening days, weed. Per player: crop collection (best weight, first grown), compost in bag. Per world: rainy-day state, greened patches and what each brought back, window-box flowers per villager. Events (versioned, listed in `docs/event-log.md`): `bed_placed`, `crop_planted`, `bed_watered` (with `by` when a friend did it), `crop_harvested` (owner and harvester), `weed_pulled`, `land_healed`, `record_set`.
