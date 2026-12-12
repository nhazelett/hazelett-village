# A28 Hammer moves: make them look heavy and great (Astra)

Claude imported Nick's 12 Meshy hammers and wired the hammer to the buttons
(C4c, PR #116, `docs/milestones/C4c-hammers.md`). Each hammer move plays a
hand-keyed two-hand swing from `game/world/data/feel.json` (`swings.hammer_*`,
the same system as the axe and pickaxe: key poses + arm IK, planted feet).
The poses are a rough first pass. Your job: make every hammer move look
HEAVY, powerful and readable, on all six P1 lineup bodies. One QA pass from
Claude, then merge (AGENTS.md).

## The feel we want (Nick)
- **Big, two-handed, slower than the sword, hits harder.** You should feel the
  weight: a real wind-up, the head dragging the body through, a hard stop or
  a ground impact.
- **Hits groups and stuns.** The arcs are wide (sweep 170°, slam all round);
  the pose should show it (wide sweep, full-body slam).
- Same style bar as the axe (lumberjack photos): very wide stance, deep knees,
  hips lead, chest lags, back leg drives. Exaggerated, athletic, not comedy.
- Both hands on the haft the whole time. Hammer head never through the body
  or the floor (the slam's head should stop ON the ground).

## Moves (names are wired in moveset.json; keep them)
| Swing key | Move | Button | Hit at (s) | Length (s) |
| --- | --- | --- | --- | --- |
| `hammer_sweep` | Hammer sweep, also Hammer charge swing | LMB 1 / sprint+LMB | .56 | 1.05 |
| `hammer_backhand` | Hammer backhand | LMB 2 | .52 | 1.0 |
| `hammer_overhead` | Hammer overhead (stuns) | LMB 3 | .62 | 1.15 |
| `hammer_slam` | Ground slam (hold LMB) and leaping slam (sprint + hold) | hold LMB | .92 | 1.5 |
| `hammer_uppercut` | Uppercut after a parry or perfect dodge | LMB after parry | .42 | .95 |
| `hammer_brace` | Brace / parry pose (held) | RMB | - | held |

If a move needs different timing, change `seconds`/`hits` in moveset.json and
the swing keys together, and say why in the PR. The leaping slam may want its
own swing key (a jump): add `hammer_leap` and point the move at it.

## Proof for the QA pass
- Front + side reel of every move on the six lineup bodies (like A26).
- `tests/test_hammer_play.gd` still passes; add clipping checks for the
  hammer head vs body and floor.
- `tests/network/hammer_capture.tscn` stills (HV_HAMMER_SHOTS).
