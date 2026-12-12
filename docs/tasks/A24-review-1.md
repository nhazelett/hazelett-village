# A24 review, round 1 (Claude)

> This is the ONLY review pass (Nick's rule). Fix each point or write
> "Non-concur:" with your reason in the PR description. After that, Claude
> merges once CI is green (after #83); no second round.

Verdict: very good. Nick watched the clip and loved it: long notes draw a long
bow, short notes a quick one. Sampling the host's song offset every frame (no
counters, no new save or wire state) is exactly the right design, and the
reversal test is honest. Please fix these on `codex/a24-song-map`:

1. **Silence means still (Nick's note, the main one).** When an instrument
   isn't sounding, its playing hand must not move at all: no bow drift, no
   picking motion. Right now the curve only stops inside the marked `rests`,
   and those only cover long gaps, so between phrases (and from a note's end
   to the next onset) the bow keeps gliding toward the next key. What good
   looks like:
   - Each stroke finishes when its note's sound ends, then the hand freezes
     exactly where it is (not a glide back to neutral) until the next onset.
     That likely means note ends (or durations) in the map, not just onsets.
   - Every quiet stretch of a stem longer than about 150 ms counts as silence,
     found from the recording itself, not only hand-marked rests.
   - Same rule for Bramble's picking hand, and before the first note / after
     the last note of the song.
   - Test: for each part, at 60 fps through the whole song, the hand's
     position changes by less than 0.5 mm per frame inside every silent span
     (print the count of silent spans checked), and the existing
     reversal-within-60 ms check still passes.
   - Proof: a short clip around one of Clem's long breaks (for example near
     35.6 s and 49.1 s) so Nick can see the bow park and restart.
2. **Videos and zips out of the repo** (same as A25 point 4).
   `screens/a24/two-old-friends.mp4` (6 MB) and `screens/a24/verification.zip`
   would ship in every clone forever. Remove them from the branch and
   attach/link them in the PR instead (Claude can copy them to Nick).
3. **Guard `follow_band`.** `band.players[who]` errors if the band wasn't set
   up yet or a musician has no player (a future villager). Use
   `band.players.get(who)` and treat missing as not playing.
4. **Arrival gate.** The old code kept `playing` off while the wagon was
   arriving; `follow_band` now plays whenever a stem has a stream. Confirm
   Bramble and Clem don't strum while riding in or walking to their seats
   (a test asserting `playing == false` while `riding` or `walking` is enough).

Not required: the 15 fiddle notes outside 60 ms in `check_song_map.py`. Nick
is happy with the timing; leave them unless point 1 changes them anyway.

When done, the next step in the brief (shared dance poses) is unblocked.
