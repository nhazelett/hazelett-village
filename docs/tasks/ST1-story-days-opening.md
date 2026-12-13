# ST1 The real opening: clear start, story days, schedules

**Owner:** Codex. No version change in the PR. Read `docs/story-script.md` first
(approved by Nick 2026-12-12) and the bible section "The story script".
This file is the build spec for the first three steps of that script's
"What to build next". Split into more than one PR if that is cleaner; ST1a,
ST1b, ST1c below are independent enough.

Do not change existing story dialogue. New lines needed here are written in
`docs/story-script.md`; if a line is missing, leave a clearly marked
placeholder and list it in the PR for Claude to write.

## ST1a Clear the start
- **One promise at a time.** Today the Mayor's morning stakes six lots from
  `game/world/data/mayor_morning.json`. Stake only ONE: the Band House, just
  inside the village entrance where the old road comes in, door facing the
  Hearth. Keep the other lots out of sight (no stakes, twine or signs) until
  their chapter. Make "which lots show" data-driven by chapter so later
  chapters only add a row. Existing saves: lots already shown simply stop
  being drawn; never move or delete anything a player built or claimed.
- **Fire circle stays clear.** After the Mayor's morning (chapter 2), Clem's
  wagon and the ox park at the Band House lot, not 6 m from the fire. Only
  seats and earned Hearth pieces live inside the ring.
- **Story switch.** One host world setting, `story_gates`, saved with the
  world. When ON, the weapon rack and the Whisperwood trail (a bramble wall
  across the trailhead) stay closed until the chapter that opens them (4).
  Because chapters 3 and 4 do not exist yet, the default for now is OFF, so
  nobody loses combat. New worlds flip to ON only when chapter 4 ships.
  Tests cover both states.

## ST1b Story days and chapters as data
- **Chapters as files.** `game/world/data/chains/bramble.json` is chapter 1.
  Generalize it: one file per chapter with id, order, giver(s), entrance
  scene, missions, which mission is the last of the day, night payoff, next
  hint, and what appears in the village. Chapter 2 gets its file (missions
  2.1 to 2.4 from the script; 2.1 is today's homestead claim).
- **No timer in chapters 1 to 11.** While a story chapter is active the sky
  does not run on a clock. Light moves with progress: morning until the first
  mission is done, midday until one mission is left, afternoon while the last
  is open.
- **Dusk on the last mission.** The moment the day's last mission completes:
  light turns gold, the band's first notes carry, villagers walk to the fire.
  Mark the last mission in the HUD with a small moon so nobody ends the day by
  accident.
- **Night lasts until bed.** Night holds until every online player is in a
  bed (shared cabin or their own). Then morning, and the next chapter's
  entrance. If no next chapter exists yet, fall back to today's timed cycle
  so the world never freezes at night.
- **Sessions.** Quit mid-day and the world resumes at the same point in the
  same story day. Save schema bump with defaults; old worlds map onto the
  chapter they have already finished.
- **Testing shortcuts** (F7 family): finish current mission, skip to dusk,
  skip to morning, jump to chapter N.
- Host-authoritative and synced. Late joiners land in the current story day.

## ST1c Schedules
Replace the Mayor's 30-second loop and Baxter's 40-second hop.
- **Stations, not wandering.** Each character has a home, a work spot, a
  lunch spot and a fire seat per day block (morning, midday, afternoon, dusk,
  night). They walk only when the block changes. Data-driven table, one row
  per character, keyed by chapter so a character only uses places that exist.
  Rows for Bramble, Clem, the Mayor and Baxter are in the script's "Who is
  where" table.
- **Booked spots.** No two characters are ever assigned the same spot in the
  same block. A test checks the whole table.
- **Staggered doors and keep right** on the road and lane.
- **Hello rule.** If two villagers come within 2 m while walking, the one who
  joined the village later stops, faces the other, says a hello line by name,
  and waits until the path is clear.
- **Players win.** Villagers path around players and build ghosts; blocked
  for 5 s, they take another route.
- **Walk to the fire, fixed order:** Bramble first, Clem ten seconds behind,
  then others farthest-home first about 20 s apart, the Mayor last. Baxter
  goes with the first player who heads for the fire and lies beside them.
- Pure function of story-day state where possible, as `hearth_nights.gd` is
  today, so host and clients agree without new messages.

## Proof
- Fresh four-player world: day 1 through the morning of day 3 with stills at
  each dusk, each night and each morning. One still from above showing the
  fire circle on day 2 with only seats, the Mayor and Baxter inside it.
- A two-minute clip of a full dusk walk showing arrival order and no bumping.
- Old save (Nick's layout: cabin inside the Hearth reserve) loads with every
  build intact.

## Not in this task
Building stages and art for the Band House and Mayor's cottage (needs Meshy
art from Claude), Tobin's and Wren's chapters, any change to hearth levels.

## You may propose a better way
Say "Can I try this instead?" in the PR and try it.
