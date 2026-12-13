# Hazelett Village overnight report · December 13, 2026

All seven tasks and two follow-up fixes are drafts. Nothing was merged. The story review order is #146, #147, #148, #149, #150, #151, then #152. Text and network testing are separate.

## Tonight’s list

1. UI1 done in [#144](https://github.com/nhazelett/hazelett-village/pull/144). [720p](https://github.com/nhazelett/hazelett-village/blob/codex/ui1-readable-text/screens/ui1/1280x720.jpg) and [1080p](https://github.com/nhazelett/hazelett-village/blob/codex/ui1-readable-text/screens/ui1/1920x1080.jpg) comparisons cover 14 views each. Automated size and bounds checks passed. The creator keeps its own serif overrides.
2. ST1a done in [#146](https://github.com/nhazelett/hazelett-village/pull/146). The Mayor stakes one lot. Both gate settings were tested and a simulated older save kept six cabin pieces and one claim through two restarts.
3. ST1b done in [#147](https://github.com/nhazelett/hazelett-village/pull/147). Four players reached day 3, with a midday restart and a late arrival. The cabin spawn or a floor at home counts as a bed. A world without a recorded cabin can use the fire.
4. ST1c done in [#148](https://github.com/nhazelett/hazelett-village/pull/148). The two-minute walk recorded Bramble at 29 seconds, Clem at 39 and Hale at 58.92, with Baxter beside a player.
5. ST2 done in [#149](https://github.com/nhazelett/hazelett-village/pull/149). Four players raised the frame, held the wall, hung four sections and woke on day 3. The later models in the pictures are previews. The job with the old network test passed on its one retry.
6. NET2 done in [#143](https://github.com/nhazelett/hazelett-village/pull/143). The local test connection was losing updates before simulated loss. All ten runs passed with the same 6% limit. First-window loss went from 9.78% to 1.90%.
7. FAM1 done in [#150](https://github.com/nhazelett/hazelett-village/pull/150). [26 steps](#rehearsal), four characters, two nights, a restart and eight players in the same world. [Player 1 clips and logs](https://github.com/nhazelett/hazelett-village/actions/runs/49074678461) are in the fam-proof download. The two visual fixes are [#151](https://github.com/nhazelett/hazelett-village/pull/151) and [#152](https://github.com/nhazelett/hazelett-village/pull/152).

## Lines for Claude

- `[LINE NEEDED: Clem greets Bramble by name]`
- `[LINE NEEDED: Mayor greets Bramble by name]`
- `[LINE NEEDED: Mayor greets Clem by name]`
- `[LINE NEEDED: Mayor falls asleep mid-sentence]`

## Rehearsal

**Visual findings from the stills**

- Step 02 showed Juniper's name covering Bramble’s first sentence. [#151](https://github.com/nhazelett/hazelett-village/pull/151) puts the speech card in front. The four-player repeat reduced the number of name-coloured pixels across the words from 346 to zero. [Comparison](https://github.com/nhazelett/hazelett-village/tree/codex/fam1-fix-speech/screens/fam1-fix-speech) · [Logs](https://github.com/nhazelett/hazelett-village/actions/runs/49075735460).
- Steps 23 and 24 showed oversized names in the cabin. [#152](https://github.com/nhazelett/hazelett-village/pull/152) caps their size at close range. The outline filled the whole 260-pixel sample before and measured 86 pixels after, both on waking and after reload. [Comparison](https://github.com/nhazelett/hazelett-village/tree/codex/fam1-fix-cabin-names/screens/fam1-fix-cabin-names) · [All 26 steps repeated](https://github.com/nhazelett/hazelett-village/actions/runs/49077083674).
- **Open for Claude** — [The camera can still end up behind a teammate](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-fix-cabin-names/screens/fam1-fix-cabin-names/after-23-day-three.jpg) when four players wake in a one-floor cabin. I left player and settler visibility alone. No other unresolved gameplay issues surfaced in this run.

**Test notes**

The table records the original mission and save checks. Those checks did not detect the two visual issues. The earlier rack failure came from the test requesting an unavailable choice. The walk ended early under the recorder’s real-time limit. It reached 0.52 m from the gate after measuring game time. One guest reported four resources still loaded when the recorder stopped immediately. Leaving through the session and letting it finish cleanup cleared that error. No game changes were made in the rehearsal. The hare went from 25 health to 0 and the Pinehollow boar from 80 to 30. The combat check required a landed hit. The restart compared the four identities and appearances, equipment and hits, construction IDs and pieces, shared supplies, plot, spawn, lantern count, wagon location, letter, bunting, chapter progress and building stages.

The test opened the porch, used the random appearance button and pressed Ready for each new player. It sent normal requests for chores, construction, the rack, shared tasks and sleep. It moved players to work sites, to the animals between attempts and to the last 17 metres of the trail. It used movement input from there. It advanced waiting time for the two fire scenes, the Mayor’s welcome and walk, the next crop day and the eight-player visit. No mission was marked complete by a shortcut. Each video samples the step in order. Times below are elapsed seconds on the test computer, excluding video processing.

| Step and still | Result | Seconds | Failure log |
|---|---|---:|---|
| [01-porch](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/01-porch.jpg) | PASS | 35.1 |  |
| [02-bramble](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/02-bramble.jpg) | PASS | 1.7 |  |
| [03-wood](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/03-wood.jpg) | PASS | 18.2 |  |
| [04-stone](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/04-stone.jpg) | PASS | 8.3 |  |
| [05-wall](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/05-wall.jpg) | PASS | 6.2 |  |
| [06-cabin](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/06-cabin.jpg) | PASS | 7.5 |  |
| [07-garden](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/07-garden.jpg) | PASS | 4.4 |  |
| [08-plant](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/08-plant.jpg) | PASS | 4.6 |  |
| [09-road](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/09-road.jpg) | PASS | 21.4 |  |
| [10-first-fire](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/10-first-fire.jpg) | PASS | 8.6 |  |
| [11-morning](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/11-morning.jpg) | PASS | 4.3 |  |
| [12-homestead](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/12-homestead.jpg) | PASS | 3.6 |  |
| [13-harvest](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/13-harvest.jpg) | PASS | 3.1 |  |
| [14-more-wood](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/14-more-wood.jpg) | PASS | 15.2 |  |
| [15-band-house](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/15-band-house.jpg) | PASS | 5.8 |  |
| [16-cottage](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/16-cottage.jpg) | PASS | 6.7 |  |
| [17-rack](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/17-rack.jpg) | PASS | 2.4 |  |
| [18-hare](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/18-hare.jpg) | PASS | 19.4 |  |
| [19-boar](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/19-boar.jpg) | PASS | 13.6 |  |
| [20-gate](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/20-gate.jpg) | PASS | 9.7 |  |
| [21-bunting](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/21-bunting.jpg) | PASS | 7.9 |  |
| [22-band-night](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/22-band-night.jpg) | PASS | 10.8 |  |
| [23-day-three](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/23-day-three.jpg) | PASS | 4.3 |  |
| [24-restart](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/24-restart.jpg) | PASS | 22.2 |  |
| [25-eight](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/25-eight.jpg) | PASS | 30.6 |  |
| [26-goodbyes](https://github.com/nhazelett/hazelett-village/blob/codex/fam1-rehearsal/screens/fam1/26-goodbyes.jpg) | PASS | 1.4 |  |

## Three things to try first

1. **Build a cabin together.** Stay outside while the other three go to bed. Walk into the cabin and press E last. Watch for one morning and one welcome.
2. **Take the post from the crate to the Band House.** Have a guest hold E across the road, let go early, then try again. Hang the fourth section of bunting and look for the burnt letter on the board.
3. **Stay by the fire at dusk.** Watch who gets there first, where Baxter lies down and what happens to the Mayor on his bench. After sleeping, close the world and reopen it to check the new walls and your own plot.
