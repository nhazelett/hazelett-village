# Hazelett Village for Unreal Engine 5.9

See the [December 21 playtest handoff](PLAYTEST-2026-12-21.md) for the solo tutorial, visits, open valley, the retirement of land claims and follow-up work for decorating.

The first migration step covers the Campfire co-op rules and preservation of existing world data. Keep the original game and the Hillstead art study separate.

## Play locally on Windows

Build the VillageEditor Win64 Development target with Unreal Engine 5.9 and the components in `.vsconfig`. Set UE_59 to the engine installation folder if using a custom location. Open Village.uproject in game mode for the title screen. In a packaged Windows build, double-click Village.exe or Play-Campfire.cmd. The menu runs without Python or the editor. The separate multi-window and log scripts use Python 3.11 or newer.

Enter your own name (up to 16 letters, numbers, hyphens or underscores) and choose **Play solo**. **Switch player** cycles through saved names. Each player learns at their own pace in a separate village. Press F to listen, advance the conversation and take the job. Use G for another conversation and reopen job cards in the journal.

On Day 2, talk to Mayor Hale and choose a design for the Band House. You can place fences and gardens outside the village as you unlock them. You never need to stake a plot. Existing saves on the old land claim resume with Hale. Deliveries go to Hazel's seed table or to your mailbox if you already have one.

After all eleven tutorial days, choose **Host my village** or **Join on this PC**. Each person needs a different completed profile. The host keeps the village, stockpile, gardens and records. Visitors bring their own equipment, skills and discoveries home. Press Esc to leave.

- Play-2-Local.cmd and Play-4-Local.cmd open separate title windows. Join-Local.cmd opens another local player window. Each player selects their own name. Close guests first to finish the session.
- Use WASD to jog, hold left Ctrl to walk, Shift to run, Space to jump, the mouse to orbit, V to inspect clothing and Esc for the menu.
- Press E or left click near a tree or boulder. Walk away, jump or press again to stop. Wood and stone go to the shared stockpile. Trees and ordinary boulders return after 20 minutes of active play. Sticks and loose stones return after 10 minutes. The forge outcrop takes 45 seconds. Regrowth waits for a clear site.
- With the private character pack, press Tab or Shift+Tab to cycle through the installed looks. P switches characters. H removes or returns the folded red handkerchief on Riverstone.
- V opens and closes the wardrobe. Use the left and right arrows or press a number from 1 to 9, with 0 for the tenth look. Move the mouse to orbit and scroll to see the full figure, collar, waist, knees and boots. Press L to turn the wardrobe light off or on.
- For family play, launch the packaged game. The editor can take several seconds to build a character the first time it encounters an uncooked mesh. The wardrobe reads nearby choices ahead of time and keeps the current outfit on screen while a new one loads. Quick taps select the last requested outfit. The host saves each change it accepts.
- Wagon Arrival and Riverstone Overalls have their own shirts. The other eight fittings pair the cream linen shirt with each matching set of bottoms and boots. They are previews of those pieces.
- The host validates each change and saves it to that player's seat. Older local players start in Wagon Arrival. The host stores stable names for the character, outfit, optional pocket cloth and matched pairs. A missing or mismatched pair uses the base outfit. Each accepted edit adds one version 1 `player_card_changed` entry to the host's event history.
- Without the character pack, the game keeps the color-coded stand-ins, as it does with `-CampBlocks`. The public checkout contains no private models, clothing, textures or animations.
- Each player has a folder under Saved/Worlds. Existing Campfire saves keep their original folder. Never point it at a Godot world. Open-Logs.cmd creates a local archive for the latest numbered session. Each local player logs their role, active slots, frame rate and ping every ten seconds. Headless frame rates measure the test loop only. Inspect logs for personal information before sharing.

## Beyond the tutorial

The road past Wren opens when visits unlock. Follow the gold signposts back to camp. Use the bridges or swim across deep water. Hold M for the valley map outside the village, or Shift + M to see it from the village. Plain M in town shows the village plan.

On level ground away from paths, water and structures, press Z to choose a garden size, then F to place it. Gather berries for a chance at seeds. Choose seeds with T and use E to plant, water and harvest. U moves a bed and Y packs an empty one. Packing an empty bed makes the spot available for regrowth.

On day five, cut the front row of wheat by Hazel's scarecrow with F. After the harvest display, press E near ripe wheat for grain and four seeds. Cut sections return the next farm day. The first valley field is beside the wagon road beyond the gate. The valley map marks the six outer fields with ears of wheat and points to the nearest ripe row. Cut fields dim until morning.

For moving wheat, run `Tools/import_wheat.py` with the Unreal Python commandlet before cooking. The two-sided material is generated locally. Run `python -B Tools/test_farm.py 4` for the tutorial and `python -B Tools/test_wheat.py` with four `--world` arguments from separate `test_solo.py --visits` runs for harvest, regrowth and rejoin checks.

All eleven tutorial days are written and wired up. Days 7 to 11 use stand-in shapes for Ezgi, the Balloonist, Ambrose, the tortoise, the balloon, the Old Stump and the companions. In a Development package, run `python -B Tools/test_days.py` for days 7 to 11 (add `--first 9` to start later or `--render 1` for screenshots) and `python -B Tools/test_solo.py` for the whole tutorial on one save. The numbers for the first spells are in `Source/Village/Spells.cpp` and those for the Old Stump in `Source/Village/BladeRules.h`.

The Development build has two sample previews and a personal preview. Each uses a separate save under Saved/Tests. **Try-Valley.cmd** opens a solo sample. **Try-Visits.cmd** opens two local windows. The samples use the six completed days and lesson records. A fresh name still starts from the beginning. To include the ready-to-play examples, set CAMP_PACKAGE to the packaged Village directory and run `Tools/prepare_valley_preview.py` with two `--world` arguments from separate `test_solo.py` runs for Willow and River. The tool refuses to replace an existing preview.

### Try your own camper

In Development, finish at least the first six days in **Play the story** and save. Open **My valley** (`Try-My-Valley.cmd`) and choose your camper. **Explore solo** opens the valley without a listener. To play together, choose **Host my village**, open My valley in another window on the same PC, switch to another finished camper and choose **Join on this PC**. Use a different camper in each window.

