# The tutorial is solo, and play together starts after it

Dec 21, 2026 · Fable · Nick's call, after playtesting days 1 to 6:

> Multiplayer doesn't kick in until after you finish the tutorial. It's gonna be wonky watching everyone do it together, they should do it separately, and then they may join the host's game after the tutorial.

## The shape

- **Everyone plays the tutorial alone**, in their own world, at their own pace. Every briefing, close-up, choice and job card is for one person. Nobody waits for anyone or gets carried through a lesson.
- **Joining opens when your tutorial is finished.** After day 11, the game says play together is open. You can host your village or join someone else's.
- **Joiners land in the host's village.** The host's buildings, villagers, records, shop shelves and story are the village everyone plays in.
- **Your own village is kept.** It stays saved on your machine, and you can host it any time.
- **About 3 to 4 hours in all** (Nick, Dec 21). All eleven teachers and lessons stay, but each story day runs 15 to 20 minutes instead of 45 to 60. Cut repetition, not lessons: no step repeats an action more than about three times, and gathering amounts stay small.

## What a player carries into any village

Personal things follow the player everywhere, both ways. What you earn in the host's village is still yours when you go home.

| Yours (travels with you) | The village's (stays with the host) |
| --- | --- |
| Character look, name and height | Buildings, lots and their looks |
| Skill levels, XP and unlocks | Villagers, their homes and schedules |
| Your bag, named sword, tools and their maker tags | The stockpile, the shop shelf and sales |
| First-taste stamina, Well Fed, health for good | Village records, the garden board, the family board |
| Personal medals and best scores | Crops in beds on the host's land |
| Job cards seen, your journal | Story progress past the tutorial |
| Bestiary pages you found (your name stays on them) | The host's bestiary, which gains your finds as "found by" you |
| Recipes you discovered (your name stays on them) | The host's recipe book, which gains your discoveries |

A joiner gets a homestead stake in the host's village the first time they join, and places it themselves.

## What this changes for the build

- **Tutorial missions and story are tested solo.** The 1, 4 and 8 peer checks for days 1 to 11 become one solo run per day. `each` and `shared` both mean "you". Late joiners in the middle of the tutorial no longer exist.
- **`together` steps become "with a villager".** Pushing the cart, lifting the cabin wall or pumping the bellows is done alongside the teacher (Bramble lifts the other end, Tobin pumps with you). Nobody waits for more hands.
- **Everything that lasts past the tutorial is still host-authoritative** and still has to sync with 4 and 8 players: skills, bags, tools, farming, cooking, the shop, decorating, the Whisperwood, challenges and records. AGENTS.md rule 3 still applies to those systems in the open game.
- **Job J1** builds the joining: see the [build order](tasks/tutorial-build-order.md).
- Systems already built for groups in T1 to T9 (shared deliveries, waiting for everyone's `each` step, late-joiner catch-up) can stay in the code, but the tutorial doesn't need them. Don't spend time removing them.

## Later, not now

- A "skip tutorial" button for players who have already finished it once, which starts them with starter skills. Recommended. Waits on Nick.
- Online play from separate houses (the parked Steam drafts) uses the same joining rules.
