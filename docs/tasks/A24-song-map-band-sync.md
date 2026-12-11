# A24 Song map: the band and dancers move with the music

**Owner:** Codex (GPT-6.3 Astra: it can listen to audio and watch video).
**Supervisor:** Claude reviews every round before Nick sees it. Nick is the second set of eyes.
**Version:** none in the PR (Claude stamps it at merge).

## Goal (Nick, 2026-12-11)
The Hearth band's hands and bodies match the song they are playing: strums
and bow strokes land on the notes, the fiddler gets lively on happy parts and
calm on slow ones, and villagers who dance move to the same beat.

## Song
Start with ONE song: **Two Old Friends** (`game/audio/music/two_old_friends_banjo.ogg`
and `two_old_friends_fiddle.ogg`, separate stems, played together by
`game/world/evening/camp_band.gd`). Because the stems are separate you can
hear exactly when each instrument plays.

## Part 1: the song map (data only)
Listen to both stems and write `game/world/data/songs/two_old_friends.json`:
- `bpm`, `offset` (seconds to the first downbeat), `beats_per_bar`
- `sections`: `[{"start": s, "end": s, "mood": "happy"|"calm", "energy": 0..1}]`
- per instrument (`banjo`, `fiddle`): `notes` = list of note onsets in seconds
  (strum / bow-direction changes), and `rests` = spans where it is silent
- Write a tiny check script (`tools/check_song_map.py`) that loads the stem,
  finds onsets with a simple energy detector, and prints how many map notes
  fall within 60 ms of a detected onset. Paste its output in the PR.

## Part 2: drive the band from the map
Do NOT replace the posing systems Claude built. Use them:
- `game/world/evening/musician.gd`: `set_pose(t)` / `_pose()` place the
  instrument (`_play_place()`), reach the hands (`_reach`), keep the bow on
  the strings (`STRINGS`), and roll elbows out (`guard.swivel_clear`).
  Today the stroke is `sin(_phase*7.0)`. Replace it with a stroke curve from
  the map: each note = one stroke (banjo: pick down/up; fiddle: bow changes
  direction), rests = hands still on the instrument.
- `game/characters/meshy_humanoid.gd`: `groove` (0..1+) and `bpm` drive the
  body sway in `add_life()`. Set `bpm` from the map and `groove` from the
  section `energy` (Clem: happy = lively, calm = gentle; Bramble: half of hers).
- Keep `curl` (finger curl per hand) as it is unless a grip clearly needs more.

## Part 3: dancing villagers (after Parts 1-2 pass review)
Villagers near the fire who are not playing can dance: hand-keyed key poses
blended on the beat (same idea as `game/world/two_hand_swing.gd`), body
sway from `add_life`, and `guard.apply()` so arms never pass through bodies.
Nick does NOT want lots of per-villager dance clips: one shared set of
simple moves on the shared rig.

## Rules
- Never break `tests/test_body_clipping.gd` or `tests/test_meshy_evening.gd`.
  Add a test that the stroke changes direction within 60 ms of each mapped note.
- You may use the Godot MCP on Nick's PC to run the game and record clips to
  check your own work. Attach a short clip or frame strip to the PR.
- The map is data: one JSON per song, no code per song. A second song must
  only need a new JSON.
- Claude reviews frames, the clipping tests and the timing check before the
  build goes to Nick.
