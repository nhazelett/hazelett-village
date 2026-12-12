# C4c Hammers (Claude, 2026-12-12)

Nick: "Hammers are big ol' 2 handed weapons, and their perk is that they can
hit multiple enemies at once, and can also stun. They hit harder, but are
slower." Nick made 12 tiers in Meshy (starter, 5, 10, 15, 20, 25, 35, 45, 50,
75, 100, 150).

- **Keys:** 1 = sword and shield, 2 = hammer (between moves). Same buttons as
  the sword: click chains Sweep, Backhand, Overhead; hold = Ground slam;
  sprint + click = Charge swing; sprint + hold = Leaping slam; click right
  after a parry or perfect dodge = Uppercut. RMB braces the haft (block and
  parry work as with the shield). Spell button unchanged.
- **Rules:** `game/world/data/moveset.json` `weapons.hammer` (lights, slots)
  and the `Hammer ...` moves. New move fields: `weapon`, `swing` (feel.json
  swings key), `seconds`, `hits` (hit moments), `stun` (seconds the foe is
  staggered), `lunge` (metres carried forward before the hit), `targets`.
- **Targets (Nick's C-plan rule "most moves single-target, some sweep"):**
  sword cuts now hit only the nearest foe they reach (`targets: 1`); light 4,
  heavy, spinning leap, spells and every hammer move hit everyone in the arc.
  Host: `combat_session._strike` (limit + `stagger_critter` for stun).
- **Looks:** hammer moves are two-handed keyed swings (`two_hand_swing.gd`,
  feel.json `swings.hammer_*`, all with `"tool": "hammer"`), the same system as
  the axe and pickaxe: planted wide stance, both hands on the haft, hips lead.
  Feet stay planted except Charge and Leap (`lunge`). Astra owns making these
  look great (same split as A26 for the sword).
- **Tiers:** `game/world/data/hammers.json` (+ `art/meshy/weapons/hammer_lN.glb`).
  The game uses the starter; tiers, drops and smithing come later.
- **Checks:** `tests/test_hammer_play.gd`; stills
  `tests/network/hammer_capture.tscn` (HV_HAMMER_SHOTS, HV_HAMMER_TIERS=1,
  HV_SWORD_BODY for lineup bodies). Sheets: `screens/hammer-swings.jpg`,
  `screens/hammer-tiers.jpg`.
