# C3 · Health, stamina, and getting back up

Version 0.6.1 adds player vitals. It uses the C1 movement and action APIs. A23 owns the Hearth visuals. C3 adds no enemies or attacks.

## Playtest

Open Settings and unlock Testing, or launch the game with `-- --dev`. Press F9 to take a 25-point test hit. Every third press requests a heavy hit. The host can use **Can't be defeated** to keep their own health at one or higher. Turn it off to test going down. Guests can test F9 on themselves in a world whose host has enabled Testing.

While down, move the camera and hold R for 1.5 seconds to stand at your respawn point with full health and stamina. A standing friend can hold E beside you for two seconds to help you stand with half health. Neither choice has a time limit. Solo players see the respawn prompt. Health and stamina show as thin bars without numbers, and stamina briefly flashes when a move costs more than you have.

## Tuning and rules

All new gameplay values live in `game/world/data/feel.json` through `Feel.get_value`. Health and stamina start at 100. Stamina refills at 30 per second after 0.8 seconds of rest. Sidesteps cost 10, rolls 18, chop and mine swings 3, light attacks 5, heavy attacks 12, and a blocked hit 6. Walking and sprinting are free. `sprint_per_second` is zero for C3.

Damage respects the C1 dodge safe window. Heavy hits stop gathering and dodge motion. Flinch, fall and get-up clips play on every copy when that clip exists in the movement library. While the library lacks a fall clip, players see a static downed pose. Downed movement packets are ignored by the host and do not count as corrections.

The default is to keep carried items. The active host can enable **Drop collected items when defeated** in Settings. Materials, food, furs and loose pickups can drop. Tools, weapons, armor, unique items and maker-tagged items stay with the player. The shared stockpile always stays shared. With drops enabled, loose sticks and stones are carried to exercise the feature. Chopping and mining still contribute to the stockpile. The owner's E interaction recovers the contents of a satchel. Satchels inside the test area in `game/world/data/areas.json` appear at its entrance, while satchels elsewhere appear at the fall site.

## Gameplay API

- `NetTransport.apply_hit(target_peer, amount, source_id, kind) -> bool` is host-only. `kind` is `"light"` or `"heavy"`. Call it after the attack system decides that a hit landed.
- `NetTransport.can_spend_stamina(peer, action)` and `NetTransport.spend_stamina(peer, action)` validate and spend on the host. Combat callers can use `"light_attack"`, `"heavy_attack"`, and `"blocked_hit"` when those systems arrive. `Combat.predict` issues a ticket for the existing dodge and gather request paths, and authoritative acknowledgements reconcile pending spends.
- `player.start_dodge(heading, roll) -> bool` starts a dodge only after a local spend predicts success or the host authorizes it. `player.is_dodge_safe()` uses the authoritative window on the host.
- `player.respawn_at` mirrors the server-owned respawn field. Future spawn markers can set it with the host-only `NetTransport.set_respawn_at(peer, position)`.
- `NetTransport.combat.add_collected(peer, item)` takes a host-authored record with string `id`, string `kind` and positive integer `count`. Use `unique` or `maker` to protect special items.
- `NetTransport.combat.vitals_changed(peer)`, `stamina_denied` and `satchels_changed` drive presentation. No hit or defeat information is accepted from guests. Guest requests identify the actor by the actual sender.

World schema 14 stores vitals, respawn points, carried items, satchels and the drop setting. It supplies defaults to older saves. The event log keeps its version and adds `player_hit` (per-target throttled), `player_downed`, `player_helped_up` (helper as actor, downed player as target), `player_respawned` and `satchel_recovered`.

`tests/test_combat.gd` exercises the rules and the save round trip. The family check exercises remote defeat, help-up, respawn, and owner satchels after restart. Run `tools/capture_combat.py` with two disposable local game copies to capture the real HUD and prompts.
