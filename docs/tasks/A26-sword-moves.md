# A26 Sword and shield moves: make them look great (Astra)

Claude wrote the move list and wired every move to the buttons (C4b). Each move
plays a combo from `game/world/data/combos.json` with a rough first pose. Your
job: make each one look fast, powerful and readable, in Combo Studio (F6), then
Nick reviews in the game. One QA pass from Claude, then merge (AGENTS.md).

## The feel we want (Nick: "Stellar Blade combat")
- **Fast.** Light hits land 0.12 to 0.2 s after the click. Nothing floaty.
- **Readable.** Every hit has a clear wind-up shape, a fast snap through the
  target, and a short held follow-through. The silhouette alone should tell you
  which move it is.
- **Weight from the hips.** Hips turn first, chest follows, arm last (that is how
  `twist` + `r_reach` should move between beats). Feet stay planted on lights,
  big step on lunges, deep plant on heavies.
- **Exaggerated, athletic, powerful** (Nick's style bar from the axe swing). Push
  poses further than feels safe; Nick will say if it's too much.
- **Clean.** No arm or sword through the body. Run `tests/test_body_clipping.gd`
  style checks on the poses you change.
- Not comedy. Grounded hero, not cartoon.

## How the moves are wired (don't change the names)
`game/world/data/moveset.json` says which button plays which combo by NAME.
Change the poses and timing inside `combos.json`; keep the names. If a move
needs different timing than listed below, change it and say why in the PR.
Hit times are the beat `at` values; damage happens on beats with `hit: true`.

| Combo name | Button | What it looks like | Hit at | Recover | Hits |
| --- | --- | --- | --- | --- | --- |
| `Sword light 1` | LMB | Quick flat cut right to left across the chest. Small hip turn, shield arm tucks in. | 0.16 | 0.30 | one target, 2.2 m |
| `Sword light 2` | LMB again | Backhand rising cut left to right, low to high, hips whip back. | 0.14 | 0.30 | one, 2.2 m |
| `Sword light 3` | LMB again | Overhead chop straight down, short step in, chest drops over the cut. | 0.18 | 0.34 | one, 2.4 m |
| `Sword light 4` | LMB again | Full 360 spin cut, finisher. Crouch on the way round, sword arm out wide. | 0.28 | 0.50 | everyone around, 2.6 m |
| `Sword pause thrust` | LMB after a short PAUSE following light 2 | Lunge thrust: big step, low stance, arm fully straight, 1.5 m travel. Stellar-Blade-style "pause combo" branch. | 0.20 | 0.40 | one, 3.2 m |
| `Sword heavy` | hold LMB | Plant feet wide, sword cocked high over the right shoulder, huge diagonal cleave down to the left. Big hip drop. | 0.42 | 0.55 | arc in front, 2.8 m |
| `Sword dash cut` | LMB while sprinting | Super quick running slash, 2.5 m travel, low and leaning in. | 0.12 | 0.35 | one, 2.6 m |
| `Sword spinning leap` | hold LMB while sprinting | Nick's move: leap forward, 3 spins in the air hitting on each, land in a crouch. | 0.42 / 0.6 / 0.78 | 0.5 | everyone around each spin |
| `Sword riposte` | LMB right after a PARRY | Shield bash forward then a straight thrust. Snappy, it's the reward. | 0.10 / 0.26 | 0.40 | one, 2.4 m |
| `Sword dodge counter` | LMB right after a PERFECT DODGE | Slide back in and cut low to high in one move, 1.5 m travel. | 0.14 | 0.36 | one, 2.6 m |
| `Spell burst` | spell side button | Palm thrust with the free hand, sword pulled back. Works on its own. | 0.20 | 0.40 | cone in front, 6 m |
| `Spell finisher` | spell button right after a light hit | Bigger two-handed-feel palm blast that ends the chain (spell inside a combo). Big step in, sword hand flung back. | 0.24 | 0.45 | cone in front, 6.5 m |
| `Spell then dash` | LMB right after Spell burst | Push off the blast into a fast dash cut, 2.5 m. | 0.14 | 0.35 | one, 2.6 m |

Shield poses (the code holds block while RMB is down):

| Combo name | Button | What it looks like | Hit at | Recover | Hits |
| --- | --- | --- | --- | --- | --- |
| `Shield block` | hold RMB | Shield up in front of the chest, sword back at the hip, knees bent, slight lean in. | | | |
| `Shield parry` | RMB at the right moment | Sharp shield snap outward, 0.1 s, then back to block. | 0.06 | 0.18 | |

## Rules for poses
- Light chain beats must start roughly where the previous one ended (light 1 ends
  on the left, light 2 starts on the left). Play the chain with LMB in the game
  to check it flows.
- Pauses and recover times: Nick wants it fast. Don't add wind-up time to make a
  pose read; make the pose stronger instead.
- Spins end facing forward (the studio does this), travel is kept.
- Check every move from the side and from behind (free camera) before the PR.

## Done when
1. Every move above looks right in the game on button press, at full speed.
2. Clipping checks pass on the poses you touched.
3. PR has a short video or contact sheet of each move from two angles.
4. You tell Nick in plain words which buttons to try.

## What Claude already checked (C4b), so you know where the rough edges are
- Every move above has a rough pose set in `combos.json`, checked frame by
  frame with `tests/network/sword_capture.tscn` (two angles per beat; frames to
  `HV_SWORD_SHOTS`, default `/tmp/sword`). Use it for your proof sheet too.
- Known rough spots: the shield sits edge-on in `Shield parry` (it should face
  the foe; you may change `feel.json` `tools.shield.turn` too); the spells push
  with the shield hand, which reads as a shield blast (fine, or make it a palm
  in front of the shield); light 4 and the leap spin, but the sword arm could
  sweep wider.
- `tests/test_sword_play.gd` drives the real player with the real buttons. Keep
  it green.
