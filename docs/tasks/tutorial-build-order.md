# Tutorial track: build order

Dec 19, 2026 · Fable · For Codex, in Unreal. Nick asked for this track on Dec 19: work through it **one job at a time, in order**, in persistent mode, until the list is done or blocked.

## Read first

1. `AGENTS.md`
2. [docs/progression.md](../progression.md): levels, techniques, clean work, feats, challenges, what is stored
3. [docs/trades.md](../trades.md): how each job plays
4. [docs/tutorial-missions.md](../tutorial-missions.md): the eleven days
5. [docs/story-script.md](../story-script.md): entrances, nights, schedules, building stages (unchanged)

## Rules for every job

- One job, one branch, one small PR against `main`. Finish and merge a job before starting the next. If a job is too big for one PR, split it and keep the order.
- Everything in Unreal, under `unreal/`. The Godot game is reference only.
- Host owns all of it. It syncs to guests, saves, and comes back after a reload. Test with 4 and with 8 peers in isolated test worlds, the same way `Tools/test_gather.py` does.
- Numbers, missions, recipes, creatures and XP tables are data under `unreal/World/`, not constants in code. Old saves load with safe defaults.
- Every new event is versioned and listed in `docs/event-log.md`.
- Placeholder block art is fine. Do not block a job on art. Private art stays out of the public checkout as it does today.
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
- A skills page in the journal: each skill, level, bar, next technique and who teaches it.
- Total level on the name tag.
- Events: `skill_level_up`.
- The pace test described in progression.md.

**Done when:** a guest fells trees, levels Building, quits, rejoins and keeps the level, with 4 and 8 peers. A client cannot grant itself XP. The pace test passes.
**Try this, Nick:** chop three trees and watch Building reach level 2. Open the journal. Close the game, reopen it, and the level is still there.

### T2. Clean falls and clean strikes

No timing anywhere in this job (Nick, Dec 19). Clean work comes from where the player chooses to stand.

- Trees fall away from the player who lands the last hit. The host works out where the trunk lands. Open ground is a clean fall. Landing in other trees, rocks or buildings is a normal fall.
- Boulders show a seam on one face. Hits from that side are clean strikes. A boulder finished with mostly clean strikes counts as clean.
- A clean result plays the next two notes of a phrase. Start with an eight-note phrase from "Two Old Friends" in a data file, so four clean results finish it. Other players hear it at lower volume.
- 1.5 times XP and two extra pieces for a clean result.
- Clean stats per player (last 100 trees and rocks, best streak) on the journal page.
- First feat: Ring the Phrase. Event: `feat_earned`.

**Done when:** a bot that stands on the open side gets clean falls and a bot that stands on the wrong side does not, with 4 and 8 peers and the same answer on every peer. Reload keeps the stats.
**Try this, Nick:** fell one tree into the open and one into the trees and hear the difference.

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

Day files and whatever small pieces they need: Bramble's reaction to clean falls, lifting a wall together, the garden bed and seed pouch, lanterns and fireflies, planting a homestead stake and mailbox, carrying a post as a pair, holding the Mayor's wall (how early the players let go sets how crooked his cottage is, saved), hanging bunting with a colour each. Connect to the existing opening: day 1 ends with the wagon scene that is already built.

**Done when:** a 4-peer bot run plays day 1 and day 2 from first fade-in to the second night with no stuck step, then again with 8, then again with 1.
**Try this, Nick:** play day 1. It should take under an hour and end with the wagon.

### T6. Mining and the forge, then day 3

- Tap: second button on a rock. Three sounds (plain, ore, hollow). Hidden contents rolled per boulder and saved.
- Ore nodes at an outcrop. Iron ore to the stockpile.
- Lumps: geode drop with the pity counter, kept on a named shelf at the forge. They cannot be opened yet.
- Forge station: pick a recipe, hold to hammer (six seconds or less), get the item with a maker's tag and a quality. Recipes in data. Start with iron axe head and iron pick head.
- Iron tools unlock tier 2 trees and rocks.
- Bellows as a `together` step: hold to pump, more hands is faster.
- Soot the cat, with one rule: he sits where the next stone goes.
- Smithing and Mining XP. Day 3 file.

**Done when:** day 3 bot run passes at 1, 4 and 8. Each player's tool carries their own name after a reload. A Lump found by a guest is on the shelf with their name.
**Try this, Nick:** tap rocks until one sounds different, then mine it.

### T7. The Post, the hare and day 4

- Swords handed out per player with an optional name. Sword skill gates moves per trades.md (earlier-level moves stay available in the testing tools).
- The practice post: spins when hit, the arm can clip the player, block and roll avoid it.
- Challenges framework: start at the villager, a score, bronze, silver and gold thresholds in data, personal bests in the save, `medal_earned` event. The Post is the first.
- Animals that notice: calm, alert, gone, driven by distance, speed, crouch and wind. Wind shown in grass and drifting seeds. Prints that fade.
- Study: within 5 m of a calm animal for three seconds. Bestiary page with the finder's name. Hunting XP.
- Day 4 file, using the existing trail, waystone crossing and Thornling glade.

**Done when:** day 4 bot run passes at 1, 4 and 8. A bot that walks upwind spooks the hare and a bot that crouches from downwind does not. Medals survive a reload.
**Try this, Nick:** sneak up on the hare from two sides and see which one works.

### T8. Farming and day 5

- Tired land: grey patches that turn green in a ring when hoed or planted, for good, saved per patch.
- Beds: empty or grown, nothing in between, one day (Nick's rules in `docs/tasks/F1-first-crops.md` still hold). In story days, growth happens on a mission trigger or at morning.
- Prize plants and seed lines exactly as trades.md gives them. Weights recorded.
- Scarecrow that wears one item from each player, saved. Buttons eats one hat.
- Almanac page. Farming XP. Day 5 file.

**Done when:** day 5 bot run passes at 1, 4 and 8. Exactly one mystery seed comes up as a prize. A generation 1 seed planted and regrown in a test world follows the stated odds over 1,000 simulated plantings.
**Try this, Nick:** hoe the grey ground and watch it turn.

### T9. Cooking and day 6

- The pot: one to three ingredients, a few seconds, a named dish or Mystery Stew. Recipes in data. Discoveries recorded with who found them.
- Well Fed for 20 minutes. First tastes give +1 stamina for good, saved per player.
- Pies with a maker's tag on Mags' shelf. Villagers buy them over time.
- Pushing the cart as a `together` step.
- Cooking XP. Day 6 file.

**Done when:** day 6 bot run passes at 1, 4 and 8. Eating the same dish twice gives stamina once. The discovery list survives a reload.
**Try this, Nick:** put three different things in the pot and see what Mags calls it.

### T10 to T14. Days 7 to 11

Written in full when T9 merges, because each depends on how the earlier ones turned out.

- **T10 Day 7:** paths with a walking boost, Ezgi's three-choice homes, housewarming gifts on display.
- **T11 Day 8:** Keen at the grindstone, the Old Stump as the first boss, +5 health for good, etched sword lines.
- **T12 Day 9:** bronze in four challenges, barn-raising, the bell, the oath (specialty, title, first pet).
- **T13 Day 10:** contests judged on stored numbers, the family board, selling to the Balloonist.
- **T14 Day 11:** the four schools, one spell each, the four Whisperwood problems, then the clock and the board.

## What this track does not include

Steam and online play, free building, the character creator, outfits, and the village's real layout and art are their own tracks. This track uses stand-ins for all of them and must not wait on any of them.
