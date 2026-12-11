# W1 · Whisperwood foes

Unlock Testing in Settings and head beyond the homesteads. Press **F11** in a clear spot for a home boar, again for three Thornlings, and a third time for a Mossback. The corner notice names what appeared. **F10** hits the nearest critter within reach. The practice spawns disappear when you reload. Ordinary wildlife, player health, and the event log still save normally.

Thornlings have 35 health. They close in quickly, scratch in a lunge, and hop back. Every third attack is a heavy spin. When both attack slots for a player are occupied, other Thornlings circle roughly 3–4 m away and feint. Mossbacks have 140 health. They plant themselves for an arm swipe or a ground slam. The slam tests every player in its radius against the existing dodge safe window.

A **gold** glow marks a parryable attack. A **red** glow marks an attack to dodge. The glow builds during wind-up and flashes at contact. Health bars briefly appear after damage. Models use the variant chosen from the foe's ID, so every player sees the same appearance. When an attack clip is unavailable, the foe uses a small lean and a body lunge. These two species only enter the valley through Testing and cannot pursue players into the village or protected plots.

## Attack data

Each species in `game/world/data/critters.json` lists its light and heavy attack IDs. Each entry in `attacks` has a `kind` (`light` or `heavy`), a `parry` flag, `windup`, `active` and `recovery` in seconds, an `impact` fraction of the active window, `damage`, and either a `reach` or `radius` in metres. Lunges can also list a `lunge` distance. Model tint and motion amplitude live under `foes.tell`. The **Whisperwood foes** section of F7 exposes wind-up, recovery, Thornling lunge distance, and Mossback slam radius. The existing `critters.max_attackers` setting defaults to two per player.

The host reserves a token before wind-up, decides contact and damage, and releases the token at recovery or interruption. Guests get reliable attack and phase changes (`windup`, `active`, `recover`) and interpolated poses. `foe_attack` writes one event per attack with the foe ID as actor, its intended target, the attack ID and kind, the result, and per-player outcomes for an area attack.

## C4 integration

- `NetTransport.parry_window(critter_id) -> bool` queries the host clock. It reports true only during a live gold attack's active window.
- `NetTransport.stagger_critter(critter_id, seconds) -> bool` interrupts the foe, releases its token and plays `Hit`. It prevents contact if the attack has yet to land.
- C4 supplies the player's sword, shield and parry input. W1 supplies the enemy timing and interrupt hooks.

## Checks

`tests/test_critters.gd` covers token ownership, pursuit, circling, gold and red windows, host stagger cancellation, dodge safety for a multi-target slam, and the authored spawn exclusion. `tools/verify_whisperwood.py` runs the F11 cycle and a fight in four game copies, compares variants and attack phases, and checks health and attack history through a host restart.

The [capture scene](../../tests/network/whisperwood_capture.tscn) stages four views in the game renderer. [Circling group](../../screens/w1/thornling-circle.jpg) · [Gold wind-up](../../screens/w1/gold-windup.jpg) · [Red wind-up](../../screens/w1/red-windup.jpg) · [Mossback slam](../../screens/w1/mossback-slam.jpg) · [Verification logs](../../screens/w1/verification.zip)
