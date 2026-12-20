# Skills, levels and getting better

Dec 19, 2026 · Fable, for Nick · Status: proposed, building may start. Numbers are starting values and live in data files so they can be tuned without code.

This is the rulebook for how a player grows. [trades.md](trades.md) says how each job plays. [tutorial-missions.md](tutorial-missions.md) is the eleven-day tutorial that teaches them.

## The short version

Jobs are simple on purpose (Nick, Dec 19): **do it a lot and you get better at it.** There is nothing to do "well" in a job, no timing and no technique to learn. The player's own skill lives in fighting, magic and getting close to animals.

| What | How you get it | What it gives |
| --- | --- | --- |
| **Level** | Doing the job. Never stops. | A little more and a little better, forever. |
| **Unlocks** | One every 5 levels. | New things to make or gather: building materials and designs, ores, weapon parts, things to craft from hides, better plants, recipes. |
| **Your own skill** | Practice, in fights and on the hunt. | Winning harder fights, medals, titles, a place on the family board. |

## The skills

Twelve to start. More weapon types join as they are built.

| Group | Skill | Levels from |
| --- | --- | --- |
| Job | Building | Felling trees, raising and restoring buildings, free building |
| Job | Farming | Planting, harvesting, forage bushes, healing tired land, animals |
| Job | Hunting | Tracking, studying, taking or befriending animals |
| Job | Mining | Stone, ore, geodes, The Deep |
| Job | Smithing | Forging, taking apart, reforging |
| Job | Cooking | Cooking, discovering recipes |
| Job | Tailoring | Making and dyeing clothes (arrives with Fen) |
| Arms | Sword, Hammer | Landing hits, parries and dodges in real fights. One skill per weapon type. |
| Magic | Your school | Casting in fights and in the village (arrives with Ambrose) |
| Hobby | Fishing | Catching fish |

The seven jobs are the bible's seven. Wood counts toward Building and stone toward Mining, so the first two things a player ever does start two bars moving.

A player's **total level** (all skills added up) shows on the name tag next to their title.

## Levels

- **No cap.** Every skill levels forever.
- **Fast early, steady forever.** The first five levels take about 3 minutes each. By level 20 a level takes about 10 minutes of that job. It never takes more than about 15 minutes of work at your own tier, at level 50 or level 500.
- **Each level matters a little less than the last**, so forever-levels never break the numbers.

### The math (starting values, in `skills.json`)

