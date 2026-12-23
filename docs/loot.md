# The loot bible

Dec 22, 2026 · Fable, for Nick · Status: **approved by Nick, Dec 22, 2026 ("Concur with the whole thing").** Nick's plain-language copy is the Claude Doc "The loot bible". His marks there win over this file.

This is the rulebook for everything players find. Item rows are in [loot/loot.json](loot/loot.json). That file is the design catalog. The game reads `unreal/World/items.json` (the master list of everything that exists today) and `unreal/World/drops.json`. `unreal/Tools/check_loot.py` keeps the three in step. Places and creatures come from [biomes.md](biomes.md), decor from [home-decor.md](home-decor.md), outfits from [outfits/](outfits/README.md).

`python3 docs/loot/check.py` checks the rows against the rules below. `python3 docs/loot/simulate.py` prints every number quoted here.

## What loot is for

Every item does at least one of these. An item that does none is not made.

1. **Makes you stronger:** sword, vest, arrow tips, charms, runes, food.
2. **Makes your place yours:** trophies, plushies, furniture, clothes, patterns.
3. **Grows the village:** pooled projects everyone can see, the museum, shop shelves.
4. **Gives you a story:** red box finds, firsts and records.

Creature goods must do the first three, so the player always has a choice to make.

## Rules

1. A creature's signature drop falls every time. Luck decides only the extras.
2. The place and the run level decide the loot. Player level and skill level never change a drop table. (Existing exceptions stay: Hunting level raises Fine odds, Mining level raises geode odds.)
3. Gear grows. A found weapon brings a shape or a trick, not the same sword with a bigger number.
4. Every chance has a `sure_by`. No drop may be added without one.
5. Falling costs nothing by default. The host's "lose items" setting can only drop collected goods. Weapons, vest, charms, runes, patterns and red box finds are never lost.
6. Nothing is bound. Any item in a pouch or satchel can be given to another player.
7. A learned pattern never drops for that player again. When all are known, the roll gives two more of the boss's signature goods.
8. Red light on the ground means a red box and nothing else.
9. Hazels never buy power. Nothing is sold for real money.
10. Quality (Fine, Prize, Masterwork) and rarity are separate fields.

## Where each kind lives

| Kind | Home | Limit | Loses on defeat (host option) |
| --- | --- | --- | --- |
| `plain_goods` | Village stock | None | Never, it is already home |
| `foe_goods` | **Pouch**, per player (new) | None | Goods picked up on this trip |
| `animal_special` | Satchel | About 20 slots | Pieces from this trip |
| `weapon`, `charm`, `rune` | Satchel | About 20 slots | Never |
| `living` | Satchel until planted or stabled | About 20 slots | Never |
| `plushie`, furniture | Decor storage | None | Never |
| `pattern` | Journal | Learned once | Never |
| `red_box` | Satchel until opened | One slot | Never |

Overflow goes to a crate at the owner's home, the same way the farm's delivery crate works.

## Gear that grows

**Sword or hammer.** Reforging stays as built: one won trip pays for one level.

- Levels 1 to 25 keep today's `DeepWood::Health`, `Harm` and `Edge`.
- From 26 to 150, each of the three is multiplied by `1.035` per level, starting from its value at 25. This replaces the `1.035^(R-1)` line in [progression.md](progression.md).
- Why: on today's straight line, a trip 5 levels above the sword is 15% tougher at level 25, 9% at 50 and 5% at 100. On the joined curve it is 19% at every level, so a dare stays a dare.
- Past 25, a level costs goods from **two different places**, and the player picks which. No single place becomes a gate.
- Every tenth level changes how the sword looks. A 3.5% step alone cannot be felt.

**Trail vest (new).** Creature damage already rises 6% a level and nothing answers it. The vest divides damage by the same curve, so vest level = trip level feels like level 1.

- Worn under any outfit and never seen. Upgrading it changes nothing on screen. Clothes stay looks only. Red box outfits keep their single perk.
- Tobin raises it until Fen arrives. Price: 2 Moss hide and 3 Bramble fiber a level, up to 25.

**Arrow tips.** As in biomes.md.

