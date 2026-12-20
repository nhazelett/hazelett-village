# Skills, levels and getting better

Dec 19, 2026 · Fable, for Nick · Status: proposed, building may start. Numbers are starting values and live in data files so they can be tuned without code.

This is the rulebook for how a player grows. [trades.md](trades.md) says how each job plays. [tutorial-missions.md](tutorial-missions.md) is the eleven-day tutorial that teaches them.

## The short version

Three things grow, and they are kept apart on purpose.

| What | How you get it | What it gives | Who it is for |
| --- | --- | --- | --- |
| **Level** | Doing the job. Never stops. | A little more, a little better, forever. | Everyone who likes watching a number go up. |
| **Techniques** | One every 5 levels. | A new thing you can DO, not a bigger number. | Keeps a job fresh at level 30 the way it was at level 3. |
| **Clean work, feats and challenges** | Doing it well with your own hands and head. | Bonus loot, faster levels, medals, titles, bragging rights. | The player who actually got better. |

Nobody ever fails a job action. Pressing the button always works. Doing it well just pays more.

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
- Clean work gives 1.5 times the XP of the same action done plainly.
- Specialty (chosen at the Naming Ceremony): 2 times XP in that one job.
- Fresh Start: 3 times XP in any skill where the player is under 80% of the family average. Mentor: 1.25 times for both players when two work the same job within 15 m and are 10 or more levels apart.
- Level bonus curve, used by every skill: `bonus(L) = L / (L + 40)`. Level 10 is 20% of the way to the ceiling, level 40 is half, level 100 is 71%, level 400 is 91%. Each skill says what its ceiling is (for example, Building's ceiling is double wood per tree).

A pace test reads the data files and fails if any level from 1 to 300 would take more than 15 minutes of at-tier work or less than 1 minute.

### What a level never does

- It never makes a tree fall in fewer swings (Nick's rule: more and better loot, not fewer swings).
- It never locks gear. Anyone can hold any weapon or tool.
- It never adds raw fighting power. Fighting power is gear, food and the player's hands. See "Health, stamina and power".

## Techniques

Every 5 levels, up to level 50, a skill teaches one technique: a new verb, a new sense or a new option. The lists are in [trades.md](trades.md). Levels 5 to 30 are written. Levels 35 to 50 get written when the family gets close, from what they turned out to enjoy.

- The villager who owns the job teaches it. The next time the player visits them after reaching the level, they get a short line and a 20-second lesson. Nothing pops up in the middle of a fight.
- From level 50 on, every 10 levels gives a title or a cosmetic for that job (a carved axe handle, a smith's mark, an apron), and the numbers keep creeping up.

## Clean work: the player getting better

Every job has one way to do its basic action well. It is always a matter of knowing, reading or choosing, never of timing a button press (Nick, Dec 19: no timing in jobs; timing stays in fighting and fishing). It happens in the world with the normal buttons, with no pop-up and no meter, and the plain way still works.

| Job | Clean work is | The tell |
| --- | --- | --- |
| Building (felling) | Choosing where the tree falls, by where you stand. A tree that lands on open ground is a clean fall | The lean of the tree and what is behind it |
| Mining | Tapping first, then striking from the side the seam shows on | The sound of the tap and the seam itself |
| Farming | Knowing, not timing: the right seed in the right place and season | Hazel's almanac page fills in |
| Hunting | Getting close unseen, and one well-placed shot | The animal's ears and head |
| Smithing | Knowing which parts and metals make the weapon someone asked for | The request card and the journal |
| Cooking | Knowing which ingredients make which dish | The recipe page |
| Fighting | Perfect dodge, parry, and landing a spell on the beat of a combo (timing belongs here) | Already in the game |

**Clean work rings.** A clean fall or a clean strike plays the next few notes of whatever song the band last played. Four in a row finish the phrase. Other players hear it softly from across the clearing. Bramble, if he is in earshot, answers a finished phrase with a lick on the banjo. This is the game's sound for "that was good" in every job.

What clean work pays:

- 1.5 times XP.
- Extra loot from that tree or rock (two extra pieces), and a better chance at the job's surprise finds.
- A running count in the journal ("62% of your trees fall clean" over the last 100, plus best streak). Players who like numbers get a number that is about them, not their character.

Smithing and cooking are a short timer with a good animation. Their skill is knowledge.

The host decides whether a fall or a strike was clean from where the player stood and where the tree landed, so it is the same for everyone on any connection.

## Feats and challenges

**Feats** are one-time badges for things a player proved they could do. They give titles and cosmetics, never power. They go in the journal and the first player in the family to earn each one gets a line in the Chronicle.

Examples: Ring the Phrase (four clean falls in a row). Not a Leaf Stirred (study an animal from 3 m). Untouched (beat the Old Stump without being hit). Lump Sum (crack ten geodes). Whole Table (one dish from every villager's favourite list).

**Challenges** are each villager's own repeatable test, done in the world with the normal controls. One to three minutes. Three medals: bronze, silver, gold. Bronze is easy and is where every player meets the idea. Gold needs real practice. Best scores go on a family board at the Town Hall, with names.

| Villager | Challenge | Scored on |
| --- | --- | --- |
| Bramble | Where It Lands: drop five trees onto his chalk marks | How many land on a mark |
| Tobin | The Post: his spinning practice post | Hits, blocks and dodges without being clipped |
| Wren | Quiet Feet: reach the stump in her glade without one animal bolting | Time, animals spooked |
| Hazel | Prize Row: guess what her six mystery seeds will be from the seed and the soil | Right guesses |
| Mags | What's In It: taste her stew and name the ingredients | Right guesses |
| Mort | Good Ear: tap ten rocks, say which hide something | Right guesses |
| Ambrose | On Purpose: hit his floating teacups with the right spell at the right moment | Cups, time |

Medals are personal. A bronze in any four is mission 9.1, "Try your hand".

## Health, stamina and power

Fighting power does not come from levels. It comes from four places, and each one ties fighting back to the village.

| Thing | Comes from | Notes |
| --- | --- | --- |
| Weapon and armor strength | The smith, and loot | Sword tiers 1 to 150 exist. No level locks. |
| Stamina | **First tastes.** The first time a player eats each recipe, +1 stamina for good. | Starts at 100. Makes the cook and the farmer matter to fighters, and makes every new dish worth trying. |
| Health | **Firsts in the wild.** The first time a player is in the party that beats each boss or legendary creature, +5 health for good. | Starts at 100. Late joiners can replay the fight. |
| Moves | Arms and magic techniques | See trades.md |

Short buffs stack on top: Well Fed from a meal, Keen from Tobin's grindstone.

### Run levels and gear tiers (starting values)

- Weapon power at tier T: `10 x 1.035^(T - 1)`.
- At run level R, creature health and damage scale by `1.035^(R - 1)`, up to R 150. A weapon of the same tier as the run always takes the same number of hits. Bringing a much better weapon makes it easy, which is allowed.
- Every 5 run levels creatures gain one new behaviour (a feint, a second charge, a pack call). Past run level 30, each run rolls one or two **twists** (Thorned, Swift, Twinned, Moonlit, Heavy) so run 200 is still a different fight from run 199.
- No damage numbers on screen (Nick's rule). Health bars only.

## Staying fresh at high levels

A job at level 100 has to still be fun. Six things do that, and every job in trades.md uses all six.

1. **Levels** keep coming at the same pace.
2. **Techniques** change how the job is done, through level 50.
3. **Material tiers** come from new regions and deeper bands, added by drops forever.
4. **Collections**: a journal page per job (crops and seed lines, ores and gems, creatures, recipes, alloys). Finished pages give decor for everyone.
5. **Records**: biggest pumpkin, deepest dig, largest elk, longest clean streak, on the family board with names.
6. **Challenges and feats** for the player's own skill, with new ones added per region.

## What the game stores (contract)

Host-owned, saved, synced to every player, and it survives a save and reload.

- `World/skills.json`: per skill `id`, `group`, `owner` (villager), `ceiling` text, `techniques` (level, id, name), XP table constants and the per-action XP table.
- Per player in the save: `skills {id: {xp, level}}`, `feats [id]`, `medals {challenge: {best, medal}}`, `tastes [recipe id]`, `firsts [boss id]`, `clean {skill: {recent_hits, recent_clean, best_streak}}`, `specialty` (empty until the oath).
- Event log, version 1 each: `skill_level_up` (actor, target skill, details level), `technique_learned`, `feat_earned`, `medal_earned`, `first_taste`, `record_set`. XP itself is not logged, only what a person would tell a story about.
- The host awards XP only for actions it accepted. A client cannot grant itself XP.
- Old saves load with every skill at level 1 and nothing lost.

## Decisions Nick can still change

1. Decided Dec 19: no timing in any job. Clean work in jobs is knowing, reading and choosing.
2. Advanced sword moves that are already built (the leap, the three-stroke twist, the shield counters) would be learned through Sword levels instead of all being there on day 4.
3. Stamina from first tastes and health from boss firsts.