Browsing reads the saved names. Starting a preview makes a separate copy of that camper’s village under `Saved/Tests/2026122198`. The next time you play, the preview continues from that copy. Progress stays in the preview. Your regular story keeps its own day 11 unlock.

`Tools/test_my_valley.py` exercises these buttons with two separate test folders. Pass one `--world` per completed test_solo save. Add `--negative` to check unfinished or invalid campers and a newer preview that must remain untouched.

## Playtest notes

Press **F8** during play or from a menu. Check the captured frame, type a note and choose Blocker, Important, Normal or Polish. Enter starts a new line. **Ctrl+Enter** or **Save note** keeps the report. **Esc** or **F8** discards it. The other players can keep playing, including during combat. Your character lets go of held actions.

**Open reports** in the panel and **Open-Reports.cmd** in the Windows build open the same folder across installations. Each report under %LOCALAPPDATA%\Hazelett Village\Reports has its own timestamp and priority. It contains the original screenshot.png, note.txt, info.json and up to 600 recent game journal entries in log.txt. The picture and metadata can include player names. Everything stays on this PC. The host receives a receipt when a player saves a note. Check the folder before sharing any files.

With Pillow installed and a Development package selected, run `python -B Tools/test_reports.py 4` and repeat with 8. The test drives Slate on the host and a guest and keeps its reports in the isolated test world. Add --opening in the illustrated build to check movement during Homecoming and after a personal skip.

## Building practice

The campaign renders each site from the host’s lot stage. On an observed finish, a local view keeps the old roof through the first dust, then shows the chosen exterior. The reveal waits for the player’s current conversation. Walking, turning the camera or starting a different activity gives the view back. A new or rejoining player sees the completed building immediately. The optional call `State.StoryScene.Village.Reveal(State, Id)` uses the same transition as the automatic stage listener. It needs no network event and has no save fields.

Use `python -B Tools/test_exteriors.py --peers 4 --render 2 --choice 2` with the illustrated Development setup. The host completes the hall, the second visible player joins late and all four reload. Check that the hall appears only after the vote and work, that only the witness sees a reveal and that the choice survives a cold restart.


The square keeps its old meeting points. The hall and cottage face the square and the pavilion extends behind the original steps. The deck and timber walk are walkable. An old fence, bed or home on that ground keeps the compact stage in place.

Use `python -B Tools/test_square.py --peers 4 --render 2` to walk onto the apron, stand under the bell through a cold reload and come down the same stairs. Run the same script with `--prior garden`, `--prior fence` and `--prior empty` to load examples of occupied and clear ground before joining. These tests use disposable worlds.
To check the story change in a Development package, run `python -B Tools/test_lessons.py 2 --render 1` to restart during the conversation and the Band House choice. `Tools/test_claim_upgrade.py` takes paths to older format 2 snapshots from an isolated Day 2 run under `Saved/Tests/<id>`. It opens a copy twice and checks the choice, stockpile, buildings and any saved mailboxes. Use `Tools/test_story_upgrade.py` for format 1 campaigns.

Open `Try-Building.cmd` in a Development package. It keeps its own two-day save. Gather wood with E if the stockpile is empty. Use F at the pile, carry the bundle to the gold flag and press F again. Brace the frame, vote on the roof and sleep by the fire. The second day has four shed repairs and the cabin door.

`World/village.json` uses Unreal centimetres, yaw in degrees and depth then width for the footprint. Lot targets resolve at the front door. A day's `lots` list opens new sites, optionally assigns a daytime `builder` and can advance a stage `overnight`. A step with a `stage` advances the lot when the family finishes it. Ruins gain a quarter on each of four deliveries. Stock is spent on pickup. If the carrier goes offline another camper can reclaim a needed bundle at the pile.

Run `python -B Tools/test_lots.py 4` and repeat with `8` in a Development package. Add `--render 2` to capture both views. Use `-StoryDay=94` in a fresh numeric `-CampTest` world for the first day or 95 for the second. Omit the day switch to resume.

## Tobin's forge

In the Development package, `Try-Forge.cmd` has a separate save. It starts on Day 3. Talk to Tobin with F and pet Soot with E. Gather with E, then press F at the stockpile and at the gold flag to carry each load. Look for the three rocks with bright ore beside the forge. The stockpile holds the iron. The camper who strikes the last blow keeps any geode. Hold F for the bellows, choose 1 or 2 at the forge and hold F to hammer. J shows who made each head and its quality.

Run `python -B Tools/test_forge.py 1 --render 1` in the illustrated Development setup, then run it with 4 and 8. Each run restarts in mid-hammer and after the first trio performance. Run `python -B Tools/test_forge_limits.py 4` and again with 8 to check two simultaneous claims for the last iron, the geode guarantee and both equipment gates. Recipes, drop odds, locations, the dry spell limit and the bellows time live in `World/forge.json`, `World/village.json` and `World/story/day-03.json`.

For the private cook, keep the individual looping banjo, fiddle and bass parts at their original length. Use PCM and Force Inline for all three Sound Waves. Check a recording of the game mixer on both fresh starts and saved starts. Identical song clocks can still give an audible delay if one compressed part finishes loading late.

## Practice story

Use **Try-Story.cmd** in a Windows Development package. It reopens its own practice save. Walk to the gold flag near Bramble. Close and run it again to confirm that the conversation is next. **F** works on the marked task, **E** gathers, **1–4** choose, and holding **F** helps on shared work. Follow the crescent to finish the day. Rest with **F** at the blanket. Everyone who is playing must be in bed. The next morning leaves you free to explore if there is no following page.

Each `World/story/day-NN.json` names a bed, targets in centimetres, the hint, entrance and night, and the missions. A mission's `stand` says where its giver waits and faces, so the next person is near the job. A mission's `scene` and `finale` are films: `at` places people, wagons and animals, and each beat may have a line, a camera (`cam`), `move`, `pace`, `act`, `face` and `seconds`. Films play by themselves and F moves on early. `Tools/check_story.py` rejects anybody who walks through a building or can't get there in time. Add `per_player` for each additional camper after the first, capped at ten when the step begins. A shared step counts once. An `each` step keeps a separate score and choice for each saved camper. Someone returning can finish their own task without repeating a family reward. The last mission has `last` set to true. Scripted daylight waits for the family.