**Found weapons and parts.** The blade sets damage and reach, the guard the parry window, the grip speed and stamina, the pommel one perk. Only the blade carries a level. When a player swaps blades, the weapon keeps the higher of the two levels. Guard, grip and pommel effects are fixed per part and never scale, or the parry window would grow without end.

## Odds

| Drop | Chance | `sure_by` | Average |
| --- | --- | --- | --- |
| Thornling plushie, per kill | 1/40 | 80 | 34.7 |
| Wisp plushie, per kill | 1/25 | 50 | 21.8 |
| Mossback plushie, per kill | 1/10 | 20 | 8.8 |
| Giant Old Stump plushie, per win | 1/8 | 16 | 7.0 |
| The Old Stump's acorn, per win after the first | 12% | 16 | 7.2 |
| Found weapon, per win | 1/5 | 8 | 4.2 |
| Found pattern, per win | 1/6 | 8 | 4.6 |
| Red box, per hard run | 31% | 4 | 2.5 |

Set odds from how many of the creature a trip holds. The three small plushies all land about once every 3 trips.

**The Old Stump** drops `3 + level/4` heartwood. At the old `2 + level/4` it exactly equalled the sword price, so a solo player who reforged to 25 ended with 0 heartwood and about 220 Thorns, 65 Wisp glow, 33 tusks, 139 Bramble fiber and 68 Moss hide. One more each trip is what pays for the Long Table and later for heartwood furniture.

## Sharing

| Loot | Who |
| --- | --- |
| Plain goods | Village stock, one set |
| Creature goods | Each player on the trip, a full set into their own pouch |
| Rare rolls | Each player separately, own counter |
| Animal specials | Whoever took the animal |
| Red box | First to grab it, host decides |

- Eligible: on the trip when the creature falls, down or not. A player who joins mid-trip shares from then on.
- This replaces `DeepGain` multiplying the smith's goods by party size into the village stock. There, one player can spend everyone's share, and a visitor's goods stay behind when they go home while their sword level travels.

## Village projects

Two or three are open at a time on the notice board. Any player adds goods from their pouch, a few or many. The board shows the total, not who gave most. A finished project appears overnight, stays for good and feeds Hearth.

| First projects | Goods for one player |
| --- | --- |
| The Lantern Walk | 30 Wisp glow |
| The Rose Arch | 60 Thorns, 20 Bramble fiber |
| The Long Table | 12 Heartwood, 6 Mossback tusks |

Add half again for each further player, capped at 3 times.

## Red boxes

Nick's rules in the [bible](bible.md) stand. What they need to work:

- **Level picker.** Today each win raises the next trip by one and pays for one sword level, so a player who keeps up is never under-geared and would never see a box. The marker offers any level up to best + 1, and from 25 a **dare**. Lift `DeepWood::TopLevel` (25) first.
- **Hard run:** run level at least 25 and at least 5 above the weakest sword on the trip. Use the weapon each player carried in.
- **Counter:** one per village, saved. It moves only when a hard run is won.
- **Deck:** the host shuffles all red box IDs once and deals from the top, so nothing repeats until the deck is empty. New cards go into the undealt part. Save the order.
- **Opening:** a scene at home. Everyone present gets a small keepsake for decor. The finder gets the item.
- **Record on the item:** finder, place, run level, day, party.

First deck: `redbox_01` to `redbox_20` from the outfit catalog and the 12 in loot.json.

## Engineering contract

**Item list.** `World/items.json`, one row per item, keyed by a permanent snake_case ID. Saves, events and prices use the ID and never the display name. Today `FBagItem.Item` holds display text such as `Heartwood`, so a rename would orphan it.

**Stacks and individuals.**
- A stack is `{id, count, quality, maker, origin, mark}`, which is today's `FBagItem` with an ID.
- An individual is `{uid, id, level, parts, name, history[]}` for weapons, the vest and red box finds. The host mints `uid`. History keeps the first line and the latest 11.

**Drop tables.** `World/drops.json`: per creature `always`, `sometimes`, `rare`. Each roll has `item`, `chance`, `sure_by`. Region updates and DM drops add rows in their own files.

**One roll function.** Everything, geodes included, goes through one host-side function:

