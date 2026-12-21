# Tutorial track: build order

Dec 19, 2026 · Fable · For Codex, in Unreal. Nick asked for this track on Dec 19: work through it **one job at a time, in order**, in persistent mode, until the list is done or blocked.

## Read first

1. `AGENTS.md`
2. [docs/progression.md](../progression.md): levels, unlocks, feats, challenges, records, what is stored
3. [docs/trades.md](../trades.md): how each job plays
4. [docs/tutorial-missions.md](../tutorial-missions.md): the eleven days
5. [docs/story-script.md](../story-script.md): entrances, nights, schedules, building stages (unchanged)

## Rules for every job

- One job, one branch, one small PR against `main`. Finish and merge a job before starting the next. If a job is too big for one PR, split it and keep the order.
- Everything in Unreal, under `unreal/`. The Godot game is reference only.
- **The tutorial is solo (Nick, Dec 21).** Read [solo-tutorial.md](../solo-tutorial.md). Story days and missions are tested with one player. Each story day runs 15 to 20 minutes, about 3 to 4 hours for all eleven. Systems that carry on after the tutorial (skills, bags, tools, farming, cooking, shop, decorating, the Whisperwood, challenges) stay host-owned and still sync, save and reload with 4 and 8 peers in isolated test worlds, the same way `Tools/test_gather.py` does.
- Numbers, missions, recipes, creatures and XP tables are data under `unreal/World/`, not constants in code. Old saves load with safe defaults.
- Every new event is versioned and listed in `docs/event-log.md`.
- **Build each villager as their day comes up (Nick, Dec 19).** The job that adds a day also builds that day's villager and their animal for Unreal: Bramble and the Mayor with T5, Tobin and Soot with T6, Wren and Pip with T7, Hazel and Buttons with T8, Mags with T9, and so on. Rebuild them on the project's character build (one standard body per sex, height only, the shared skeleton, wardrobe pieces, faces and hair) following `art/character-workflow.md`. Do not drop the old Meshy models into the game: use them and the concept sheets in `docs/characters/` as the reference for the look, and rebuild so the character works with our bodies, clothes and animation. A named villager whose story needs a different body (Mags) is the one allowed exception. Nick approves or rejects each one in play.
- Buildings, props and scenery can stay placeholder blocks. Do not block a job on those. Private art stays out of the public checkout as it does today.
- Missing dialogue: write it yourself, marked `"draft": true`, in the villager's voice from the bible. Fable polishes later.
- Things already built (the opening, gathering, Wren's trail, Thornlings, sword and shield, Baxter) are reused, not rewritten. If a job below overlaps one, wire it in.
- The PR says what was run, with the logs, and ends with **"Try this, Nick"**: a check he can do in under five minutes, in plain words.
- If the spec is wrong or something better is obvious, say "Can I try this instead?" in the PR and go ahead on your branch.
- Stop and report if two jobs in a row cannot pass their checks.

## The jobs

### T1. Skills and levels

Build the progression core from progression.md.

- `World/skills.json` with the twelve skills, the XP constants and the per-action XP table.
- Per-player skill XP and level in the save (next save version, defaults for old camps).
- Wire XP into what exists: felling gives Building, boulders give Mining, landed hits, parries and dodges on Thornlings give Sword.
- Level-up moment: a short sound, a small line on screen, and for other players a note in the feed. No pop-up that takes control.
- A skills page in the journal: each skill, level, bar, next unlock.
- Total level on the name tag.
- Events: `skill_level_up`.
- The pace test described in progression.md.

**Done when:** a guest fells trees, levels Building, quits, rejoins and keeps the level, with 4 and 8 peers. A client cannot grant itself XP. The pace test passes.
**Try this, Nick:** chop three trees and watch Building reach level 2. Open the journal. Close the game, reopen it, and the level is still there.

### T2. Unlocks every 5 levels

Jobs have no timing and nothing to do "well" (Nick, Dec 19). They level by doing and unlock more.

- The unlock tables from trades.md in `World/skills.json`: for each job, what opens at levels 1, 5, 10, 15, 20, 25 and 30.
- Gates: a tree, rock, recipe, part or building piece above the player's level says what level it needs.
- More per tree and per rock from the level curve. Three to five swings at every level.
- The journal shows each job's next unlock and how far away it is.
- The job's villager says one line about a new unlock on the player's next visit. Event: `unlock_earned`.
- Records kept quietly per player and for the family: trees felled, rocks mined. Event: `record_set`.

**Done when:** a test player raised to Building 5 can place a fence and a level 4 player cannot, on host and guests, with 4 and 8 peers, and it survives a reload.
**Try this, Nick:** open the journal and see what Building unlocks next.

### T3. The mission engine and story days

- Day files in `World/story/` with the step set from tutorial-missions.md: go, talk, gather, deliver, use, do, make, together, study, defeat, choose, place. Shared and each. `per_player` amounts.
- A small tracker on screen: who asked, what to do, how far along. The last mission of a day shows a moon.
- Story-day states: morning, day, dusk, night, sleep. Night comes when the last mission is done. Morning comes when everyone playing is in bed.
- Mission state in the save. Late joiners pick up the current mission. `each` steps wait for returning players.
- Events: `mission_started`, `step_done`, `mission_done`, `day_ended`.
- A checker script that validates every day file (unknown steps, missing targets, a day with no last mission).
- A testing switch to jump to any day.

**Done when:** a three-mission test day (one of each step type across them) plays start to finish with 4 and 8 peers, survives a reload in the middle of a step, and a peer joining mid-mission sees the right step.
**Try this, Nick:** start the test day, do the first step, quit, reload, and carry on from the same place.

### T4. Staged buildings and restorations

- Lots defined in `World/village.json` (id, position, facing, footprint, kind). Positions are stand-ins until the village outline is done, so nothing may hardcode a position.
- Four stages: staked, framed, roofed, finished. Block stand-ins. Deliveries move a bar. Stages advance overnight or by mission.
- Restorations: a ruin that rebuilds a quarter at a time as deliveries land.
- A builder villager can be posted at a lot during the day.
- Only one "Coming soon" sign at a time.

**Done when:** a lot goes from staked to finished across two story days with deliveries from two different players, and the stage survives a reload.
**Try this, Nick:** carry wood to the staked cabin and watch it gain walls.

### T5. Days 1 and 2: Bramble and the Mayor

Day files and whatever small pieces they need: Bramble playing along while the family chops, lifting a wall together, the garden bed and seed pouch, lanterns and fireflies, planting a homestead stake and mailbox anywhere outside the village's keep-clear ring (a radius in `World/village.json`), carrying a post as a pair, holding the Mayor's wall (how early the players let go sets how crooked his cottage is, saved), hanging bunting with a colour each. Connect to the existing opening: day 1 ends with the wagon scene that is already built.

**Done when:** a 4-peer bot run plays day 1 and day 2 from first fade-in to the second night with no stuck step, then again with 8, then again with 1.
**Try this, Nick:** play day 1. It should take under an hour and end with the wagon.

### T6. Mining and the forge, then day 3

- Ore nodes at an outcrop. Iron ore to the stockpile.
- Geodes: a rare drop from any rock, with a hidden counter so one always turns up eventually. A plain bag item for now. Mort opens them much later.
- Forge station: pick a recipe, hold to hammer (six seconds or less), get the item with a maker's tag and a quality. Recipes in data. Start with iron axe head and iron pick head.
- Iron tools unlock tier 2 trees and rocks.
- Bellows as a `together` step: hold to pump, more hands is faster.
- Soot the cat, with one rule: he sits where the next stone goes.
- Smithing and Mining XP. Day 3 file.

**Done when:** day 3 bot run passes at 1, 4 and 8. Each player's tool carries their own name after a reload. A geode found by a guest is in that guest's bag after a reload.
**Try this, Nick:** mine ore at the outcrop, then hammer out your own axe head at the forge.

### T7. The Post, the hare and day 4

- Swords handed out per player with an optional name. Sword skill gates moves per trades.md (earlier-level moves stay available in the testing tools).
- The practice post: spins when hit, the arm can clip the player, block and roll avoid it.
- Challenges framework: start at the villager, a score, bronze, silver and gold thresholds in data, personal bests in the save, `medal_earned` event. The Post is the first and Wren's Mark (bow targets) is the second.
- Animals that bolt when a player sprints at them or after the first hit. No wind or crouch (Nick, Dec 20). Prints that fade.
- The bow, handed out by Wren. Unlimited arrows, no ammo count. Hunting per `docs/biomes.md`: shots to drop, drops to the stockpile and the bag, Fine specimens, friends-only species. Arrow upgrades come later.
- Study: within 5 m of a calm animal for three seconds. Bestiary page with the finder's name. Hunting XP.
- Day 4 file, using the existing trail, waystone crossing and Thornling glade.

**Done when:** day 4 bot run passes at 1, 4 and 8. A bot that sprints at the hare spooks it and a bot that walks up does not. A hare takes one arrow and its drops survive a reload. Medals survive a reload.
**Try this, Nick:** study the hare, then take your bow to the meadow and bring home a pheasant.

### T8. Farming and day 5

Read [docs/farming.md](../farming.md) first (Nick decided it on Dec 20). T8 builds the parts listed here. The rest is F2.

- Small garden beds (2 by 2) the player puts down anywhere outside public zones. Bed sizes in data, with 3 by 3 and 4 by 4 gated by Building level (5 and 15). One action plants the whole bed with one seed type; fewer seeds than squares plants what it can. No hoeing, no seasons.
- One splash waters the whole bed, once per planting.
- Beds belong to the player who placed them and harvests go to the owner's bag. Anyone can water a friend's bed or harvest it; the harvest still goes to the owner (a delivery crate at their homestead when they're offline or their bag is full), the helper gets a little Farming XP, and the owner gets a feed note. Only the owner plants, moves or picks up a bed.
- Tired land: grey ground turns green around a planted bed over a few days, for good, saved.
- Beds: empty or grown, nothing in between, one day for starter crops (Nick's rules in `docs/tasks/F1-first-crops.md` still hold). Days per crop in data. In story days, growth happens on a mission trigger or at morning.
- Plants come up Normal, Fine or Prize. Odds and harvest size rise with Farming level. Weights recorded for the family board.
- Scarecrow that wears one item from each player, saved. Buttons eats one hat; it grows back by morning. Nothing on a farm is ever lost.
- Farming XP. Day 5 file. Events from farming.md that T8 uses.

**Done when:** day 5 bot run passes at 1, 4 and 8. Exactly one mystery seed comes up as a prize. Over 1,000 simulated plantings a level 30 farmer gets more Prize plants than a level 1 farmer.
**Try this, Nick:** put down a plot, plant, water, and sleep.

### T9. Cooking and day 6

- The pot: one to three ingredients, a few seconds, a named dish or Mystery Stew. Recipes in data. Discoveries recorded with who found them.
- Well Fed for 20 minutes. First tastes give +1 stamina for good, saved per player.
- Pies with a maker's tag on Mags' shelf. Villagers buy them over time.
- Pushing the cart as a `together` step.
- Cooking XP. Day 6 file.

**Done when:** day 6 bot run passes at 1, 4 and 8. Eating the same dish twice gives stamina once. The discovery list survives a reload.
**Try this, Nick:** put three different things in the pot and see what Mags calls it.

### FX1 and S1. Fixes and the story pass (after T9, before H1)

Nick played days 1 to 6 on Dec 21. Do these two before H1, in order:

1. **[FX1](playtest-fixes-2026-12-21.md):** the bugs and character notes from his playtest.
2. **[S1](story-pass.md):** a giver and a reason for every mission, the close-up when you talk to someone, choice pop-ups, job cards at the end of each lesson, villager buildings that are picked instead of built, leather cards and fewer signs. It reworks days 1 to 6.

The S1 rules apply to every job after it, H1 and T10 to T14 included. Then J1 below: play together after the tutorial.

### J1. Play together after the tutorial (after S1, before H1)

Read [solo-tutorial.md](../solo-tutorial.md).

- Finishing day 11 opens play together: host your village, or join another player's. Before that, joining is closed, and the menu says why.
- A joiner lands in the host's village and brings their personal profile: look, skills and unlocks, bag, named tools and sword, first tastes and stamina, medals, journal and job cards. The host checks it on arrival (no values above the caps in data, no unknown items) and owns it while the joiner is there.
- Personal progress earned in the host's village goes home with the player. The host keeps a copy for the next visit, and the newer one wins.
- A joiner's bestiary finds and recipe discoveries are added to the host's books with the joiner's name. The host's village records, buildings, stockpile and story stay the host's.
- A first-time joiner gets a homestead stake to place in the host's village.
- Until day 11 exists, a test switch marks the tutorial finished so this can be built and tested now.
- Events: `joined_village`, `profile_carried` (v1).

**Done when:** two players each finish a test tutorial alone. One hosts, and the other joins with their own levels, sword and bag at 2, 4 and 8 players. Levels earned in the host's village are still there when the joiner goes home and hosts their own. A player who hasn't finished can't join. Everything survives a reload on both sides.
**Try this, Nick:** finish the test tutorial in two copies, host in one, join with the other, and check that your sword's name came with you.

### H1. Decorating your home (after T9, before T10)

Read [docs/home-decor.md](../home-decor.md). Build the first slice of it.

- Decorate mode on the player's own homestead: preview, grid snapping to floors and walls, rotate, the freeform toggle, move, pick up with full return.
- Surfaces: small items sit on tables and shelves, wall items hang, rugs lie under furniture. Picking up a table stores what was on it.
- Decor storage per player, separate from the bag. Placed items per homestead, with the 500 limit in data.
- `World/decor.json` with a first set of about 20 furniture pieces (bed, table, chairs, shelf, rug, lamp, chest, wall hook, vase, weapon rack that holds a real weapon, display plate that holds a real dish or vegetable) and 6 plushies (Thornling, Mossback, Buttons, Soot, Baxter, the Mayor), small size.
- Simple block or low-detail stand-ins are fine for furniture. Make the six plushies yourself in Blender so they read as soft toys. Nick approves or rejects each in play.
- Two sources wired for now: Building levels grant the furniture, and Thornlings and Mossbacks rarely drop their plushie. The rest come later.
- The plushie page in the journal. Giving a plushie to another player.
- Events from home-decor.md.

**Done when:** a guest decorates their own homestead, cannot decorate someone else's, and every peer sees the same room, with 4 and 8 peers. 500 items in one room holds the frame rate the README's tests already check. Everything is where it was after a reload. A plushie given to another player is theirs after a reload.
**Try this, Nick:** put a table in your home, turn the grid off, tuck a chair under it, and set a plushie on top.

### T10 to T14. Days 7 to 11

Written in full when T9 merges, because each depends on how the earlier ones turned out. They follow the [S1 rules](story-pass.md): every mission briefed by its giver with a reason, a job card at the end of each lesson, and villager homes picked, not built.

- **T10 Day 7:** paths with a walking boost, Ezgi's three-choice homes, housewarming gifts on display.
- **T11 Day 8:** Keen at the grindstone, the Old Stump as the first boss, +5 health for good, etched sword lines.
- **T12 Day 9:** one small job for four villagers, barn-raising, the bell, the oath (specialty, title, first pet).
- **T13 Day 10:** contests judged on stored numbers, the family board, selling to the Balloonist.
- **T14 Day 11:** the four schools, one spell each, the four Whisperwood problems, then the clock and the board.

### F2. Farming, second pass (after T14)

Read [docs/farming.md](../farming.md). Build everything there that T8 did not, except animals (Nick plans those in their own session first) and companion planting (Nick said no). Split into small PRs in this order if it is too big for one:

1. Rainy days, the rain barrel (Building 10) and sprinklers (Building 20).
2. Growing times per crop (pumpkins and grain 3 days, giant vegetables 5, fruit trees 7 then daily, beehives every 2) and Ripening at Farming 20.
3. Seeds from each place and from creature drops, Hazel's seed trades, compost, weeds.
4. The crop collection page, window boxes, healed patches that bring something back, treats for shy animals.
5. Fruit trees, beehives with honey by flower, the greenhouse (Building 25).
6. Pets join in with their owner's task: water the next bed when you water, plant one when you plant.

**Done when:** each piece passes at 1, 4 and 8 peers and survives a reload. A friend's harvest lands in the owner's bag after the owner rejoins. A rainy morning waters every planted bed exactly once.
**Try this, Nick:** let it rain, ripen a bed for two extra days, and see your Prize pumpkin go up on the family board.

## What this track does not include

Steam and online play, free building (decorating in H1 does not need it), the player character creator, the outfit catalog, and the village's real layout and building art are their own tracks. This track uses stand-ins for all of them and must not wait on any of them.