For a Development host in an isolated numeric `-CampTest` world, `-StoryDay=90` selects the three-mission practice page. Use any installed page number for a jump. Omit the switch on subsequent launches to keep the saved day. Use a new test ID for a fresh world. The practice page uses a paper bird and a wind-up moth by the campfire. Run `python -B Tools/check_story.py` to check the data and `python -B Tools/test_story.py 4` then `8` in the same package setup as the skill tests. Add `--render 2` to capture the tracker.

## Skills and unlocks

Press **J** to open and close the journal. A nameplate shows the sum of that camper's levels. A finished pine or boulder earns its last worker four normal actions of Building or Mining experience. Sword experience comes from hits, parries and dodges that resolve against Thornlings. A new level plays a chime for that camper and leaves a short note for the group. Menus never grant experience.

Press **K** with the journal open to turn to the job pages. Each page lists the level requirements and your family's harvest counts. After earning a new unlock, press **G** near the teacher for a short line. Bramble is by the fire. Other teachers' lines wait for their arrival.

At Building 5, face an open spot in the clearing and tap **B** to preview a fence. Tap **B** again to spend one shared wood or press **Esc** to cancel. Aim at your own fence and use the same two taps to take it back. Press **J** to check your next unlock. For the host and guest checks, run `python -B Tools/test_unlocks.py 4` and repeat with 8. Add `--render 2` for the two previews, placed pieces and journal.

Use the same build and `World/skills.json` on every machine. Save version 4 carries each camper's levels and progress toward the next level, including fractional bonuses. Versions 1–3 start with an empty bar at level 1. Fresh Start uses the whole saved family. A nearby pair gets Mentor credit once for each qualifying action within the table's time window. The pace model estimates solo work including travel and uses the tier start levels in that file.

In a Development package, set CAMP_PACKAGE to its Village directory and run `python -B Tools/test_skills.py 4` and `python -B Tools/test_skills.py 8` one at a time. Add `--render 2` for the journal and feed. Use `Tools/test_counters.py` with the same counts for Sword. Run `python -B Tools/test_skill_pace.py` for the level 1–300 model.

## Wren's trail

Follow the dirt road away from the campfire to the lantern and feather sign. Press E near the post. A short travel screen covers the crossing for that player. In Whisperwood, the arrow and distance in the upper right lead back to the village gate. Use E there to return. The party can split in either direction, including the host. A village replay leaves explorers alone. Closing the host still ends the session.

Camp and the 120 m forest have distinct boundaries and collision, with one Unreal world and one listen server. The shared clock keeps running. Each local view controls its own light, fog and music. An optional `area` in each v3 player row is `village` (the default for old saves) or `whisperwood`. The saved position uses metres relative to that area's centre. A completed crossing records one v1 `area_entered` or `area_left` event targeting `whisperwood`, then saves. Joining does not create a crossing.

For the private score, run `python -B Tools/prepare_whisperwood.py <game/audio/music> <project/Local/Whisperwood>` once. Run `Tools/import_whisperwood.py` in that Unreal project with the Python commandlet, then cook Firelight with Settlers. It uses the four approved recordings in the [music credits](../game/audio/music/README.md) and generates the two local forest materials. Keep the private pack out of source control. For a new Windows folder, pass `--homecoming <prior-script>` to the packaging tool to carry forward an edited script. A script in the destination always wins.

With CAMP_PACKAGE set to the Development package's Village folder, run `python -B Tools/test_trail.py 4` and repeat with 8. Add `--render 2 --script <prior-script>` for two rendered views, isolated captions, screenshots and a mixer recording. Use one run at a time on loopback port 17902.

Run `python -B Tools/test_trail_party.py` to leave during a crossing, send travelers in opposite directions, then take all eight players through the same marker together. Each restart checks the individual areas, landing positions and event counts.

## First Thornling clearing

The sword and shield come out in the woods. The camper carries the sword point up. Near a threat they widen their stance and lead with the shield. Holding block braces it closer to the centre of the body. Both weapons stay in hand during a roll. Follow the lanterns from the gate. The two Thornlings leave the approach safe. The host runs the encounter even if every attacker is a guest.

- Tap the left mouse button to chain up to four cuts. Keep moving to cut in stride. Pause after the second for a thrust. Hold for a heavy strike. While running, tap for a dash cut or hold for a spinning leap.
- Hold the right mouse button to block gold. Tap just before contact to parry. Tap Shift to roll through red. Hold Shift to run. After a parry or a well-timed dodge, click to counter.
- Left Ctrl locks on or releases a target. Tab switches. E at the lantern returns you to the village. In the village the existing wardrobe, movement and gathering controls apply.
- While down, hold R for 1.5 seconds to return to the campfire. A friend within 2.5 m can hold E for two seconds to help you up with half health. Items are kept.

The v3 save has optional, versioned `vitals` per player and `whisperwood` for the first pair. Forest coordinates in those encounter rows are local centimetres. A restart keeps health, stamina, position, attack pattern and time left until regrowth. Held buttons, target locks and pending strikes expire. A standing player who rejoins in the clearing is safe until they move or act. Defeated Thornlings can return after 190 seconds of play when the clearing is unoccupied.

To rebuild the private art, run `python -B Tools/prepare_thorns.py <game/art/meshy> <project/Local/Whisperwood>` with Blender's Python module and `python -B Tools/score_thorns.py <project/Local/Whisperwood>` with NumPy. The originals are listed in [art credits](../art/CREDITS.md). Run `Tools/import_thorns.py` in Unreal before cooking. Source-only builds use simple shapes.

The Old Stump, the Village Pavilion, Ambrose's tortoise tower and four objects, Ezgi and Ambrose use the original Meshy models once they are imported. Run `python -B Tools/prepare_village_art.py <game/art/meshy> <project/Local/Village>` with plain Python, then `Tools/import_village_art.py` with the Unreal Python commandlet before cooking. Ezgi and Ambrose stand still for now: their moving bodies still need building on the shared rig. Without the import they all stay simple shapes.

