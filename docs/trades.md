# How each job plays

Dec 19, 2026 · Fable, for Nick · Status: proposed, building may start. Read [progression.md](progression.md) first for levels and unlocks.

Jobs are simple on purpose (Nick, Dec 19): do it a lot and you get better. Each one below has:

- **The loop**: what the player does, minute to minute.
- **What levels give**: what creeps up with every level.
- **Unlocks**: something new every 5 levels.
- **Forever**: what keeps it going at level 100.

Rules that apply to all of them (from the bible): plain materials go straight to the shared stockpile, crafting never takes more than 20 seconds, nothing is a daily chore, and nothing punishes a player for skipping it. Three to five swings per tree or rock at every level.

---

## Building (Bramble)

**The loop.** Cut down trees, bring the wood, and put buildings up. Three ways to build, and the player picks: carry materials to a staked lot and the villagers raise it, restore a ruin, or free-build piece by piece. Cutting trees and building both level it.

**What levels give.** More wood per tree, up to double, and better odds of a surprise find (a bird's nest, honeycomb, a burl for carving).

| Level | Unlocks |
| --- | --- |
| 1 | Floors, walls, doors, roofs and stairs in wood and stone |
| 5 | Village fences, plain plaster, chevron planks, 3 by 3 gardens. Later: benches, simple furniture, signs |
| 10 | Curved timber braces, honeycomb wood, fitted boulders. Later: rain barrels |
| 15 | Stone lanterns, diamond brick, 4 by 4 gardens |
| 20 | The compass rose, checkered slate roofs. Later: chimneys, sprinklers |
| 25 | Pattern book: save a building and let anyone help raise it. The greenhouse |
| 30 | Carved trim and fine furniture |

**Building outside the village (Nick, December 22, 2026: "Lots of wood and patterns, lots of stone and patterns").** Past the village, **B** opens the workshop: 15 kinds of piece in 57 patterns across wood, stone, timber and plaster, and brick and tile. The full list, with prices and the level each pattern opens at, is `unreal/World/building.json`. Every kind of piece works from level 1, and a new pattern or two opens at almost every level up to 20. Pieces snap together, corners, gable ends and roof edges finish themselves, and taking a piece down pays back everything it cost. Nobody has to build to get on in the story.

**Forever.** New wood and stone from each region bring new looks. Restorations out in the valley. Automation for other jobs. Record: most trees felled, tallest building.

---

## Mining (Tobin shows the basics, Mort owns it)

**The loop.** Find a rock, swing the pick, carry home stone and ore. Now and then a geode falls out.

**What levels give.** More ore per rock, up to double, and a better chance of a geode.

| Level | Unlocks |
| --- | --- |
| 1 | Stone and iron |
| 5 | Coal |
| 10 | Copper |
| 15 | Silver |
| 20 | Gold |
| 25 | Crystal |
| 30 | Deep iron |

A rock the player cannot mine yet says what level it needs. Deeper bands of The Deep carry the later ores.

**Geodes.** A plain-looking lump that drops from any rock now and then. Before Mort arrives it just sits in the bag. When he does, a short scene shows him cracking the first one and explaining what is inside: gems, which go into charms and the smith's inlays. After that anyone can take geodes to his bench.

**Forever.** The Deep goes down without end, in bands, each with its own ore, light and creatures. Family depth record. Fossils and relics for the museum. New ores with each region.

---

## Smithing (Tobin)

**The loop.** Pick what to make, pick the metal and the parts, hold the button for a few hammer blows, and take away something with your name on it. No timing game.

**Why it matters.** Blade, guard, grip and pommel each change something the wielder can feel (damage and reach, parry window, speed and stamina, one small perk). More parts means more kinds of weapon to make.

**What levels give.** Better odds of Fine and Masterwork quality, and the tier of part a smith can forge: a level 40 smith can forge up to tier 40 parts. Found weapons of any tier can be used by anyone.

| Level | Unlocks |
| --- | --- |
| 1 | Tool heads, and the starter blade, guard, grip and pommel |
| 5 | Taking weapons apart for their parts. A second blade shape |
| 10 | Reforging: raise a weapon's tier and keep its name and history. New guards |
| 15 | New grips and pommels. Hammer heads |
| 20 | Gem inlays |
| 25 | Restyling: change the look of any weapon |
| 30 | Long blades, and a maker's mark of your own design |

**Forever.** 150 sword tiers, then other weapon types, each with its own parts. Village projects (the bell, the weathervane, the town clock). Heirlooms that list their own history.

**Reforging at Tobin's anvil.** After the Old Stump, any player can raise their own sword a level with goods from the Deep Wood. One won trip pays for one level. The level 10 unlock stays for smiths: reforging other weapons, and other people's.

**Also for everyone.** Better axes and picks from the smith. The grindstone gives Keen (a sharper edge for about 20 minutes).

---

## Hunting (Wren)

**The loop.** Simple, like Palia (Nick, Dec 20). Find an animal, then choose: study it, take it, or befriend it. Taking it is one to three arrows from the bow, and arrows never run out. What comes home (meat, hides, fur, feathers, antler, bone) gets made into things. Every place, animal, foe and drop is in [biomes.md](biomes.md).

**No stalking.** An animal bolts only if a player sprints straight at it, or after the first hit. No wind, no crouch meter, no timing. Aiming the bow is the only hand skill, the same aim as in a fight.

**Arrows.** Unlimited. Upgrades replace ammo: stronger tips from the forge, and special tips (barbed, glow, net, fire, frost) made from foe materials. One type is equipped at a time.

**Three endings.**

- **Study**: stay within 5 m of a calm animal for three seconds. It goes in the family bestiary with the finder's name. This is the first lesson and needs no weapon.
- **Take**: shoot it. Small animals take one arrow, deer two, big animals three or four. Hides keep the animal's exact markings and a tag saying who and where. Pet and companion species can never be taken.
- **Befriend**: leave the right food over a few visits. This is where rescued pets come from.

**What levels give.** Better odds that an animal is a glowing Fine specimen, with Fine drops. Around level 10, focused hunting: set Food or Upgrades before heading out to lean what creatures drop.

| Level | Unlocks: things to craft from what you bring home |
| --- | --- |
| 1 | Hide rugs and throws |
| 5 | Leather grips for the smith, a bigger satchel |
| 10 | Wall mounts and trophy plaques |
| 15 | Drum heads and strings for the band, feathered hats |
| 20 | Saddles and mount blankets |
| 25 | Antler chandeliers and racks |
| 30 | Legendary trophies, and the horn that calls a group hunt |

**Forever.** New creatures per region. Naming rights in the bestiary. Legendary named animals. Records for the largest of each kind.

---

## Farming (Hazel)

Full design, decided by Nick on Dec 20: [farming.md](farming.md).

**The loop.** (Hazel's first lesson uses a garden she has already built.) Put down a garden anywhere, plant it, water it with one splash, come back tomorrow and pull it up. No hoeing, no rows, no seasons: everything grows all year. Your beds are yours and so is the harvest, but friends can water or harvest for you while you're away.

**What levels give.** Better plants and more of them: more per harvest, up to double, and better odds of a plant coming up Fine or Prize (visibly bigger, worth more to Mags and at the fair).

| Level | Unlocks |
| --- | --- |
| 1 | Small gardens, the starter vegetables |
| 5 | Berries and herbs |
| 10 | Flowers, which are also dyes |
| 15 | Grain and pumpkins |
| 20 | Farm animals. Ripening: leave a garden longer for a guaranteed best harvest |
| 25 | Fruit trees and beehives |
| 30 | Giant vegetables for the fair |

Bigger gardens, the rain barrel, sprinklers and the greenhouse come from Building.

**A greener valley.** Grey, tired ground turns green around a planted garden over a few days, for good, and each healed patch brings something back. The player does nothing extra for it.

**Forever.** New seeds from each region. Animals. The crop collection. Heaviest-vegetable records. The valley turning green on the map.

---

## Cooking (Mags)

**The loop.** Put one to three ingredients in the pot, wait a few seconds, see what it became.

**The hook.** Recipes are discovered, not handed out. The right combination makes a named dish and the journal records who found it first. Anything else makes Mystery Stew, which is edible, slightly helpful, and gets a comment from Mags. Every new region brings ingredients nobody has tried together.

**Why fighters care.** A meal gives Well Fed for about 20 minutes. And the first time a player eats each recipe, they gain +1 stamina for good. A cook who keeps finding new dishes makes the whole family stronger.

**What levels give.** Stronger and longer Well Fed, up to double.

| Level | Unlocks | What it does |
| --- | --- | --- |
| 5 | Seasoning | Add one extra ingredient to lean a dish's buff one way |
| 10 | One pot | Cook once, feed the whole party |
| 15 | Trail food | A meal whose buff is not lost if you fall in a fight |
| 20 | Signature dish | Name a recipe of your own. Villagers start asking for it |
| 25 | Bait meals | Food for befriending shy animals |
| 30 | Banquet | Lay the festival table: one buff for the whole village for the night |

**Forever.** The recipe book grows with every crop, creature, fish and region. Each villager has favourites to work out. Living food shops sell what the family actually cooked.

---

## Fighting (Tobin arms you, Wren leads you out)

**The loop.** Already built and already the thing Nick has spent the most time tuning: light chain, heavy, block, parry, dodge, lock-on.

**How it gets better, in order of weight:**

1. **The player.** Reading wind-ups, perfect dodges and parries. This is most of it, as in the games it borrows from.
2. **Gear.** Weapon tier and parts, from the family's smith. The biggest lever a player can pull between fights.
3. **Skill.** Each weapon type has its own skill. Sword levels add damage and make the same moves wilder (Nick, December 23, 2026).
4. **Body.** Stamina from first tastes, health from boss firsts.
5. **Preparation.** Well Fed and Keen before a hard run.

Every sword move is open from the first swing: "it needs to be fun, like, now, and then higher level means higher damage and the attacks get even more absurd" (Nick, December 23, 2026). Each level adds 4% damage up to level 30 and 1% after that.

| Sword level | What gets bigger |
| --- | --- |
| 1 | Four light hits, heavy, block, roll, both counters, finisher, spinning leap and its three-stroke twist |
| 5 | Every cut can hit one more foe |
| 10 | Heavy hits everyone around you |
| 15 | The spinning leap reaches much farther |
| 20 | Every attack reaches farther |
| 25 | The fourth hit clears a whole crowd |
| 30 | Every attack hits everyone it reaches |

The hammer gets its own six. Each new weapon type brings six more, so there is always a fresh level 1 to pick up.

**How the other side gets better.** Run levels never stop. Creatures learn a new behaviour every 5 run levels. Past level 30, runs roll twists. Red boxes drop only when the run is harder than its weakest member. See progression.md.

**Feats** are where a fighter shows off: Untouched, Old Stump with a level 1 sword, a full glade with no blocks.

**Challenge.** None at the practice dummy (Nick, December 21, 2026). It stays by the forge for practice swings.

---

## Magic (Ambrose)

**The loop.** One spell button. One school per player, chosen once.

**The hook.** Each school is useful in a fight and in the village, and spells leave marks in the world that another player's spell can react with (fire and wind, vines and spirit). Two people casting together is better than either alone.

**Where skill shows.** Weaving. A spell cast on the right beat inside a melee combo is a Woven cast: stronger, and it costs nothing. Casting whenever is fine. Casting on the beat is mastery.

**What levels give.** Shorter recovery between casts and bigger effects, up to double.

| Level | What opens | Destruction | Summoning | Wild | Trickery |
| --- | --- | --- | --- | --- | --- |
| 1 | Signature | Fireball | Spirit fox | Grabbing vines | Blink |
| 5 | Travel trick | Rocket jump | Ride your spirit | Climbing vine | Swap places |
| 10 | Second spell | Chain lightning | Second spirit form | Thorn wall | Decoy |
| 15 | Village power | Light forges, clear boulders | Helpers that fetch and carry | Faster crops, living bridge | Wind for the mill, home portal |
| 20 | Weave | Spell inside a combo | same | same | same |
| 25 | Third spell | Firestorm | Pack call | Root stampede | Rewind five seconds |
| 30 | Campfire flourish | Flames dance to the song | Spirits dance | Blossoms round the ring | Shadow shows in the smoke |
| 40 | Finale | Meteor | Spirit guardian | Walking tree | Time stop |

**Forever.** Runes found deep in runs change a spell's shape (wider, chained, lingering), so two Destruction players can cast very differently. Pair spells between schools. Duet finales.

**Challenge.** On Purpose, with Ambrose.

---

## Tailoring and fishing

Both come after the tutorial and get their own pages when their villagers are next.

- **Tailoring (Fen).** Cheap recipes, never a big material ask. Skill is taste: villagers copy the best-dressed player, and requests are about a look, not a number.
- **Fishing (hobby).** The one true mini-game. Rare fish come from knowing the place, time and weather, with a gentle pity boost.

---

## How the jobs hold each other up

| Job | Needs | Gives |
| --- | --- | --- |
| Building | Tools from the smith, stone from the miner | Homes, restorations, automation for every job |
| Mining | Tools from the smith, food | Ore for the smith, gems for inlays and charms, stone for builders |
| Smithing | Ore, wood for handles, hides for grips | Tools for every job, weapons for every fight |
| Hunting | Weapons, food, the cook's bait | Meat for the cook, hides for the tailor and smith, pets |
| Farming | Tools, the builder's watering | Ingredients, dyes, feed, a greener valley |
| Cooking | Everything edible | Stamina for good, buffs for every run |
| Fighting and magic | All of the above | Rare materials and decor from places nobody else can reach |