- XP to go from level L to L+1: `100 + 20 x (L - 1)`, capped at 2,000. The cap is reached at level 96 and stays there.
- A normal action gives 10 XP at material tier 1. A tier T material gives `10 x (1 + 0.5 x (T - 1))`. Better materials come from farther out and deeper down, so the pace holds as long as the player keeps moving outward. Staying on starter trees at level 100 is allowed, just slow.
- Specialty (chosen at the Naming Ceremony): 2 times XP in that one job.
- Fresh Start: 3 times XP in any skill where the player is under 80% of the family average. Mentor: 1.25 times for both players when two work the same job within 15 m and are 10 or more levels apart.
- Level bonus curve, used by every skill: `bonus(L) = L / (L + 40)`. Level 10 is 20% of the way to the ceiling, level 40 is half, level 100 is 71%, level 400 is 91%. Each skill says what its ceiling is (for example, Building's ceiling is double wood per tree).

A pace test reads the data files and fails if any level from 1 to 300 would take more than 15 minutes of at-tier work or less than 1 minute.

### What a level never does

- It never makes a tree fall in fewer swings (Nick's rule: more and better loot, not fewer swings).
- It never locks gear. Anyone can hold any weapon or tool.
- It never adds raw fighting power. Fighting power is gear, food and the player's hands. See "Health, stamina and power".

## Unlocks

Every 5 levels a job opens something new. The lists are in [trades.md](trades.md). Levels 5 to 30 are written. Later ones get written when the family gets close, from what they turned out to enjoy, and new regions keep adding more.

- The villager who owns the job mentions it the next time the player visits, in one line. Nothing pops up in the middle of a fight.
- The journal shows the next unlock for each job and how far away it is.
- From level 50 on, every 10 levels also gives a title or a cosmetic for that job (a carved axe handle, a smith's mark, an apron).

## Feats, challenges and records

These are for the player who wants to show what they can do. They give titles and cosmetics, never power.

**Feats** are one-time badges, mostly for fighting and exploring. The first player in the family to earn each one gets a line in the Chronicle. Examples: Not a Leaf Stirred (study ten kinds of animal in one day). Untouched (beat the Old Stump without being hit). First In (first to set foot in a new region).

**Challenges** are short repeatable tests with bronze, silver and gold medals, done with the normal controls. Three to start, all about the player's own hands:

| Villager | Challenge | Scored on |
| --- | --- | --- |
| Tobin | The Post: his spinning practice post | Hits, blocks and dodges without being clipped |
| Wren | Wren's Mark: wooden cutouts slide and pop up between the trees of her glade; hit them with the bow | Targets hit, time |
| Ambrose | On Purpose: hit his floating teacups with the right spell | Cups, time |

**Records** are the jobs' version: heaviest vegetable, deepest dig, largest elk, most trees felled, finest blade. The game keeps them without the player doing anything special, and they go on the family board at the Town Hall with names.

## Health, stamina and power

Fighting power does not come from levels. It comes from four places, and each one ties fighting back to the village.

| Thing | Comes from | Notes |
| --- | --- | --- |
| Weapon and armor strength | The smith, and loot | Sword tiers 1 to 150 exist. No level locks. |
| Stamina | **First tastes.** The first time a player eats each recipe, +1 stamina for good. | Starts at 100. Makes the cook and the farmer matter to fighters, and makes every new dish worth trying. |
| Health | **Firsts in the wild.** The first time a player is in the party that beats each boss or legendary creature, +5 health for good. | Starts at 100. Late joiners can replay the fight. |
| Moves | Sword, hammer and magic levels | See trades.md |

Short buffs stack on top: Well Fed from a meal, Keen from Tobin's grindstone.

### Run levels and gear tiers (starting values)

- Weapon power at tier T: `10 x 1.035^(T - 1)`.
- At run level R, creature health and damage scale by `1.035^(R - 1)`, up to R 150. A weapon of the same tier as the run always takes the same number of hits. Bringing a much better weapon makes it easy, which is allowed.
- Every 5 run levels creatures gain one new behaviour (a feint, a second charge, a pack call). Past run level 30, each run rolls one or two **twists** (Thorned, Swift, Twinned, Moonlit, Heavy) so run 200 is still a different fight from run 199.
- No damage numbers on screen (Nick's rule). Health bars only.

## Staying fresh at high levels

A job at level 100 has to still be fun. Six things do that, and every job in trades.md uses all six.

1. **Levels** keep coming at the same pace.
2. **Unlocks** every 5 levels: new materials, ores, parts, designs and recipes.
3. **Material tiers** come from new regions and deeper bands, added by drops forever.
4. **Collections**: a journal page per job (crops, ores and gems, creatures, recipes, weapon parts). Finished pages give decor for everyone.
5. **Records**: biggest pumpkin, deepest dig, largest elk, on the family board with names.
6. **Harder fights**, challenges and feats for the player's own skill, with new ones added per region.

## What the game stores (contract)

Host-owned, saved, synced to every player, and it survives a save and reload.

- `World/skills.json`: per skill `id`, `group`, `owner` (villager), `ceiling` text, `unlocks` (level, id, name), XP table constants and the per-action XP table.
- Per player in the save: `skills {id: {xp, level}}`, `feats [id]`, `medals {challenge: {best, medal}}`, `tastes [recipe id]`, `firsts [boss id]`, `specialty` (empty until the oath).
- Event log, version 1 each: `skill_level_up` (actor, target skill, details level), `unlock_earned`, `feat_earned`, `medal_earned`, `first_taste`, `record_set`. XP itself is not logged, only what a person would tell a story about.
- The host awards XP only for actions it accepted. A client cannot grant itself XP.
- Old saves load with every skill at level 1 and nothing lost.

## Decided by Nick, Dec 19

- No timing in any job, and nothing to do "well". Jobs level by doing and unlock more.
- Trees just fall. No aiming them.
- Mining has no listening or seams. Higher levels unlock more ores.
- Farming is plant and water. No hoeing, no seasons. Higher levels mean better plants and more per harvest.
- Geodes are a small thing. Mort cracks the first one and shows what they are for.
- Homestead stakes can go anywhere far enough from the village for it to grow.

## Still proposed

1. Advanced sword moves that are already built (the leap, the three-stroke twist, the shield counters) would open through Sword levels instead of all being there on day 4.
2. Stamina from first tastes and health from boss firsts.
