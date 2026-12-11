# World layers and sectors

The origin of Hazelett Village is the campfire. Sector 1, **Campfire Clearing**, spans `[-16, 16)` metres on both X and Z. The HUD shows the sector under the local player. North is negative Z. Walking just north of Z = −16 takes you to Pinehollow.

## How a world opens

| Order | Source | Contents |
| --- | --- | --- |
| 1 | `game/world/data/sectors.json` and `clearing.json` | The fixed grid and the original placed objects for this build. |
| 2 | `game/world/data/drops/*.json` | The host's authored additions, changes and removals. Files run in case-sensitive filename order, then in array order. Use zero-padded prefixes such as `010-` and `020-`. |
| 3 | `user://worlds/hazelett/world.json` → `object_changes` | The player's edits by stable ID. The host keeps character records separately in `players`. |
| 3 | Same save → `gathering` | Shared wood and stone, the village play clock, and sparse harvest state keyed by placement ID. |

The shipped drops folder includes the critter loot tables, whose placement operations list is empty. The host validates the layers before opening the world. A malformed placement, unknown sector, duplicate addition or edit to a missing ID in a drop stops loading and identifies the problem. A joining guest uses the base data in the same game build and receives the host's ordered drop operations and sparse player layer in its reliable registration reply. Later edits arrive as host events on that same channel.

## Sector and placement data

Each sector row has a unique positive `number`, a display `name`, and a unique integer `cell` in `[x,z]` order. Each cell is 32 m wide. Find its coordinates with `floor((x + 16) / 32)` and `floor((z + 16) / 32)`. Y has no effect. A point beyond the named grid has no sector. The grid covers the playable ground and the outer trees.

Each base placement has a permanent `id`, a `kind` and a three-number world-space `pos` in metres, in X, Y, Z order. IDs use up to 80 lowercase ASCII letters, digits, hyphens or underscores. Keep an ID when moving an object or changing its appearance. Save files, collision hits and events all use that ID. Sector membership comes from the resolved position, including after a move.

| Field | Values |
| --- | --- |
| `kind` | `pine`, `boulder`, `campfire`, `crate`, `fallen_stick` or `loose_stone` |
| `pos` | `[x,y,z]` at the object's base |
| `yaw` | Rotation about Y in radians. Default 0. |
| `scale` | Positive uniform scale. Default 1. |
| `variant` | Pine silhouette 0, 1 or 2. Default 0. |

Grass, path gravel, hills and the stones in the fire ring are scenery. The complete campfire has one ID. Pines and boulders retain individual IDs and collision shapes while sharing mesh batches.

## Example DM drop

Save the following as `game/world/data/drops/010-trail-marker.json` before building. It places a crate, removes one pine and moves a boulder. Use unique IDs for new objects and keep filenames unchanged once a world depends on their order.

```json
{
  "format": 1,
  "ops": [
    {"op": "add", "id": "trail-crate", "fields": {"kind": "crate", "pos": [2, 0, -2]}},
    {"op": "remove", "id": "pine-001"},
    {"op": "change", "id": "stone-01", "fields": {"pos": [1, 0, -1], "yaw": 0.5}}
  ]
}
```

`add` requires an unused ID and a complete placement. `change` overlays only the supplied fields onto an existing placement. `remove` takes an existing ID and no fields. Drops address stable IDs directly even when an earlier drop moved the object to another sector.

## Saved changes and replay

Construction data declares socket pieces as `structural`. Furniture defaults to `grounded` and lists its load-bearing contact points in `feet`, in local X/Z metres. A `hanging` fixture uses the wall or beam attachment at its origin. The collision boxes must describe the visible piece. Both preview and host reject missing geometry or an unsupported footprint.

Save schema 7 records the surface normal (`up`) and supporting object IDs (`supports`) for freely placed items. Ground uses no object ID. The host reconstructs the contact before charging the shared stockpile. Its `piece_placed` row carries the final position and rotation to every peer and into the player layer. When an older fence or lantern can be matched to a surface on load, the host records the adjusted placement with `object_changed` and preserves its ID and purchase price.

Save schema 6 stores wood construction in the player object layer. Each placed piece has a permanent ID, a piece type, a position, a quarter-turn orientation, a zero-based floor level, a builder ID, its original paid price and a door state. Removing a support leaves the other records intact. A pickup restores the saved price even if a later version changes the cost table. Older worlds keep their existing stockpiles, gathering timers, objects and characters. Village dimensions, town reservations and construction prices live in `game/world/data/building.json`.

Save schema 5 extends harvest sites to loose items. Each authored stick or stone has its own permanent ID and stores a play-time respawn deadline when collected. The host setting `gathering/pickup_respawn_seconds` defaults to 600 seconds. A version 4 world keeps its existing deadlines, stockpile and character records.

Save schema 4 adds `gathering`. A v0.2.4 world keeps its placement edits and characters and starts with an empty stockpile. Each damaged site records its kind and accumulated damage. A depleted site records its kind and the village play time when it will regrow. The host advances this clock while the world is open. The default delay is 1,200 seconds and can be changed in the project's `gathering/regrow_seconds` setting for future harvests. Regrowth clears the site's harvest entry and preserves the stockpile. Joining players receive the current gathering layer alongside the placement edits.

Save schema 3 adds `object_changes`. A v2 world upgrades with an empty object layer and retains all character records. The existing atomic save path keeps the previous good file as a backup. A save after removing one pine contains this layer:

```json
{"object_changes":{"pine-001":{"op":"remove"}}}
```

Player additions store their complete placement. Changes to authored objects store only fields that differ from the resolved base plus drops. Reverting the last difference clears that ID's edit. Adding and then removing a new object also clears its edit. If later content retires an authored ID, its saved change or removal stays dormant. A player addition takes precedence if a later drop uses its ID.

Gameplay calls the host's `NetTransport.change_world_object(actor, id, edit)` after validating the action. The host prepares a single UTC-timestamped row, flushes it to `events.jsonl`, applies it to the registry and delivers the same row to connected guests. A rejected edit produces no event. `target` is the permanent ID, `pos` and `details.sector` identify the location, and `details.object` holds the resolved placement after the edit or an empty object for a removal. An observer can apply these rows in file order to the same starting world. A late join or restart reconstructs the current world directly from its layers. [Event log contract](event-log.md)

## First evening saves

World schema 8 contains the version 4 `missions` layer. Worlds written by v0.3.3 used outer schema 7. On upgrade, existing placements, stockpiles and player poses carry forward. Both v3 and v7 worlds begin Bramble's chain at its introduction. Existing cabin pieces also count toward its live enclosure and roof checklist.

The layer records accepted goals, eligible cabin parts, the garden and spawn positions, illuminated markers, family item entitlements, personal completions, the first wood donor, the last lamplighter, and the wagon and music unlocks. Music uses the host's saved village play clock. A restored wagon is parked with the Mayor asleep.

World schema 9 retires the mission-three patch and its reserved footprint. An active garden request resumes by checking the saved building layer for a raised bed and a gated enclosure. Completed story stages, rewards, stockpiles and player pieces carry over. Flat roofs, beds and fence joints use the ordinary stable piece IDs and paid receipts. Road hook posts use the six persistent road locations, including locations moved to clear older builds.
