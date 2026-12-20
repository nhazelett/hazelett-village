# Decorating your home

Dec 19, 2026 · Fable, for Nick · Status: approved to build (Nick, Dec 19). Numbers are starting values in data.

Nick wants home customization on the level of Palia: lots of furniture, plushies and stuffed animals, and a home that looks like the person who lives in it. This is also the main answer for family members who do not want to build.

## The idea

- **Decorating is separate from building.** Building is walls and roofs. Decorating is everything you put in and around them. Anyone can decorate, whether they built their home, bought it from Ezgi or were given it.
- **Everything you do can go on a shelf.** The game already makes things worth showing: Prize vegetables, pies, hides and trophies, a named sword, gems from geodes. Decor is where they end up.
- **Plushies are the collectible.** There is a plushie of every creature, animal and villager in the game.
- **Nothing here is ever sold for real money, and nothing comes from a paid lucky box.**

## Decorate mode

One button opens it while standing on your own homestead (any ground within your plot, indoors or out) or in a shared village spot that allows it.

- Pick an item from your decor storage. A see-through preview follows where you look.
- **Grid by default.** Items snap to a small grid and to wall, floor and ceiling surfaces. Rotate in steps.
- **Freeform toggle.** One key turns the grid off: items go exactly where you point and rotate smoothly, so a chair can tuck under a table.
- **Things sit on things.** Tables, shelves, mantels, beds and windowsills have surfaces that hold smaller items. Wall items hang on walls. Rugs lie under furniture.
- **Move and pick up.** Point at a placed item to move it or take it back. Picking up is always a full return. Picking up a table brings what was on it along, into storage.
- **Wallpaper, flooring and paint** are owned once and can be applied to as many rooms as you like.
- **Decor storage has no size limit** and is separate from the bag.
- **Limit per home:** 500 placed items to start, raised after measuring with 8 players in one house. The counter shows only when a home passes 400.
- Only the owner decorates a homestead, unless they tick "family can decorate here". Anyone can look.

## Where decor comes from

| Source | What it gives |
| --- | --- |
| Building levels | Furniture sets in the same steps as building materials: rough, timber, stone, carved |
| Hunting levels | Rugs, throws, wall mounts, antler racks |
| Farming | Prize vegetables for the table, flowers in vases and window boxes |
| Cooking | Any dish as a display plate |
| Mining | Gems and crystals as shelf pieces and lamps |
| Smithing | Weapon racks and stands that hold a real weapon, lanterns, hinges and hooks |
| Tailoring (Fen) | Curtains, cushions, quilts, and plushies |
| Fishing | Fish in bowls and tanks, mounted trophy fish |
| Villagers | A gift from each as friendship grows, in their own style |
| Festivals and the Balloonist | Things that cannot be made |
| Runs | Decor from the place the run went, per the bible |

Display items remember where they came from: the pie shows its baker, the hide shows who took it and where.

## Plushies

- **One for every creature, farm animal, pet, mount and villager.** Thornling, Mossback, Wisp, the Old Stump, Buttons, Soot, Pip, Baxter, Duchess, and a plushie Mayor that is, of course, smiling.
- **Three ways to get them.** Fen sews the common ones once the player has met the creature. Creatures rarely drop their own. Villagers give theirs as a friendship gift.
- **Two sizes.** Small sits on a shelf or a bed. Giant sits on the floor and can be sat against. Giant ones come from festivals and from beating a boss.
- **Giftable.** Any plushie can be handed to another family member.
- **A page in the journal** shows which the player has and which the family has between them.
- Baxter will carry one around if it is left on the floor.

## Visiting

- Any family member can walk into any home.
- Villagers who pass a decorated home sometimes comment on one specific thing in it.
- A guest book by the door: visitors can leave one short note.

## What the game stores

Host-owned, synced and saved, like everything else.

- Per homestead: a list of placed items, each with item id, position, rotation, what it is resting on, its colours, and its history if it has one.
- Per player: decor storage (item id and count, plus unique items with history) and plushies collected.
- Events, version 1: `decor_placed`, `decor_removed` (both rate-limited in the log to one line per decorating session with a count), `plushie_found`, `plushie_given`.
- Item definitions in `World/decor.json`: id, name, category, size, which surfaces it can sit on, which surfaces it offers, colour zones, source.