The **Deep Wood** starts at the marker past the end of the Whisperwood path. It opens after the Old Stump on Day 8, or right away in a world with no story. Each trip has a new trail of eight stops with Thornlings, Wisps, Mossbacks, a campfire and the Old Stump. Winning raises the level by one. The map rules are in `Source/Village/DeepWood.h`, and files starting with `Deep` hold the rest. In a Development package, `python -B Tools/test_deep.py --levels 2` plays two trips alone with real buttons and reopens the game partway through one. Add `--film` to save numbered pictures. Run `Tools/import_deep.py` once with the Python commandlet and `-AllowCommandletRendering`, after `import_whisperwood.py`, for the worn trail and the wallow's mud. Trips with several players still need a run.

**Building** opens past the edge of the village once the tutorial is finished. Tap **B** for the workshop: 15 kinds of piece in 57 patterns, listed in `World/building.json`. Click places a piece, the wheel changes the pattern, **Q** and **E** change the piece, **R** turns it, **F** copies the one you're looking at, and holding **X** takes it down for a full refund. **E** opens doors and gates when you're not building. The placement rules are plain C++ in `Source/Village/BuildRules.h`. Files starting with `Build` hold the rest. The models are generated: run `python -B Tools/make_build_kit.py` with plain Python (numpy), then `Tools/import_build_kit.py` once with `UnrealEditor-Cmd` and `-ExecutePythonScript` (not the commandlet, which lacks the mesh tools), before cooking. Without them the pieces show as plain blocks. In a Development package, `python -B Tools/test_build.py --save <a finished village's world.json>` checks prices, refusals, doors, saving and refunds, then builds and walks through a two-storey house alone. Add `--film` to save numbered pictures of the house. `Tools/prepare_package.py <package> --workshop <the same world.json>` adds `Build-Outside.cmd`, which opens a copy of that village with every pattern unlocked and a full stockpile. Building with several players still needs a run.

In the Development package, run `python -B Tools/test_thorns.py 4` for blocking, recovery and persistence and `python -B Tools/test_counters.py 4` for a guest parry, dodge and shared fight. Use 8 for a full camp or add `--render 2` for two rendered views. Each run uses a fresh test world.

### Sword timing and review

Tap to start a cut. The first contact comes 66 ms after the tap commits. Queue the next tap to keep the four hits at 146 BPM. Pause after two and use the gold thrust cue for the longer reach. Hold attack for Skybreak or hold Shift and attack together for Ember Rush, even from rest. Ember Rush climbs 4.14 m through three descending cuts at 187.5 BPM. Sword 5 and 15 each add a turn between hits. Skybreak climbs 3.54 m and lands at 720 ms. A hit holds the attacker and target for up to 440 ms, with the camera and sparks still moving. Tap during the descent to rise into a cut after 860 ms on a miss or 1.30 s on a hit. Guard and roll open at 787 ms.

To link the moves, hold attack during the fourth sweep, a riposte or a dodge counter. Release once Ember Rush starts. Hold again in the air for a forward somersault into a 4.67 m Skybreak. A tap instead links the normal landing into a ground cut. Tap out of Skybreak for a rising step, then keep cutting or defend. These links use the same stamina and damage as the individual moves. Height is cosmetic and grants no immunity.

Hold guard to absorb a gold lunge. Two amber arcs press into the shield. A timed parry throws a blue-white sweep up off the rim and bats the Thornling aside. Click to answer with the shield and then the point. An early roll can still be safe. The paired mint strokes and the bright chime mean the dodge earned a counter. Tap to turn and cut back through the attacker. An immediate reply catches the Thornling in the air. A delayed reply dips toward the ground. F7 switches your own view between impact and steady. Each seat remembers its choice on this computer under `Saved/Preferences`. Both modes keep weapon effects, the normal view of jumps and the brief pause on contact.

The host schedules damage, root steps and follow-ups. The two character rigs solve their own hand grips, elbow and knee angles, and landing poses. Camera response, the hold on a confirmed impact, afterimages and ground debris stay local. The original moves remain the source of costs, reach, damage and target limits. The retimed contact table drives both the animation and the host.

For a fresh private art build, generate the seven original sounds with NumPy using `python -B Tools/score_swordplay.py Local/Whisperwood/Swordplay` in the Unreal project. Run `Tools/import_swordplay.py` with the Unreal Python commandlet before cooking Firelight. The three local materials cover the blade, afterimages and a view-dependent fade on nearby branches. The fade uses the existing tree shader as its source and leaves trunk collision and shadows intact. All generated assets and recordings stay local.

With CAMP_PACKAGE set to the staged Development Village directory, run `python -B Tools/test_blade_flow.py --seats 4` and repeat with 8. This checks the guest's attacks on all machines, buffered defense, a mid-swing save and rejoining. The guest then lands a running leap against a live Thornling. After a full restart the party must still see 5 health and exactly three logged contacts.

Run `python -B Tools/review_swordplay.py 1 --render --body 1 --overalls` for a 60 Hz rehearsal. Shots 1 and 2 cover the combo, 3 and 4 the first pair, 5 and 6 both counters and 7 and 8 the running leap. Shots 9 and 10 show the standing poses and the inside of each grip. Shots 11 and 12 follow a walk, moving block, sprint and roll. Use `--body 2` for the other rig, `--bare` for a clean silhouette and `--hud` for the player's camera. Use `--frames` with a fresh scratch frames folder for the matching JPEGs and game mixer recording. `Tools/check_sword_motion.py` reads the resulting sword.log and checks joint and blade clearance proxies, grip centres, wrist bends, planted boots, rhythm, body tilt and landing. Inspect both views for cloth and finger fit.

For a separate check at another simulated rate run `python -B Tools/review_swordplay.py 9 --render --body 2 --overalls --roll-rate 30`. Repeat with `--body 1` and rates from the help text. Shot 9 samples the tuck before the frame-keyed cuts. Shot 11 covers the full roll after a sprint. Both check the head against the support arm, both leg chains against the blade and shield, and boot, pommel and rim heights. The normal movie capture uses a 60 Hz clock for the game and mixer.

Run `python -B Tools/test_blade_posture.py --seats 4` and repeat with 8. The host and a guest each render the other campers. The guest raises the shield, rolls and recovers, then saves while blocking and rejoins. The village campers should remain unarmed. Use the private Development build with both character rigs, the sword and the round shield.

