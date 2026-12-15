# Hazelett Village • Tuesday morning, December 15

## Afternoon test with the walking Old Stump

Open **C:/workspace/HVStory15/Combat16/Play-Mobile-Stump.cmd** on the test PC, or extract **Old-Stump-Meshy-Windows.zip** on another Windows PC. Close any running village first. This version uses Nick’s Meshy stump. The older test below still has the stationary tree.

Walk forward and let him close the last few metres. Tap right mouse just before a gold sweep hits. While locked on, tap Shift as the red slam lands. Stepping outside the ring works too. Every parry leaves him open for a counter. At half health he bows for about three seconds. Watch for alternating attacks after he rises. The solo health pool, co-op scaling and damage per hit are unchanged.

[Front](../screens/stump-footwork/01-front.jpg) · [Side](../screens/stump-footwork/02-side.jpg) · [Gold sweep](../screens/stump-footwork/gold.jpg) · [Red slam](../screens/stump-footwork/red.jpg) · [Opening](../screens/stump-footwork/opening.jpg)

[Repeated clicks](../screens/stump-footwork/pressure.txt) and [defensive play](../screens/stump-footwork/defense.txt) use scripted inputs on foot. The [group](../screens/stump-footwork/party.txt) is moved back into range for each chain. The [restart](../screens/stump-footwork/visitors.txt) checks position and wounds. The original [solo rehearsal](../screens/stump-footwork/solo.txt) pulled a Mossback into the fight, so use the isolated runs to judge the boss. Some camera angles can still catch a branch and roots can overlap a player.

## Quick combat playtest

On the test PC, open **C:/workspace/HVStory15/Combat15**. On a second PC extract **Combat-Playtest-Windows.zip** first. Close any local village. Each shortcut starts from a fresh copy of a separate day-five world with full health and a sword.

- **Play-Whisperwood.cmd** starts at the gate. Keep the glowing mushrooms on your left. Try taking one small group at a time before pulling the next one.
- **Play-Old-Stump.cmd** starts just outside the fight. Walk forward, lock on with Ctrl and click to attack. Tap right mouse to parry the gold sweep. Tap Shift while locked on to dodge out of the red circle. At half health, close in while the heartwood drops. Look for the change in rhythm when it rises.
- For a manual test on the new branch, the host can toggle **F7 → Feel → Story days → Old Stump preview** with testing unlocked. The preview gives no story credit. The normal encounter waits until chapter 8. The playable chapters still end at 4.

## How Nick plays the original story build

On the test PC, open **C:/workspace/HVStory15/preview15/Play-Whisperwood.cmd**. For another Windows machine, extract the complete playtest ZIP first. Always use the launcher. It puts a separate village in PrivateSave. Your usual cabin stays in its own world. Leave **New World** alone on your regular copy.

1. Pick **Local play → Play**. Finish the player card. Once you're in the world, press **F7 → Feel → Story days → Jump to chapter → 3**. Close with F7. Jump once on a fresh save. Jumping again clears lesson progress. Use Space to advance dialogue.
2. Find the smoking ruin east of the fire. Collect wood and stone, 20 each solo or 22 each with four. Use E at the ruin. Hold E at the striped rocks for iron, then at the bellows until the forge glows. Look for the bass at the fire and the feather at the mailbox. Rest with E at night near the fire in this shortcut world. Everyone needs to sleep.
3. At the fire, each player takes a named sword with E. Face the practice post beside the forge. The family needs three left clicks in total. Anyone who missed the handover can collect theirs at the post.
4. Head south to the green sign. Press E and watch Pip, the Mayor and Wren. Follow the prints west without Shift and stop about four metres from the hare. Follow the dirt trail to the waystone. Use E. Fight the Thornlings, then the Mossback. Leave through the gate together to start dusk. Look up at the Band House before sleeping.
5. Revisit after the woods have stood empty for 70 seconds. Follow the glowing mushrooms on the left through the hollow, ridge and grove to the lantern shrine. Keep them on your right coming home. Hold E beside a fallen friend or hold R to use the selected respawn point.

Allow roughly 25–40 minutes for a first playthrough including the return trip. This is a planning estimate. Rehearsals move players between objectives, accelerate some clock transitions and use ordinary attack inputs. They don't measure a family's walking or reading pace.

**Try these three first**

- Have two people pump the bellows at once. See if the extra hands feel useful.
- Sprint near the hare once, then try the trail slowly. Check whether it is obvious where to restart.
- Take the ridge together. Have someone help a fallen friend up and check how the warnings read through the pines.

## Morning handoff

