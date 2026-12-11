# C2: chopping and mining feel (Claude)

Nick's first playtest of the combat track: if a swing at a tree feels good, the
sword (C4) starts from the same parts (wind-up, the hit, freeze, shake, sound,
stamina).

## What changed

- **The body swings the tool.** When the host logs a `gather_hit`,
  `tree_felled` or `rock_mined`, every client finds the swinger
  (`World/Players/<stable_id>`) and calls `player.play_gather(tool, target)`:
  it turns to face the target, plays `Feel.clip("chop")` / `Feel.clip("mine")`
  and puts the tool in the right hand (`settler_visual.hold_tool`, a
  BoneAttachment3D on `RightHand`). It returns the seconds until the tool
  lands. With no body (tests, far players) the old floating swing plays.
- **Everything waits for the hit.** `placed_objects._land` runs at contact: the
  recorded hit sound, wood chips or stone bits with a puff of dust, the
  tree/rock update, and for the swinger only a hit-stop
  (`settler_visual.hit_stop`) and camera shake (`orbit_camera.shake`).
- **Trees fall like trees.** A slow creak, faster fall, thud, small bounce,
  dust where it lands, a rest on the ground, then it sinks away.
- **Recorded sounds.** `game/audio/sfx/gather/<key>_N.wav` (chop, mine,
  tree_fall, rock_break, swing); several files for one key take turns.
  Missing files fall back to the old made-up sounds. Nick picked them (Suno).
- **Stone axe and pickaxe** models in `game/art/meshy/tools/`, laid in the hand
  by `feel.json` `tools.<tool>` (`length`, `head` side, `grip` fraction from
  the handle end, `turn` degrees).
- **Swing rate** is `feel.json gather.repeat_seconds` (host cooldown; was
  0.65 s, now 1.0 s to match the animation). `Gather.SWING_MS` equals the
  shipped value.
- New clips: `move/ChopSide`, `move/MineDown` (Meshy text_to_motion, prompts
  below). The feel lab's Moves page can swap in `Chop` or `HammerSwing`.

## Feel lab (F7) rows

Chopping and mining: time between swings, chop/mine animation length, skip
the start, where the tool lands (clip seconds), freeze on hit, camera shake,
chips per hit, tree fall time, how long the fallen tree stays.

## Rules (Nick)

- Keep auto-tool (E/LMB, no switching); 3-5 swings per tree.
- Higher levels give more or better loot, never fewer swings.
- Sounds are top priority. Later: winter hits drop snow, autumn hits drop
  leaves (needs fall-colored trees).

## Motion prompts

- Chop: "A woodcutter stands sideways to a tree, holding an axe with both
  hands, pulls it back over the right shoulder and swings it hard horizontally
  at waist height into the trunk..." (2.5 s)
- Mine: "A miner holds a pickaxe with both hands, raises it high above the
  head and swings it down hard in front onto a rock at knee height..." (2.5 s)

## Tests and clips

- `tests/test_gather_feel.gd`.
- `tests/network/gather_capture.tscn` (tool and swing on a plain yard),
  `tests/network/chop_capture.tscn` (real game, fells a pine and works a
  boulder; record `--write-movie <dir>/chop.avi --fixed-fps 30` for sound),
  `tests/network/clip_sheet.tscn -- <clip> <dir> <frames>` (frame sheet).

## Round 2 (Nick's first playtest, 2026-12-11)

- Nick: axe swings sideways from the waist with BOTH hands and stops dead in
  the trunk; pickaxe is two-handed, up over the head and straight down.
- `game/world/two_hand_swing.gd` (a SkeletonModifier3D on the player rig):
  the tool follows key poses in `feel.json swings.<tool>` (waist twist/bend,
  lower-hand grip, handle direction; ease per key: inout/in/out/hold); both
  arms reach the handle with a two-bone solve and the fingers close. feel.json
  `clips.chop/mine = "two_hand"` picks it; the old clips stay in the feel lab.
- The swing holds in the trunk ("hold" key) and the hit-stop freezes it too.
- The local player steps to `gather.chop_stand` / `mine_stand` (plus the
  trunk/rock radius) so the tool really lands on it.
- Fixed: an aimed-at boulder drew at the wrong size (dropped its scale), so
  the first hit looked like it grew.
- Frame checks: `tests/network/swing_sheet.tscn -- <stone_axe|stone_pick> <camera angle>`.