Shots 17 and 18 hold forward through the four cuts, then press sprint and attack together for the spinning leap. They check capsule travel and the motion of both feet throughout the cuts. Shot 17 releases forward in the air. Shot 18 holds it through the landing. Use `--hud` to see the normal chase camera. On a cleared trail, try `--sword 1`, `--sword 5` and `--sword 15` to check the added turns. Shots 19 and 20 take `--hud --stump <test number>` and play a fresh copy of the isolated Day 8 forest test before the Old Stump wakes. Shot 19 requests a skip and 20 watches the whole entrance.

Run `Tools/import_stump_score.py` as an Unreal Python commandlet with FFmpeg on PATH to add the last 80 seconds of the existing *Over the Next Hill* performance to the private Firelight pack. It leaves any existing `StumpScore` in place and checks the duration. The score starts for nearby listeners when the stump rises and fades when the fight ends. Render shots 19, 20 or 23 to check cue timing and the return to forest music. Add `--forest-score-only` to test the earlier pack’s cello cue.

Run `Tools/import_day_music.py` the same way to add the village daytime songs to the private Firelight pack (`Day*` sounds, from the approved recordings in `game/audio/music`). Missing recordings are skipped. `DayMusic.cpp` plays them by day for each listener: the calm set near the fire, the homestead set past about 90 m, one song then 20 to 45 quiet seconds, never while the band can be heard, a 7 s fade at dusk, a 2 s fade into the wood, and a dip while someone talks. Logs: `DAY_MUSIC prepared`, `DAY_MUSIC track=`, `DAY_MUSIC stop`. *Over the Next Hill* stays out of the rotation so the Old Stump's music keeps its weight. For the short music moments, set `HV_MOMENTS` to the private folder of levelled moment recordings and run `Tools/import_moments.py` the same way (`Moment*` sounds). `MomentMusic.cpp` plays them on every machine when it sees a story mark close (a newcomer met, a building finished, the first glade won, the Old Stump felled, the jobs oath, the first spell) or dusk fall on days 1, 2 and every fourth day, quietly. A mark already closed when first seen plays nothing. Day songs dip under a moment. Logs: `MOMENT_MUSIC prepared`, `MOMENT_MUSIC play=`. The title screen shuffles the full songs (`TitleMusic.cpp`: the `Day*`, `Whisper*` and `StumpScore` sounds, plus `TitleHearthA/B`, both Hearth of Hazelett takes, imported by `import_day_music.py`), never the story pieces or moments. A song joins the shuffle only after this machine has heard it in play (`[Hazelett.Music] HeardSongs` in GameUserSettings), unannounced. Hearth of Hazelett is always there and opens the first launch ever; with nothing heard and no theme imported it plays `DayMorningA`. While it runs, the duet preview stays silent. Logs: `TITLE_MUSIC prepared`, `TITLE_MUSIC track=`. Ordinary Whisperwood fights play `FightThorns`, or `FightBramble` against four or more foes or a Mossback, for each nearby listener; the Old Stump keeps his own score. Logs: `FIGHT_MUSIC start=`, `FIGHT_MUSIC end`. Each listener near the lit campfire on a Deep Wood trip hears `RestFire` (One More Log), with 20 to 35 quiet seconds between plays; a fight cuts it. Logs: `REST_MUSIC start=`, `REST_MUSIC end`. On story nights, a listener more than about 54 m from the fire hears `NightMoon` (Under the Ringed Moon) softly, with 45 to 90 quiet seconds between plays; walking back within 44 m fades it for the band. Logs: `DAY_MUSIC track=NightMoon`. About 20 s after a Deep Wood trip is won, or on leaving sooner, each listener hears `RoadHome` (The Long Way Home) once; it carries into the village and fades within about 44 m of the fire. Logs: `ROAD_MUSIC start=`, `ROAD_MUSIC end`.

Shots 21 and 22 join the moving chain to the twisting leap, rolling plunge and a second chain. Shot 23 plays that combination against the Old Stump using the same options as 19. Shots 24 and 25 start from rest and interrupt the rising step with a guard and a roll. Shots 26 and 27 launch from a riposte or dodge counter. Use `python -B Tools/test_blade_moves.py` to check the transition times on four seats. For guest launches run `python -B Tools/test_counters.py 4 --lag-ms 30 --launch parry` and repeat with `--launch roll`. Omit the launch option to check ordinary counters and restart.

Use the same Day 8 test options for shots 33 and 34. Hold the shield against the gold club, parry the next blow, roll under the red root and launch from the return cut. Shot 33 dives into a plunge. Shot 34 raises the shield in the air and tests a late parry after the third cut. The rendered runs compare the moving weapon with the host decision within one frame and check the crown, shoulders, face, base and both roots against the edges of the picture. Repeat with `--steady` for the quieter camera.

On a fresh Day 8 test the trunk sheds a plate at three quarters, half and one quarter health. A late joiner sees the missing bark without a replay of the impacts. The collapse follows the final hit pause. The film checks compare every visible plate count to the corresponding health sample, verify a single burst on collapse and report game thread time for the roots during the fight. The view checks sample the final camera after collision, including a pine near the first warning. The cut from the skippable entrance is excluded.

Shots 3 and 4 let the fourth cut settle before holding for Skybreak. Shot 32 starts the same hold sixteen frames earlier, while the sword is still sweeping. The player finishes the second Thornling with a spinning leap.

Shots 28 and 29 roll through the same incoming attack at different times. Run `python -B Tools/check_sword_light.py <sword.log>` on each recording to verify only the closer escape earns the strokes. Shots 30 and 31 sidestep in opposite directions behind a shield, cut back across the clearing and retreat while attacking.

Hold a direction as the fourth cut starts and connect with a foe to plant a boot and spring back. A wide sweep can hit more than one foe but pushes off only once. The return uses swept movement and spends no extra stamina. A miss or a cut from rest gives no return. A queued attack, jump link, roll or guard still has its usual timing. The kick adds no hit or damage.

