# Task queue

Nick no longer pastes long prompts. He tells Codex **"do the next task"** and
Codex follows this file. Claude (Fable) owns the order and writes every task
file; Nick decides what goes in.

## How Codex uses it

1. Take the first row under **Up next** whose owner is `Codex`. If a row is
   already **In progress** for Codex, finish that one first.
2. Read its task file in `docs/tasks/` and `AGENTS.md`.
3. Move the row to **In progress** in your branch (add your branch name), do
   the work, open one PR against `main`.
4. Don't change the version number (see AGENTS.md, "Versions"). Claude stamps
   it when merging.
5. When the PR is open and green, tell Nick in plain words what to try.
6. If **Up next** has nothing for Codex, say so to Nick and stop. Don't invent
   work.

Claude moves rows to **Done** when it merges.

## In progress

| Task | Owner | File | Branch / PR |
| --- | --- | --- | --- |

## Up next

| Task | Owner | File |
| --- | --- | --- |
| Tutorial track in Unreal: skills, missions and days 1 to 11, one job at a time (T1 first) | Codex | [Build order](tasks/tutorial-build-order.md) |
| Fixes from Nick's Dec 21 playtest: cutscene cameras, roll, Mayor's bench, instruments put away, no drum for Mags, Bramble's face, doe and boar, Godot swings (job FX1, after T9) | Codex | [Task](tasks/playtest-fixes-2026-12-21.md) |
| Story pass on days 1 to 6: a giver and a reason for every mission, talk close-ups, choice pop-ups, job cards, villager buildings picked not built (job S1, after FX1) | Codex | [Task](tasks/story-pass.md) |
| Play together after the tutorial: the tutorial is solo, joining opens after day 11, joiners bring their skills, tools and bag into the host's village (job J1, after S1) | Codex | [Design](solo-tutorial.md) · [Build order](tasks/tutorial-build-order.md) |
| Decorating your home: decorate mode, first furniture and plushies (job H1 in the build order, after T9) | Codex | [Design](home-decor.md) · [Build order](tasks/tutorial-build-order.md) |
| Farming, second pass: rain, automatic watering, ripening, orchards, beehives, greenhouse, seeds from every place (job F2 in the build order, after T14) | Codex | [Design](farming.md) · [Build order](tasks/tutorial-build-order.md) |
| Loot: item list, drop tables, pouches, trail vest, found patterns, village projects, level picker (L1 and L2) | Claude, in progress | [Design](loot.md) |
| Opening script from the first fade-in: read and revise one scene at a time | Claude with Nick | [Current script and Nick's choices](concepts/hearth-market/opening-readthrough.md) |

## Done (newest first)

| Task | Version | PR |
| --- | --- | --- |
| Story opening: Mayor stakes only the Band House, fire circle cleared, story_gates switch (off by default) | v0.6.36 | #146 |
| Story days: no clock in chapters, dusk on the last mission, shared bedtime brings the next chapter (save schema 19) | v0.6.36 | #147 |
| Villager schedules: stations, booked spots, hello rule, fixed walk to the fire | v0.6.36 | #148 |
| Chapter 2 playable: Band House frame, the Mayor's wall, bunting, Tobin's letter; stand-in building stages | v0.6.36 | #149 |
| Family-night rehearsal (26 steps, 4 and 8 players) plus speech-card and cabin-name fixes | v0.6.36 | #150, #151, #152 |
| Hammer four-tap chain: sweep, backhand, rising uppercut, hop slam | v0.6.36 | #140 |
| Readable text: Alegreya Sans for body text and buttons | v0.6.36 | #144 |
| Shaky-internet test: the fake Steam link no longer throttles itself (10/10 passes) | v0.6.36 | #143 |
| A28 Hammer moves: whole-body sweep, backhand, overhead, ground slam, uppercut and two-handed brace, carried past contact | v0.6.35 | #140 |
| A29 Shield sparks at the rim, gold parry wave, Mossback reaches its target | v0.6.35 | #141 |
| Firefly Migration: one night in five, streams gather at the Hearth and lift, shared Smoke Memory; testing preview Shift+I | v0.6.35 | #138 |
| Story script v2 approved: repo copy, bible section, ST1 task | (docs) | #142 |
| Whisperwood Stag: a quiet dusk encounter after the whales, no marker or reward, first close encounter becomes a shared Smoke Memory, optional kneel (K); testing preview Shift+L | v0.6.34 | #135 |
| Clem and Bramble listen to each other: Clem's fiddle rests during Bramble's solo, timed lift, natural smiles and corrected blinks | v0.6.34 | #128 |
| Mayor Hale's stride matches his route, softer turns and idle poses | v0.6.34 | #129 |
| Boot sounds on six surfaces (softer recordings on grass and dirt) and ground that reacts as you walk | v0.6.34 | #136 |
| Short meadow grass you can see through, worn earth and a softer wagon-road edge | v0.6.34 | #133 |
| A29 white and green trails for the four-light combo | v0.6.34 | #137 |
| A29 follow-up: room at the Mossback (30 cm step, no creep), clean video-capture shutdown | v0.6.34 | #134 |
| Sky whales: a mother and calf cross the valley sky every five days (calls, shared clock), first sighting becomes a family memory; testing preview Shift+J | v0.6.33 | #131 |
| Smoke Memories: family album at the Hearth (H), automatic "When the fireflies joined in" duet memory, Keep this moment, watch together with a free camera, postcards, host pins | v0.6.32 | #122 |
| A29b Whole-body light combo: continuous four-light action with planted steps, hip shift and weight, sword seated in the palm, steps advance on physics ticks (steady at any frame rate) | v0.6.31 | #112 |
| Weapon rack art: Meshy rack, moved just outside town where the wagon road leaves (Nick) | v0.6.30 | #125 |
| P1d Make your settler on the dusk porch: live mirror, Male/Female x Lean/Muscular/Large/Petite, height slider, fitted hair under hats | v0.6.29 | #110 |
| G1 Gear rack and weapon mastery: pick one weapon at the Hearth rack per outing, 30 mastery levels (no bonuses yet), keys 1/2 testing only (save schema 18) | v0.6.28 | #121 |
| A26 + A29 Sword moves and combat speed: 4-hit light string ~0.9 s, input buffer, early dodge/block cancels, step-in, steady shield guard (0.08 s), parry punch | v0.6.27 | #112 |
| S1 Controls page: see and change every key in Settings (F6-F12 reserved for testing tools) | v0.6.26 | #115 |
| F1 First crops: plant in existing beds, harvest next day, 24 wild forage bushes out in the meadow (save schema 17) | v0.6.25 | #113 |
| W3 Waystones: light the Whisperwood waystone, respawn near where you fell | v0.6.24 | #114 |
| C4f Combo Studio timing: record swing/heavy/spell from the real buttons, Tap it, timeline with cancel window, timing sheet for Chat | v0.6.23 | #120 |
| C4e Red box: Nick's pick of the wooden chest, small turning glowing box on the ground, first to grab keeps it (testing drop in F7) | v0.6.22 | #119 |
| C4d Forge bench (F12): hold any sword tier or a mixed-parts sword (testing tool before the Blacksmith) | v0.6.20 | #117 |
| C4c hammers: 12 Meshy tiers, slow heavy two-handed swings that hit groups and stun (keys 1/2); swords single-target | v0.6.19 | #116 |
| Build mode feel: steadier snaps, doorway targeting, quick pieces, indoor camera, walls face out, steadier updater test | v0.6.18 | #96 |
| Area music: 4-track Whisperwood rotation + daytime valley music with the dusk handoff to the band | v0.6.17 | #111 |
| W2 Whisperwood, the place: darker cooler woods, resident encounters, gold and red warnings | v0.6.16 | #81 |
| Sword tiers 1-150 imported + smithing parts (take apart, forge your own mix) | v0.6.15 | #109 |
| C4b sword and shield on the buttons: combo, parry, lock-on, dodge, level 1 Meshy sword | v0.6.14 | #86 |
| A24 song map: band plays and villagers groove to Two Old Friends (includes A25 banjo arm) | v0.6.13 | #85 (+#83) |
| v0.6.10 playtest fixes: one-click gather survives host cooldown, new rocks | v0.6.12 | #94 |
| P1c hair, beards and hats in the creator | v0.6.11 | #92 |
| P1b character creator screen | v0.6.10 | #90 |
| P1a one body, five sliders, six-body lineup | v0.6.9 | #89 |
| C4a Combo Studio (F6): tap the rhythm, pose each hit, play it back | v0.6.8 | #84 |
| No clipping: arms, seats, fingers, held instruments, living motion | v0.6.7 | #82 |
| W1 foe moves: Mossback clips, Thornling hops | v0.6.6 | #80 |
| v0.6.3 playtest fixes: camera, F8 typing, brightness, fireflies, Shift+Ctrl dodge | v0.6.5 | #79 |
| W1 Whisperwood foes: Thornling and Mossback | v0.6.4 | #78 |
| C2 chopping and mining feel (two-handed swings) | v0.6.3 | #77 |
| C1 feel lab (F7 sliders + move picker) | v0.6.3 (with C2) | #75 |
| Process: queue, versions at merge, F8 reports | (no bump) | #74 |
| C5 wild critters | v0.6.2 | #73 |
| C5 art: hare, deer, stag, boar models | (art only) | #72 |
| C3 health, stamina, getting back up | v0.6.1 | #71 |
| C1 movement foundation | v0.6.0 | #70 |
| A23 realistic Hearth fire | v0.5.8 | #69 |
| A6b finish the first evening | v0.5.7 | #68 |
