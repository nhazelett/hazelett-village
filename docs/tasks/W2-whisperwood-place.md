# W2: Whisperwood, the place

You're working on Hazelett Village (Godot 4.6.1, GL Compatibility, host-authoritative co-op for up to 8 players). Read AGENTS.md first, then `docs/milestones/W1-whisperwood-foes.md` (your foes), `docs/milestones/C5-wild-critters.md` (critter zones and spawning), `docs/milestones/C3-health-stamina-respawn.md` (respawn, `areas.json` entrances) and `game/world/data/wilds.json` (the map layer).

Don't change the version number (AGENTS.md, "Versions").

## Why

Thornlings and Mossbacks exist but only through F11. Whisperwood is the first real run: a darker, older forest at the edge of the valley where the foes live. Nick wants to walk out of the cozy valley, feel the mood change, fight, and walk home. Claude is building the player's sword, shield, parry and lock-on (C4) at the same time, so leave the player's combat code alone.

## Rules (Nick, don't change)

- **Beasts never attack the village.** Hostile foes spawn only inside Whisperwood and never follow a player more than a short leash past its entrance (put the leash in metres in `critters.json`).
- **Respawn is at the Hearth.** If the host turned on "lose items", the dropped bag waits **outside the area entrance** where you died (C3 already reads `entrance` from `areas.json`; Whisperwood must have a real one).
- **Max 2 attackers per player** (already `critters.max_attackers` in feel.json).
- Original assets only, credited in `art/CREDITS.md`. Reuse what exists (Meshy spruces, rocks, `variants.json` foes) before adding new art.
- Grounded, slightly serious, inviting. Darker and older, not horror.

## What to build

1. **The area.** One Whisperwood region at the valley's edge, at least 150 m from the Hearth, about 120 x 120 m, reached by a visible path from the valley. Add it to `areas.json` (bounds + entrance) and give it a sector name. Keep it out of every homestead lot and reserved village land.
2. **The entrance.** A clear threshold players can read from a distance: two big old trees or standing stones leaning together, a hanging lantern or marker, and a small wooden sign "Whisperwood". Put the `entrance` point just outside it on the valley side.
3. **The mood change.** Inside the bounds: denser, taller, darker trees (reuse the pine batches with bigger scales and a darker tint), moss rocks, low ground mist, fog closer in, and a slightly cooler light. Blend over about 10 m at the edge so it never pops. Everything is data (`areas.json` or a new `whisperwood.json`), not hard-coded numbers.
4. **Natural spawns inside only.** Thornling packs (2 to 4), the odd Mossback, and aggressive Whisperwood boars, from spawn spots in data. Respawn timers in data. Keep total foes small enough for 8 players on modest PCs. F11 testing spawns still work anywhere.
5. **Leash and reset.** A foe that chases a player out past the leash gives up, walks back and heals. When no player has been inside for a while, foes there reset to full.
6. **Music hook.** Entering Whisperwood calls the music system with the tag `Run - Whisperwood Explore` (see `docs/music.md`). If the track isn't in the game yet, log it and carry on.
7. **Event log.** `area_entered` / `area_left` (player, area). One row each time a player crosses, not per tick.

## Testing

- GUT tests:
  - Whisperwood bounds and entrance load and sit at least 150 m from the Hearth;
  - natural foe spawns only ever land inside Whisperwood bounds;
  - a foe chasing a player past the leash gives up and walks back;
  - foes reset after the area has been empty for the configured time;
  - a player who goes down inside gets their dropped bag at the Whisperwood entrance when "lose items" is on;
  - enter and leave each write exactly one event.
- 4-player network case: two players walk in, fight a pack, one walks out; every copy sees the same foes and the leash return.
- The internet shim and 8-player checks must still pass.
- Screenshots: the entrance from the valley path, the inside mood, a pack in the mist.
- Write `docs/milestones/W2-whisperwood-place.md`: where it is, the data files, the leash and reset rules.
- When the PR is green, tell Nick in plain words where Whisperwood is (which direction from the Hearth and roughly how far) and what to expect inside.
