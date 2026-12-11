# W1: Whisperwood foes, first two (Thornling and Mossback)

You're working on Hazelett Village (Godot 4.6.1, GL Compatibility, host-authoritative co-op for up to 8 players). Read AGENTS.md first, then `docs/milestones/C5-wild-critters.md` (your critter system), `docs/milestones/C1-feel-lab.md` (the F7 feel lab) and `docs/milestones/A22-lanterns-and-variants.md` (enemy look variants).

Don't change the version number (AGENTS.md, "Versions").

## Why

Whisperwood is the first real run. Nick's combat target is **Stellar Blade**: readable enemy wind-ups, a parry that matters, a perfect dodge that opens a counter, fast fights. Claude is building the player side (C2 chop/mine feel, then C4 sword, shield, parry, lock-on). You build the first two real enemies so C4 has something to fight. The Whisperwood map itself comes later: for now they only appear through testing tools, **never** in the home valley (Nick's rule: beasts never attack the village).

## The foes

| Foe | Feel | Health | Attacks |
| --- | --- | --- | --- |
| Thornling | Small, quick, comes in groups of 2 to 4. Darts in, strikes, hops back. | 35 | **Lunge scratch** (light, parryable). **Thorn spin** every so often (heavy, can't be parried, dodge it). |
| Mossback | Big, slow, tanky. Plants its feet and swings. | 140 | **Arm swipe** (light, parryable). **Ground slam** (heavy, can't be parried, small area hit around it). |

Looks: pick a variant from `game/art/meshy/creatures/variants.json`, chosen from the foe's id so every player sees the same one (thornling or thornling_dry, mossback or mossback_bare).

## Rules (Nick, don't change)

- **Telegraphs in two colors** (Stellar Blade style). During a wind-up the foe glows: **gold** means parryable (block at the right moment), **red** means you must dodge. Use an emission or rim glow on the model that ramps up through the wind-up and flashes at the moment of the hit. Colors go in `critters.json`.
- **At most 2 attackers per player** (your attack tokens; `critters.max_attackers` in feel.json).
- **No damage numbers.** Health bar after a hit only, like C5.
- **Defeat is dramatic, not comedy.**
- Every number in `critters.json` (or feel.json). Add the timing numbers Nick will want to tune (wind-up length, recovery, lunge distance, slam radius) as rows in the feel lab's `SECTIONS` too, under a new "Whisperwood foes" heading (see the rules in C1-feel-lab.md).

## What to build

1. **Two new species** in your critter system, `hostile` by default (they chase any player within their sight range), in groups `critter` and `hostile`. Reuse the C5 brain, tokens, networking and `damage_critter`.
2. **Attack descriptors.** Each attack has: `kind` (light/heavy, for the player's hit reaction), `parry` (true/false), wind-up seconds, active window seconds, reach or radius, damage, recovery seconds. Put them in `critters.json`. The host sends the current attack and its phase (windup/active/recover) to clients so the glow and animation line up.
3. **A parry hook for C4.** Host-side `parry_window(critter_id) -> bool` (true while a parryable attack is in its active window) and `stagger_critter(critter_id, seconds)` (interrupts the attack, plays the Hit clip, opens it up). Claude's C4 calls these. Don't build the player's parry or block yourself.
4. **Thornling group behavior.** Thornlings that don't hold a token circle at 3 to 4 m and feint (short hop in and back), so a group feels alive, not queued.
5. **Mossback slam.** Area hit around it at the end of the slam: every player in the radius not in a dodge safe window takes it.
6. **Animations.** Claude is making the clips: `Idle`, `Walk`, `Run`, `Attack`, `AttackHeavy`, `Hit`, `Die` on the existing models. Use them if present, fall back quietly (the models have `Walking` today). Until then, sell the wind-up with the glow plus a small lean/scale pop, and the hit with a quick lunge of the body.
7. **Testing tools.** F11 currently spawns a home boar. Make it cycle: boar, thornling group (3), mossback. Show the name of what spawned in the corner for 2 s.
8. **Event log.** `critter_hit` / `critter_killed` already exist; add `foe_attack` (foe, attack, target, hit or dodged) so the chronicle can tell stories later. Keep it cheap: one row per attack, not per tick.

## Testing

- GUT tests:
  - a thornling chases a player in sight range and attacks only with a token;
  - non-token thornlings circle and don't attack;
  - a parryable attack reports `parry_window` true only during its active window;
  - `stagger_critter` cancels the attack (no damage lands);
  - the mossback slam hits every player in its radius except one in a dodge safe window;
  - a red (unparryable) attack never reports a parry window;
  - foes never spawn in the home valley by themselves.
- 4-player network case: two players fight a thornling group, every client sees the same states and glow phases.
- The internet shim and 8-player checks must still pass.
- Screenshots: a thornling group circling a player, a gold wind-up, a red wind-up, a mossback slam.
- Write `docs/milestones/W1-whisperwood-foes.md`: what changed, the attack data format, `parry_window` / `stagger_critter`, and the rules above.
- When the PR is green, tell Nick in plain words: press F11 three times to get each foe, and that the parry itself comes with Claude's sword (C4).