Shots 35, 36 and 37 in the sword review turn left, right and back under lock. The visible turn eases out of the strafe and settles toward the moving target. The travel curve, protection and perfect window are unchanged. The tests sample the heading, shoulders and boots across the transition. Use `--hud` to see the same inputs from lock. Shots 38 through 44 exercise a moving sweep, the airborne link, guard, a clear trail, two running approaches and a single foe in front or behind.

Use `python -B Tools/test_blade_kick.py --lag-ms 30` for a guest sweep and four-player reload in a fresh test world. Each process reports the same start and contact times. Add `--render 2` to draw both the host and the guest.


Shots 13 and 14 show a held block. Shots 15 and 16 show the same lunge followed by a parry and delayed reply. Add `--steady` to press F7 during the lead-in. On shots 1 and 2 try `--detail grip` and `--detail boots` to inspect the swing and the supporting foot.

Run `python -B Tools/test_blade_impact.py --seats 4 --attacker 2` and repeat with `--attacker 1` for the host. Use `--seats 8 --lag-ms 30` to add more campers and simulate network delay. Two views render the same heavy hit. The test compares the target pause, the local camera response, player preferences, stored damage and event count before and after a full restart.

### First contact audio

The forest view primes the 14 short combat sounds on entry, including a direct rejoin. It releases its references on exit. Run the two-view trail test with the full private combat pack. For an audible timing check capture shots 3 and 5 in fresh processes at 60 Hz. Run `python -B Tools/check_sword_sounds.py <sword WAV directory> <shot 3 Swordplay.wav> <shot 5 Swordplay.wav>` with NumPy. Add `--air <shot 7 Swordplay.wav>` for the upward draw, three turns, landing and next slam. This compares the actual mixer output against the original sounds at their playback pitches. It checks for a late first hit even if a repeated hit plays on time.

## Standalone Windows build

Use Unreal AutomationTool BuildCookRun with the Village project, Win64 Development, build, cook, stage, pak and archive, and the /Engine/Maps/Entry map. Keep the private Grove preview excluded. To include approved characters on a local development machine, add a single `-CookDir=<project>/Content` and check the cook log. AutomationTool keeps only one of two `-CookDir` values, which leaves the villagers out. `DirectoriesToNeverCook` in `Config/DefaultGame.ini` is what keeps `/Game/Grove` out, so check for it in the cooked files if your checkout has it. Also check the log for material or shader failures. Run `python -B Tools/prepare_package.py <Windows-folder>` against the archived Windows directory. Keep Village.exe with the Engine and Village folders. Each build uses its own Saved directory.

### Family build

For a local play package use Win64 Shipping in a separate archive. Run the same preparation tool and start with `Play-Campfire.cmd`, `Play-2-Local.cmd` or `Play-4-Local.cmd`. These launchers keep the family build's data inside the package. Use one Windows build for all participants. The helpers still need Python 3.

Shipping enters through the title map. The local launcher supplies a one-time numbered seat, uses the menu's loopback travel path and writes a small per-window journal under the numbered session. Returning to the menu does not rejoin automatically. The family build omits development tracing and scripted test inputs. Keep Development for the proof commands below. Only local sessions were checked.

## Two Old Friends

The optional local performance pack opens with Clem playing fiddle and Old Bramble playing banjo. Listen on the title screen or walk up to the fire. The title has a separate preview clock and never opens a saved world. The host saves `duet_seconds` in the existing world document. Older worlds open on the first full duet phrase. A single replicated start time also drives a guest who joins during a song. Each instrument plays from its own seat. Only the focused game normally produces sound when several windows share one PC.

Cook the private Firelight and Settlers folders together. Keep both outside source control. The pack uses the two licensed stems and musical score credited in the original project. A clean public checkout retains the block clearing. An HVP1 track contains a little-endian frame count, joint count and integer sample rate, then one 32-byte nul-terminated ASCII field per joint. Each frame contains one component-space bind delta per joint, with a quaternion (XYZW) and translation (XYZ in cm), all float32. The character rigs use independent joints parented to a fixed root. The clip includes the instrument, hands and expressions.

Set CAMP_PACKAGE to the local Windows/Village directory of a private Development build and run `python -B Tools/test_duet.py` for four rendered seats, late arrival and restart. For a title capture provide a fresh numeric `-CampTest` value, `-DuetProof` and a working audio device. This records the game mixer into the isolated test directory. Inspect the recording independently of the playback flags.

### At the fire

The village uses the original solo banjo, fiddle, banjo and bass recordings. For the optional solo, run the editor’s Python commandlet with `Tools/import_campfire.py` and ffmpeg on the path. The commandlet reads the existing performance in the checkout and creates `Content/Firelight/Land/FirstEmbers.uasset` only when absent. Include the asset with the other private Firelight content on every machine. A pack without it uses the original duo's banjo by itself during those slots.

The host gives each performance a short count-in. Bramble opens alone and the campaign evenings alternate full performances and solos. The fourth afternoon starts outside the Band House, the procession goes to the fire and the festival keeps the full group. The scripted wagon film and the free-play save clock retain their original timing.

With the illustrated Development build and audio enabled, run `python -B Tools/test_band.py solo` and `python -B Tools/test_band.py festival`. The first checks the mixer and three trees. The second plays the festival, joins three guests, checks the performance clocks on both visible seats and reloads the world. Use `python -B Tools/test_duet.py` for the free-play clock.

## Homecoming

Host a camp with the private opening pack installed to see the 129-second wagon ride, the fireside duet and Mayor Hale's welcome with Baxter. Dialogue is captioned. The music, hooves, wagon, snoring and barks play in the game. The story ends in the playable clearing. The mayor's invitation is part of the scene.

Press X or choose **Skip for me** in the Esc menu to leave the scene individually. Other players keep watching. The last skip or the end of the performance completes the opening. In camp the host can press R or choose **Replay opening for everyone** in the Esc menu. A late guest joins at the host's current shot. Time continues while a menu is open.

The first two tutorial days share these shots. The wagon arrives after the fourth lantern on the first evening. The Mayor wakes after everyone sleeps. A fresh **Try-Village.cmd** starts the tutorial. **Review-Homecoming.cmd** plays the full film in a separate development save. After the film, press R to replay. The two practice days have their own save slots too.