| Stage | State |
|---|---|
| 0 | The one-body change is in main through #166. Left #165 and the separate creator work alone. No merge-ready production branches were available for the other hair, movement or enemy studies. Kept private experiments out of this stack. |
| ST3 | [#167](https://github.com/nhazelett/hazelett-village/pull/167) • Forge through morning four, four processes and a restart. |
| ST4a | [#168](https://github.com/nhazelett/hazelett-village/pull/168) • Named swords, shared post, Pip's arrival and tracking. Fixed an early label allocation and late pickup taking priority over Baxter. |
| ST4b | [#169](https://github.com/nhazelett/hazelett-village/pull/169) • Gate switch, stone, first fight, dusk, Band House, sleep and day five. |
| WW1 | [#170](https://github.com/nhazelett/hazelett-village/pull/170) • Gate, hollow, ridge, grove, lantern shrine and return. Both solo and four-player visits reached the shrine. Seven natural obstacles were regenerated onto the shoulders after the route changed. |
| Combat | [#175](https://github.com/nhazelett/hazelett-village/pull/175) follows #172. More enemies for a group, with individual fights kept short. |
| WW2 | [#176](https://github.com/nhazelett/hazelett-village/pull/176) follows #175. Added the Old Stump and host preview after the earlier drafts passed. |
| FAM2 | [#171](https://github.com/nhazelett/hazelett-village/pull/171) • All eight local steps passed, including the four-player restart, newcomers 5–8, departure and rejoin. [Step table](../screens/fam2/steps.md) · [Log](../screens/fam2/run.txt) |
| Hare view | [#172](https://github.com/nhazelett/hazelett-village/pull/172) • Wren steps aside when the lesson ends. See [before](../screens/fam2/09-hare.jpg) and [after](../screens/hare/09-hare.jpg). |

## Combat follow-up

A Thornling takes three clean light hits, the forest boar four and a Mossback eight. The route has 11 enemies solo, 16 with four players and 19 with eight. Up to two enemies can attack each player at once by default. The [solo run](../screens/pack-balance/solo.txt) reached the shrine and returned with one respawn. The [four-player rehearsal](../screens/pack-balance/family.txt) logged four shrine visits, 20 defeats over two visits and zero respawns. The earlier five and nine respawn results below predate this tuning.

The Stump takes 480 damage solo, plus 55% of that per additional nearby player when first hit. The [solo fight](../screens/old-stump/solo.txt) took about 29 seconds and the [four-player fight](../screens/old-stump/family.txt) about 22. Both used scripted positioning and light attacks. Neither needed a respawn. A coordinated group may find the fight short. The camera can catch the shrine or pines and limbs can overlap up close.

The first group test exposed a stale preview switch on guests. After the fix [all players agreed](../screens/old-stump/visitors.txt) on the switch and a wounded boss kept its health across restart and a change from four players to eight and back. [440 tests passed](../screens/old-stump/suite.txt). Some short shutdowns warned of resources in use. [Both packaged starts](../screens/old-stump/packaged.txt) passed on a verbose rerun. No new dialogue. The practice creatures and separate motion work in #173 and #174 are outside this build.

## Original morning results through #172

All changes are drafts. No merge or version change. No Meshy or Suno credits used. Open the **Chapter rehearsals** run under Checks on each PR for the player-one reel and logs. No CI jobs were manually retried. The original four-player route used 14 foes versus 11 solo. With 60 rendered frames per sample at a 30 fps cap on the RTX 4060 laptop, village median / p95 was 33.29 / 34.66 ms and ridge was 33.31 / 34.90 ms. That says little about uncapped performance. The [morning suite](../screens/hare/suite.txt) passed 434/434. On Windows the packaged game hosted a fresh village, saved it and shut down cleanly in a separate test profile. The new hare test [failed at all five player positions](../screens/hare/before.txt) before the fix. [All 20 lesson assertions passed](../screens/hare/after.txt) afterward. The headless renderer also printed null-material cleanup errors in creator tests. No creator code changed.

I ran the [whole family rehearsal again](../screens/hare/family-replay.txt) on the #172 game code with the trail changes and Wren fix. All eight steps passed again. The host recorded 18 defeats, four shrine visits and 5 respawns. No script or engine errors appeared in the eight player logs. Travel and some clock changes were scripted both times.

## Draft lines

**Tobin**

- “Soot, that's my last good glove. Give it here.”

**Wren**

- “Walk. If you can hear your feet, so can he.”
- “Hear that? The birds came back.”

## Art review

The links show live Godot views. Soot, Pip, the hare, the rack and waystone reuse existing assets. Tobin and Wren use the locked settler rigs. The forge shells, bellows, bass and Band House stages were made in Blender. Other dressing uses game meshes.

| Creation | Front | Side | In play |
|---|---|---|---|
| Tobin and Soot | [View](../screens/fam2/01-step-front.jpg) | [View](../screens/fam2/01-step-side.jpg) | [View](../screens/st3/01-soot.jpg) |
| Ruined forge | [View](../screens/st3/02-ruin-front.jpg) | [View](../screens/st3/02-ruin-side.jpg) | [View](../screens/st3/01-soot.jpg) |
| Restored forge | [View](../screens/st3/03-smithy-front.jpg) | [View](../screens/st3/03-smithy-side.jpg) | [View](../screens/st3/07-fire.jpg) |
| Iron outcrop | [View](../screens/fam2/04-outcrop-front.jpg) | [View](../screens/fam2/04-outcrop-side.jpg) | [View](../screens/st3/04-ore.jpg) |
| Bellows | [View](../screens/st3/04-bellows-front.jpg) | [View](../screens/st3/04-bellows-side.jpg) | [View](../screens/st3/03-smithy-front.jpg) |
| Upright bass | [View](../screens/st3/06-bass-front.jpg) | [View](../screens/st3/06-bass-side.jpg) | [View](../screens/st3/06-night.jpg) |
| Band House roof | [View](../screens/st3/02-band-front.jpg) | [View](../screens/st3/02-band-side.jpg) | [View](../screens/fam2/02-band-front.jpg) |
| Mailbox and feather | [View](../screens/st3/07-mail.jpg) | [View](../screens/fam2/07-mail-side.jpg) | [View](../screens/fam2/07-mail.jpg) |
| Practice post | [View](../screens/st4a/02-post-front.jpg) | [View](../screens/st4a/02-post-side.jpg) | [View](../screens/st4a/03-rack.jpg) |
| Wren and Pip | [View](../screens/fam2/15-guide-front.jpg) | [View](../screens/fam2/15-guide-side.jpg) | [View](../screens/st4a/05-pip.jpg) |
| Trail sign | [View](../screens/st4a/04-marker-front.jpg) | [View](../screens/st4a/04-marker-side.jpg) | [View](../screens/st4a/08-prints.jpg) |
| Bramble wall | [View](../screens/st4b/10-wall-front.jpg) | [View](../screens/st4b/10-wall-side.jpg) | [View](../screens/fam2/10-wall-front.jpg) |
| Glade marker | [View](../screens/st4b/16-glade-front.jpg) | [View](../screens/st4b/16-glade-side.jpg) | [View](../screens/st4b/15-clear.jpg) |
| Finished Band House | [View](../screens/st4b/18-band-front.jpg) | [View](../screens/st4b/18-band-side.jpg) | [View](../screens/st4b/18-roof.jpg) |
| Glowing trail mushrooms | [View](../screens/hare/11-caps-front.jpg) | [View](../screens/hare/11-caps-side.jpg) | [View](../screens/ww1/25-b-grove.jpg) |
| Old Stump | [View](../screens/old-stump/01-front.jpg) | [View](../screens/old-stump/02-side.jpg) | [Sweep](../screens/old-stump/family-gold.jpg) · [Split](../screens/old-stump/04-split.jpg) · [Solo](../screens/old-stump/solo.jpg) |
| Lantern shrine | [View](../screens/ww1/27-shrine-front.jpg) | [View](../screens/ww1/27-shrine-side.jpg) | [View](../screens/ww1/26-lights.jpg) |

[Blade inscription](../screens/st4b/01-sword.jpg) · [Hare](../screens/hare/09-hare.jpg) · [Trail lights](../screens/ww1/25-b-grove.jpg) · [Four-player route log](../screens/ww1/run.txt) · [Solo log](../screens/ww1/solo.txt)

## Original rehearsal issues and judgment calls

The rehearsal found Wren standing over the hare. A separate patch moves her onto the far shoulder. The camera can still catch a pine or a player in a crowded scene. All four shrine visits and 18 defeats were logged. Nine respawns in the long rehearsal warrant a human difficulty check, especially on the ridge. [Event counts](../screens/fam2/events.txt)

- The music is the existing song. Tobin carries and sways with the bass. His fingers and the sound do not yet have a separate bass performance. The anvil uses the stone-pick sound.
- Human acting, the owl's shoulder perch, the feather markings and the roof pose need a close look. The animals use their existing models with scripted movement. The name reads at handover, the rack and the post. There is no lettering texture on the blade.
- The guided walk and return use simple staging. The mushroom caps can look washed out. Some trees obscure the camera and the shrine arrival. The shrine is scenery. The loot table gives kindling, moss, hide, meat and tusks. The full rehearsal checks the route but does not pick up every drop. No red-box reward was added. The route could run short of the 10–15 minute group target, especially for experienced players. The fight tests reposition players, so human timing and difficulty still need a playthrough.
- The entry wall covers the trail opening. It isn't a fence around the entire forest. Day five uses the existing timed cycle. Story chapter five is outside this stack.