`Roll(player, table, trip seed, creature index)`

- Seeded from the trip and the player, not `FMath::FRand`, so a report can be replayed and tests are repeatable.
- Counters are stored per player as `{item: misses}`. A hit resets the counter.
- Roll once per fall. Save the result with the fall, so a crash or reload cannot roll again.

**Grant once.** A grant has an ID made from trip, creature and player. The host ignores one it has already applied. Spending checks and removes in one step, as `ReforgeTick` does.

**Visits.** Pouch, satchel, vest, counters and learned patterns travel in the visiting profile. Village stock, projects, the red box counter and the deck stay with the host. `KnownBag` must accept every ID in the item list and still refuse unknown ones. On merge, an individual `uid` already present is not added again. If an item was given away on a visit, the giver's home copy must drop it when the newer profile wins.

**Old saves.** Map each display name to its ID through an `old_names` list. Existing Deep Wood goods in the village stock stay there. The anvil spends from the player's pouch first, then the stock, so nothing is lost.

**Network.** Send a player's pouch and satchel to that player only. Send shared stock and projects to everyone. A trip grants a handful of kinds over many minutes, so ordinary replicated arrays should be enough. Measure it with 8 players.

**Events, version 1:** `loot_gained` (actor, creature, goods by ID), `item_given`, `pattern_found`, `project_given`, `project_done`, `vest_raised`, `weapon_taken_apart`, `red_box_dropped`, `red_box_found`, `red_box_opened`. Keep `deep_loot` readable for old logs.

**Watch for:** player `Life` is a `uint8`. The vest divides incoming damage and must not raise health, which tops out at 255.

## Checks before any part is called done

- `check.py` rules move into CI once the game reads the files.
- 100,000 rolls per table land within 2% of the averages above, and no player passes `sure_by`.
- With 4 players: each pouch holds a full set, one player reforging leaves the others' goods alone, and a mid-trip reload grants nothing twice.
- Two players grab one red box. Exactly one gets it on every copy.
- A visitor earns goods, goes home and still has them. An item given away on the visit is gone from the giver's home save.
- A save from today opens with its goods, sword level and name intact.

## Build order

1. **L1 Foundation.** Item list, drop tables, roll function, counters, pouches, old saves. The Deep Wood plays the same. How it was built:
   - The pouch, drop tables, counters and `loot_gained` use permanent IDs. The bag and stockpile still hold display names, so the master list also has `old_names`, and a renamed item is found again when an old save opens.
   - The acorn sits in the pouch until the satchel has slots.
   - Pouches travel with the rest of the hunt state to every player, as bags do today. Sending each only to its owner can come later.
   - Geodes keep their own promise in `forge.json` for now. Handing pouch goods to another player is still to build.
2. **L2 Somewhere to spend it.** Trail vest, found building patterns, the three village projects, the extra heartwood, the level picker and the curve past 25. The three small plushies need decorating (H1) first. How it was built:
   - The vest is `FArcher.Vest`, raised with key 4 at the anvil. `FThorn::Blow` is the only place it changes a hit.
   - Six patterns in `World/building.json` have `"found": "old_stump"`. The Old Stump's `pattern` row in `drops.json` rolls for one the player does not know, 1 in 6 and sure by the 8th win. When all six are known it pays 2 Heartwood.
   - `World/projects.json` lists the projects. A number key at the noticeboard gives a few of each good. The price is set by the number of named players when the first goods go in, and the project goes up at the next sunrise. Hearth does not count projects yet.
   - The marker offers every level up to one past the best, with 1 and 2. Swords and vests stop at 25 and trips at 150.
   - Goods show on the right of the screen with the new total.
3. **L3 Red boxes.** Race, opening, deck, and the dare from level 25.
4. **L4 Found weapons and parts.**
5. **L5 onward.** Each new place brings its rows.

## Decided by Nick, Dec 22, 2026

1. Creature goods go to each player.
2. One vest with a level, with no visuals. Clothes are looks only, except red box outfits.
3. A red box run is 5 or more levels above the weakest sword.
4. A sword keeps its level when parts are swapped.
5. Everyone at a red box opening gets a keepsake.