The host edits `Village/Homecoming.txt` after the vertical bars. Keep the 41 numbered rows in order, with 1–112 characters each. Use `[pause]` for a silent shot. The game reads a complete draft at entry, each story scene and each replay. Every guest receives those words, including late arrivals. They drive the captions and approximate mouth shapes on the shared character rig. Dialogue has no recorded voice track.

Keep the private original at `unreal/Homecoming.txt` or pass `--homecoming <prior-draft>` to the packaging helper. For a backup inside the cooked game, also copy the verified original into the private `Content/Firelight/Tracks/Homecoming.txt` before cooking. The helper keeps host edits, upgrades the retired template, installs `World/Homecoming.recovery` in the package and stops if it cannot find a current complete script. Neither scripts nor recovery copies belong in Git. The host keeps the last complete read in the local save directory. A missing file, incomplete edit or retired export uses that copy or the package backups. A test may override the draft in its own isolated directory.

Use `python -B Tools/test_homecoming.py 4` and repeat with 8. Supply `--retired <old-file>` to test a reappearing old export. This checks all 41 captions without logging the family's text. Use `python -B Tools/test_welcome.py 4`, then 8 and `1 --render 1 --watch` to play the first two days with private art and the full opening installed.

The optional version 1 `opening` block in a v3 world holds the take number (`run`), a bit for each seat that left (`left`) and the elapsed `seconds`. A completed take stays at 129. A world without this block starts at the beginning when the pack is first available. The host records `opening_started`, `opening_resumed`, `opening_skipped`, `opening_finished` and `opening_replayed` in the version 1 event log. An unavailable pack leaves existing bookmarks intact.

Use `python -B Tools/test_opening.py 4 --render` and `python -B Tools/test_opening.py 8` in a Development package. The tests use isolated worlds and local port 17899. They check clock agreement, late arrival, one private skip, a wardrobe change during the scene, save recovery, completion, host replay, all seats skipping and a damaged bookmark. Run `python -B Tools/test_menu.py --opening` to check the title, Esc menu, restored controls and return home. A source-only build can run the clock and save checks without `--render`.

## Wardrobe verification

Run `python -B Tools/play.py 4 --test --outfits --rejoin 3 --backup` and `python -B Tools/play.py 8 --test --outfits --rejoin 8`. This exercises owner requests, rejection of an invalid choice, replication on every peer, history, reconnect and reload. The backup fixture also checks the restored choices. These checks work without the private assets. Repeat with `--pairs a` and `--pairs b` in place of `--outfits` to exercise both bodies across all eight additional sets with eight players.

A private development build can also run `/Engine/Maps/Entry?Slot=1 -game -NoSteam -CampTest=<unique digits> -FitReview -UseFixedTimeStep -fps=30`. Use a fresh test ID of at most 16 digits. The review records full and detail views in the normal Unreal screenshot directory. Use `-FitPairs` for the sixteen separate lower-body meshes and `-FitFirst` for the first twelve frames of a fresh change. Pick any of the 22 looks with `-FitTurn=ID` for an orbit or `-FitMotion=ID` for a traversal test. Optionally add `-FitTrace` for the applied foot transforms and eyelid movement during traversal. The separate lower-body meshes follow the shirt rig, including the extra knee joints. Current private meshes use four weighted eyelid joints for blinks. Older single-piece meshes can still use their original blink curves. These tests use an isolated standalone world. Review the output before sharing. The game derives the current animation from movement on each machine. No procedural cloth simulation is required.

With CAMP_PACKAGE set to the absolute Windows/Village folder of a private Development build, run `python -B Tools/test_wardrobe.py 4 --rendered 4` or `python -B Tools/test_wardrobe.py 8 --rendered 2`. Each seat makes all 22 changes in an offset order. The test checks the observed sequence on each renderer and headless peer, the exact saved records and event history, then restarts every instance to confirm recovery without extra changes. Use one run at a time on loopback port 17891.

For standalone `-FitReview` tests, choose `-FitLight=1` for neutral, 2 for dusk or 3 for warm light, with `-FitView=1` through 5 for full length through boots. Inspection keeps full detail. In a separate run use `-FitBudget=1` or `-FitBudget=8` with a fixed resolution. Each of 18 scenes samples 120 frames after warm-up, then saves a screenshot. Compare FIT_BUDGET timings, whole-frame draw calls and primitives at the same resolution and settings. Scenes 0–8 use daylight and 9–17 use dusk. Each group of three repeats Wagon, Riverstone and mixed sets at 3.10, 4.35 and 11.75 m in turn. The extra seven figures are stationary previews. Use the network test to verify real connections.

In a private standalone Development build, add `-FitStudy=1` through 9 to the isolated `-FitReview` command above. Add `-FitManual` to move, jump and change clothes with the normal controls instead of running the automatic camera. Omit fixed time stepping for manual play. Always supply a fresh numeric `-CampTest` ID. Restart with the same ID to check persistence.

A study can supply a local top for a two-piece outfit or a complete Riverstone model with its removable handkerchief. Both handkerchief settings reuse one study per character. Wagon Arrival and missing studies use their regular models. Only the existing outfit IDs reach the save and event log. Network games and Shipping builds never select studies. Keep study assets outside the family build and source control.

The host's wardrobe choices and save format are unchanged. In the local wardrobe, L toggles a camera light on the two garment layers. Moving the lens scales its output. Leaving the view restores the original light channels. The network driver also checks that each rendering seat can inspect and leave without a remote light.

For lighting comparisons, add `-FitAmbient` to a Development review to start with the wardrobe light off. A private `-FitStudy` mesh can bring its own animation when the original follower joints match by name, parent and reference pose. The arm joints use the forearm pivot to maintain wrist attachment between clips. A two-panel study with the Drape000 to Drape215 joint layout also checks the moving hem against both legs.

Use `-FitClearance` with `-FitMotion=ID` and an unused test ID to export the 218 evaluated frames to `Saved/Tests/<id>/layers.bin`. It refuses to replace an existing first frame. Each block begins with a 32-bit 0x48464d31 tag and frame index, then byte-sized choice and layer count. Each layer writes a signed 32-bit joint count, a serialized FString per joint on the first frame only, a component-to-world transform and the current reference-to-local matrices. Each matrix stores four rows of three 32-bit floats in Unreal units. Use the active joints on each layer when checking a fit. The trace stays local.

## Walking and running

Hold left Ctrl to walk, release it to jog or hold Shift to run. The host controls speed, records jump actions and saves the landing location. Returning players start at the normal pace. Test with `python -B Tools/test_stride.py 4` and then 8 in a Development build. A guest crosses the clearing, changes pace twice, jumps and stops. Each process checks that it sees the expected movement and the host position after a reload. The test also checks the event sequence.

The private Firelight/Stride set supplies knee and upper leg weights for the separate trousers. Older packs can still use Settlers. The layers ease into each gait at the same foot phase, with a short correction to the planted shoe during speed changes. Footfalls use the local surface. In a fixed 30 Hz review, `-FitTrace` and `-FitClearance` sample the final pose and world transform together. For an audio and video traversal test add `-FitFilm -StrideDir=<empty-frames-folder> -UseFixedTimeStep -FPS=30 -DeterministicAudio` to the isolated motion test. This produces 218 frames and Stride.wav. Check tool grips with `python -B Tools/test_gather.py 4 --frames <empty-frames-folder> --model portrait_07` and repeat with village_09 and a fresh folder.

## Baxter at the fire

Stop within reach and press E to pet Baxter. He can sit for a scratch or stand and wag. The first accepted request pauses his circuit for 6.6 seconds. Further requests wait until the greeting is over. The camper can move away. The host records a version 1 dog_petted event and saves the route offset and any active greeting in the optional baxter block of a version 3 camp. Older camps start at his first stop.

Run `python -B Tools/test_baxter.py 4` and `python -B Tools/test_baxter.py 8 --sitting` in a Development package. Swap the options to exercise both poses at each count. The tests send an out-of-reach request, a valid guest request and a competing request, then reload in fresh processes. The same host clock drives his gait, paw contacts and turns on each client. The shared state checks work without private art. The rendered version needs the private model, materials, sounds and pose tracks.

Use an isolated numeric `-CampTest` and a standalone `?Slot=1` entry with `-UseFixedTimeStep -FPS=30 -PawReview` to inspect the stride and landing. Add `-PawVisit` for a greeting, `-PawStand` for the standing pose or `-PawVillage` for the second camper. Write a full sequence to an empty folder with `-PawDir=<folder> -DeterministicAudio`. Paws.wav goes in the test world.

## Unreal network verification

Run `python -B Tools/test_menu.py` for the rendered title screen and pause check with three headless guests. It drives the same actions as the buttons, verifies that the menu leaves the world untouched, and checks host shutdown and saved names. To run these tests on the standalone game, set CAMP_PACKAGE to the archive's Windows/Village folder for the test process.

After building, run `python -B Tools/play.py 4 --test --rejoin 3 --backup` and `python -B Tools/play.py 8 --test --rejoin 8` separately. These tests create isolated local worlds under Saved/Tests. The host and guests must see the roster and agree on guest 2's movement within 5 cm. The test closes the processes, reopens the world and compares positions. The rejoin test restarts one guest on the same host and checks every other participant for exactly one departure and return. Add `--capture` to render the host and record both notices under Saved/Screenshots. The backup test uses an independent damaged save fixture. No Steam or internet sessions are exercised.

The host keeps damage, fall direction, gathering time, regrowth deadlines and stockpile counts in version 3 of the local camp save. Older camps begin with intact sites. The host sends its clearing layout when a guest has a different copy of World/clearing.json. To test partial hits, contested final blows, range, reload and regrowth use `python -B Tools/test_gather.py 4` and repeat with 8. These tests advance an isolated saved clock between runs. Use the private Firelight art pack for the rendered clearing, implements, music, sound effects and player grip poses.

## Verification

Run these from this folder with Python 3.11 or newer and a C++20 compiler.

- `python -B Tools/test_world_bridge.py` checks the two supported world formats, player coordinates and invalid inputs.
- `python -B Tools/test_sessions.py` checks reconnect log grouping and archive contents.
- `python -B Tools/test_parity.py ../game` compares slot colors and movement settings against the game.
- Compile and run `Tests/CampRulesTest.cpp` to exercise the native slot and position helpers for four and eight players. These checks do not create network peers.
- Compile and run `Tests/BuildRulesTest.cpp` to check how building pieces snap, support each other and finish their corners and roofs.

## Private input files

- `python -B Tools/audit.py ../game` writes an ignored inventory to `Local/asset-inventory.json`. It hashes source files and checks JSON and GLB headers. It excludes generated imports, add-ons and tests. It does not certify art approval or rights.
- `python -B Tools/world_bridge.py <world-folder>` reads world.json and events.jsonl in memory. It checks their byte-for-byte round trip and leaves both files untouched. With the game closed, an optional `--archive <new-path.zip>` writes a new private backup outside the source folder. The archive preserves the original files, checksums, a version 19 document and a separate player pose table. The tool refuses overwrites.
- Keep archives, local manifests, editor caches, debug traces and player data out of source control. A transferred data field still needs the corresponding gameplay code before it can be used in Unreal.

## Migration tracking

Preserve IDs, history, original saves, one body per sex, the eight-player cap and host ownership. Keep F8 available for reports. Use the existing design documents for decisions.

| Area | Evidence required before switching |
| --- | --- |
| Local campfire | Independent host and guests, orbit camera, run and jump, colors and names, rejoin, host exit, recovery, session logs and four-window test |
| Family sessions | Steam identity, invites, transport, eight players, latency, reconnect and updates |
| Persistent world | Terrain, authored sectors and IDs, gathering and regrowth, shared storage, building, supports, gardens and farm state |
| People and movement | Approved character assets and wardrobe, creator, animation, expression, traversal, camera and interactions |
| Story and village | Opening, encounters, dialogue, story days, quests, NPC schedules, cutscenes, save gates and replay |
| Combat and wildlife | Equipment and mastery, opponents, combos, health, respawn, wandering animals and effects |
| Presentation and support | Title, preferences, controls, world lighting, ambience, sound, memories, practice tools, reports, packaging and updates |

A port is ready only after the corresponding gameplay runs on the host and clients, survives save and reload, and passes the project's acceptance checks.
