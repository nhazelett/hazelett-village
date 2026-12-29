# World event log v1

The host appends one UTF-8 JSON object followed by a newline to `user://worlds/hazelett/events.jsonl` and flushes it immediately. The same file continues across restarts and save recovery. File order is event order. Multiple events can share a timestamp.

| Field | Type | Meaning |
| --- | --- | --- |
| `v` | integer | Event format version, currently 1. Independent of the save schema. |
| `ts` | string | UTC time in ISO 8601 form, for example `2026-12-08T22:00:00Z`. |
| `game_day` | integer | In-world day. M1 writes 0. |
| `actor` | string | Local player ID such as `local-3`, the exact decimal SteamID64 string online, or `world` for world events. Older online entries retain their original `online-slot-N` actor. |
| `verb` | string | One of the actions below. |
| `target` | string | World name for session events, or the stable object ID for placement events. |
| `pos` | array or null | Position in metres in Godot x, y, z order. Player events use the body centre. Object events use the placement position (the previous position on removal). World lifecycle events use null. |
| `details` | object | Additional fields for the verb. May be empty. |

| Verb | When written | Details |
| --- | --- | --- |
| `world_created` | A new world starts, including after both saves fail recovery. | Empty object. |
| `world_loaded` | The host accepts a supported saved world. | `source` is `world.json` or `world.json.bak`. `bytes` is the size of that file. |
| `player_joined` | The host spawns a player, including its own character. | Current `name` and numbered `slot`. |
| `player_left` | A character leaves or the host closes the world. | Current `name` and `slot`. Position is the host's last accepted pose. |
| `playtest_report_saved` | An Unreal player saved an F8 note locally. One receipt on the host per completed save during play. | Standard player identity, look and area only. Screenshot, priority, folder, note and logs stay local. |
| `world_saved` | The host successfully publishes a snapshot. | `bytes` is its size. `reason` is `created`, `migration`, `autosave`, `host_quit`, or `shutdown`. |
| `object_added` | Host places an object. | `sector` number and resolved placement in `object`. |
| `object_changed` | Host changes a placement. | Destination sector and complete resulting placement. |
| `object_removed` | Host removes a placement. | Previous sector and an empty `object`. |
| `piece_placed` | A player builds a piece. | `piece`, `pattern` (Unreal), sector (only for a village fence in Unreal), complete `object` including builder ID and original `paid` price, and resulting shared `stockpile`. |
| `piece_removed` | A player picks up a built piece. | `piece`, previous sector and position, empty `object`, original `paid` refund and resulting `stockpile`. |
| `gate_opened`, `gate_closed` | A player operates a gate. | `piece`, sector and resulting gate object including its `open` state. |
| `door_opened`, `door_closed` | A player operates a door. | `piece`, sector and complete resulting door object with its new `open` state. |
| `gather_hit` | An axe or pick damages a standing resource. | `tool`, `strength`, accepted `actor_pos`, and resulting `site` with cumulative damage. |
| `tree_felled` | The final axe hit fells a tree and deposits wood. | Hit fields plus `material: "wood"`, `amount` awarded, resulting wood `total`, and `site.regrow_at`. |
| `rock_mined` | The final pick hit breaks a boulder and deposits stone. | Same fields as a felled tree, with `material: "stone"` and the resulting stone total. |
| `item_picked_up` | A player picks up a loose stone or fallen stick. | Stable item ID in `target`, ground position in `pos`, sector, accepted actor position, village play time, material, amount 1, new material total and the site’s play-time respawn deadline. |
| `resource_regrown` | The host restores a depleted resource. | `actor` is `world`. `kind` identifies the returning resource and the empty `site` clears its saved harvest state. |

Every gathering row names the stable object ID in `target`, its base position in `pos`, and its sector number in `details.sector`. The host supplies both the UTC timestamp and `details.play_seconds`, the elapsed time in this village. A finishing swing writes one completion row, which drives the fall or break, sound, material pop, and stockpile display on every peer. The pop travels toward the recorded actor position. Replaying the row sets the saved material total directly.

New rows include milliseconds in their UTC timestamps. Existing second-resolution rows remain valid. Placement events are delivered to guests exactly as logged. [World layer format](world-layers.md)

```json
{"v":1,"ts":"2026-12-08T22:00:00Z","game_day":0,"actor":"local-3","verb":"player_joined","target":"hazelett","pos":[2.5,0.94,-3.0],"details":{"name":"Player 3","slot":3}}
```

Readers should tolerate additional detail fields and skip unfamiliar verbs. A change to an existing field's type or meaning requires a new format version. Failed saves and refused loads appear in the host's instance log.

## Unreal skills

| Verb (v1) | Actor and target | Details |
| --- | --- | --- |
| `unlock_earned` | Camper who crossed a threshold and stable unlock ID | The new integer `level` and `skill` ID. Queues this camper's next visit with the teacher. |
| `unlock_mentioned` | Visiting camper and teacher ID | The `unlock` ID just discussed. The host removes that one pending line. |
| `villager_spoken` | Visiting camper and completed lesson ID | The player talked to the `giver` again. This opens a local conversation and awards no further progress. |
| `joined_village` | Visiting camper and `village` | The host accepted the visitor. Includes `name` and personal `revision`. The legacy `stake` flag is always false since story format 3. |
| `profile_carried` | Visiting camper and `village` | The host loaded a character or returned it on departure. Includes `name`, personal `revision`, `direction` (`in` or `out`) and `source` (`home` or `host`). |
| `record_set` | Last worker on a tree or rock, targeting `trees_felled` or `rocks_mined` | New `personal` count and `family_total`. Boolean `family_best` is true only when this camper raised the family best. |
| `skill_level_up` | Camper who earned the level and stable skill ID | `level` is the new level. One event per level crossed, at the camper's position in the current area. Rejoining and reloading never replay it. Ordinary XP gains have no event. |

## Mining and the forge (v1)

| Verb | Target | Details |
| --- | --- | --- |
| `iron_mined` | Outcrop rock ID | Extra iron `amount` and shared `total`. The ordinary rock event still records stone. |
| `geode_found` | Rock ID | The finder's new personal count in `geodes`. |
| `soot_petted` | Current step or village | The stone where Soot sat when the camper reached him. |
| `recipe_selected`, `hammer_started` | Head recipe ID | The maker's `work_ms` and the current `iron` stock. |
| `hammer_paused` | Forge | Personal step and phase at release or departure. |
| `tool_forged` | Head recipe ID | `maker`, `quality`, `work_ms`, `spent` and remaining `iron`. Once per head. |

## The Post and Wren's trail (v1)

Each event here names the acting camper. Positions are local to the area in the saved axes and metres. Camper names, sword names and catch tags stay in the private world.

| Verb | Target | Details |
| --- | --- | --- |
| `sword_received`, `sword_named` | `iron` | One gift per camper. A rename carries the optional name in `result`. Clearing the name restores the original. |
| `bow_received`, `bow_equipped`, `bow_fired` | `bow` | Equipping records `ready` or `away` in `result`. Fire is a server-accepted shot. |
| `pip_landed`, `rune_lit` | `feather_map`, `waystone` | First perch and each camper's own hand on the stone. |
| `post_hit`, `post_return` | `post` | One return per camper per spin, with `result` of `clip`, `block`, `roll` or `miss`. |
| `challenge_started`, `target_hit`, `challenge_ended` | `post` or `mark` | Each struck target carries the running count. Closing records the score. |
| `record_set` | `mark` | A higher personal best at Wren's Mark, with the score in `amount`. Logs from before December 21, 2026 may also hold `post`, and a rank in `result`. |
| `medal_earned` | `mark` or `post` | Retired December 21, 2026 with the medals. Old logs may hold it. Do not reuse the name. |
| `animal_locked` | Spawn ID | The camper picked an animal to watch. Only the animal they are locked on to can be studied. |
| `animal_bolted`, `animal_hit`, `animal_studied` | Spawn or species ID | The reason for bolting (`sprint` or `arrow`), the hit number or the bestiary's first finder. The protected lesson counts as a hare for study. |
| `creature_taken` | Species ID | Shared `meat`, `amount` and `material`, `fine` flag, coat `mark` and optional personal `trophy`. |

## Hazel's field (v1)

Beds use a stable `bed_N` target. Details give the numeric `bed`, the `owner` seat and the `size` of each side. A camper's action also gives their seat in `by`. The host writes these after accepting the action. Helpers earn their own XP and the owner keeps the crop.

| Verb | Target | Details |
| --- | --- | --- |
| `bed_ready` | Bed | Hazel's bed waiting for a camper's first lesson, since story format 5. Earlier stories logged that camper's own `bed_placed`. |
| `bed_placed`, `bed_moved`, `bed_packed` | Bed | New position or last position before pickup. |
| `crop_planted`, `bed_watered`, `crop_grown` | Bed | `crop` stays `mystery` until the reveal. Planting and growth include the plant count in `amount`. Growth gives the best `quality` and heaviest weight in `grams`. |
| `crop_harvested` | Bed | Crop, grade, weight, total `amount`, `harvester` seat and `delivery` flag. True means the whole harvest went to the owner's crate. |
| `record_set` | Bed | The grower's new best in grams for that crop. `item` is `village` if this also topped the board or `personal` otherwise. |
| `land_healed` | `garden` | Original planter and patch location, once when fully green. |
| `scarecrow_built`, `scarecrow_dressed` | `scarecrow` or gift | Builder or donor. Each donor leaves one item. |
| `hat_eaten`, `hat_made`, `hat_returned` | `straw_hat` | Buttons, replacement and the following morning. |
| `harvest_shown` | Crop ID | Camper putting the sample on the village display. Before story format 5 it went on the stump by the bonfire. |
| `produce_collected`, `produce_shared` | Vegetable | `amount` taken from the delivery crate or given at the fire. |
| `bush_picked`, `seeds_found` | `wild_berries` or seed name | Forager, position and `amount` going to their bag. |

## Mags' kitchen (v1)

The host writes the cook's player ID in `actor` and repeats `target` in `details.item`. Each completed action has one row. The cart and stand use the existing shared step, delivery and lot events. Recipe discovery, first taste and sale are separate actions. The party can learn a recipe once and each camper can taste it for the first time once.

| Verb | Target | Details |
| --- | --- | --- |
| `stew_contributed` | Ingredient | `detail` identifies the ingredient and its source. |
| `ingredient_chosen`, `ingredient_removed` | Ingredient | A choice includes the source label in `detail` and new count in `amount`. Undo removes the last choice. Ingredients are charged on starting the pot. |
| `pot_started` | `pot` | `detail` lists ingredients in order and `amount` counts them. |
| `recipe_discovered` | Dish ID | `detail` is the title. `amount` counts the original cooks. The shared stew uses actor `world` and records its contributors in the book. |
| `dish_cooked` | Dish ID | `detail` is the cook's display name. `amount` counts ingredients. A take-away bowl is now available. |
| `first_taste` | Dish ID | `detail` is the title. `amount` is the camper's new permanent stamina cap. |
| `meal_eaten` | Dish ID | `detail` is the title. `amount` is the new Well Fed duration in seconds. |
| `well_fed_ended` | `meal` | `detail` is `time` or `down`. |
| `pie_fruit_picked`, `pie_started` | Fruit | The camper picked a berry or paid it into the oven. |
| `pie_baked` | Fruit | `detail` is the maker's name. `amount` counts pies on the shelf. |
| `pie_sold` | Fruit | `actor` is the baker. `detail` names the buyer. `amount` is this baker's total sales. |

## First evening

| Verb | Target | Details |
| --- | --- | --- |
| `mission_accepted` | Mission or board request ID | Chain, sector, and fixed goal for a story mission. Board acceptances carry `board: true`. |
| `mission_progress` | Active mission or request ID | Resulting amount and story goal. An incomplete construction check can include a list of missing requirements in `reasons`. The host session log also records repeated unsuccessful checks. The first wood delivery includes `first_wood`. The sixth distinct lamp includes `lamplighter`. Both values are stable player IDs. |
| `lot_stage` | Lot ID | Initial plot or new stage. Details on all lot events give `stage`, `quarters`, delivered `wood` and `stone`, and the `contributors` seat mask. |
| `builder_posted` | World and lot ID | `builder` on duty for daylight hours. |
| `bundle_taken`, `bundle_returned` | Carrier and lot ID | `material` and `amount` debited at pickup or released at the pile on behalf of an absent carrier. |
| `lot_delivery` | Carrier and lot ID | `material` and `amount` credited at the door. A ruin gains a quarter on each delivery. |
| `homestead_staked`, `mailbox_admired` | Camper and step ID or village | Earlier stories recorded a stake position. No new stakes are placed since story format 3. The Mayor can still reach a saved mailbox. |
| `post_taken`, `post_released`, `porch_set` | Carrier and Band House step | `front` and `back` are seat numbers or zero. `porch` is 1 toward the fire, -1 toward the road or 0 while undecided. |
| `wall_slipped` | Camper and cottage wall step | `lean` is the fraction of work left on the first early release, in thousandths of the maximum tilt. It stays fixed after the repair. |
| `conversation_started` | Camper and mission ID | The camper opened the briefing at the `giver`. Resuming the same conversation after a save does not start it again. |
| `briefing_heard` | Camper and mission ID | The briefing closed. `giver` identifies the speaker and `amount` counts lines reached, including the current line on a skip. Precedes the first `mission_started`. |
| `mission_started` | Camper or world and mission ID | The first `step`, `type`, `target`, `scope`, required `need` and story `phase`. |
| `scene_started`, `scene_finished` | Camper and mission ID | A newcomer's introduction, or the scene that closes a job, began or ended. `amount` on the second is the line it ended on, so a skipped scene is lower than the full count. |
| `job_card_seen` | Camper and mission ID | The camper closed the teacher's card for the first time. Includes the card `title` and `giver`. Reading it again in the journal has no effect. |
| `tutorial_completed` | Camper and `village` | Morning after the last required tutorial day. The completed solo story opens hosting and joining. |
| `preview_created` | World and `hazelett` | Development only. First use of a completed camper in My valley. Written once to the separate preview log. No source path or player name. |
| `story_action` | Working camper and current step ID | Partial `amount` and resulting `progress` toward `need`. Work records carry the `mission`, `step`, `type`, `target`, `scope` and any material or choice. |
| `story_held`, `story_released` | Camper and co-op step ID | Start or interruption of shared work. Progress is in worker milliseconds. Finishing the step releases all hands. |
| `step_done` | Completing camper and step ID | Work fields as above. Once per shared step or once per eligible camper on a personal step. `catch_up` is true for a returning player's outstanding personal work. |
| `mission_done` | Completing camper and mission ID | Final step fields and `opens` reward ID. Once per family. |
| `day_ended` | Camper finishing the final mission and decimal day ID | Daytime has ended. Last step fields and dusk phase. |
| `story_phase` | World and new phase | `morning`, `day`, `dusk`, `night` or `sleep`. The top-level `game_day` carries the page number for events in an active story. |
| `story_rest` | Camper and `bed` or `awake` | Player lies down, gets up or leaves the resting area. |
| `mission_completed` | Story mission ID | World unlock and family item ID. The actor performed the final qualifying action. |
| `request_completed` | Board request ID | Family reward item ID, awarded once, including to absent family members. |
| `scene_played` | `clems_arrival` | First wood donor and last lamplighter. The host records the arrival once when the road is lit, before inviting viewers. |

Each row includes the triggering position and sector. Reconnects and individual viewing choices never create a second arrival.

## Whisperwood attacks

`foe_attack` is written once per attack when contact resolves or an attack is canceled. The foe's stable ID is `actor`, the intended player's stable ID is `target`, and `pos` is the foe's ground position. Details contain `attack` (the attack ID), `kind` (`light` or `heavy`), `sector`, `result` (`hit`, `dodged`, `missed`, `interrupted`, or `parried`), and `targets` (a map of affected player IDs to `hit` or `dodged`). Area attacks can record multiple outcomes in that map.

## Open Valley

The valley is part of the host's village. The host uses the existing gathering and garden events. Outdoor resource targets have stable IDs beginning with `valley-tree-`, `valley-rock-`, `valley-stick-` or `valley-stone-`. Sector zero covers the valley. The version 1 resource kind `pine` covers all harvestable trees. Regrowth uses active village play time and waits for the site to clear.

`player_swimming` and `player_left_water` record changes into and out of swimming. The player is `actor`, the village is `target`, and `pos` records the position. Restoring a swimmer in deep water starts a new swim. Wading and bridge crossings stay on foot.

## Whisperwood crossings

The host writes `area_entered` or `area_left` once when a connected player crosses the boundary. The stable player ID is `actor`, `whisperwood` is `target`, and `details.sector` records the crossing's sector. A restart or reconnect establishes the player's starting side.

## Deep Wood trips

The Deep Wood lies past the marker at the end of the Whisperwood path. One trip belongs to the whole village and ends when the last player leaves. The host writes every row, and `details.sector` works as it does in the rest of the Whisperwood.

| Verb | Target | Meaning |
| --- | --- | --- |
| `deep_trip_started` | `deep_wood` | The first player went in and a new trail was laid out. `amount` is the level. |
| `deep_entered`, `deep_left` | `deep_wood` | One player went in or out. `amount` is the level. Leaving records `gate` or `home`. |
| `deep_clearing_won` | `clearing_` and its number, from 0 | The last creature in a clearing fell and its brambles opened. Once per clearing per trip. |
| `deep_fire_lit`, `deep_fire_rest` | `deep_campfire` | A player lit the campfire, or rested at a lit one. |
| `blade_sharpened` | `trail_whetstone` | A player sharpened their sword at the campfire. At home the target is `grindstone`. `amount` is the seconds it lasts. |
| `deep_forage` | `Wild berries` | A player picked a side patch. `amount` is 3. |
| `deep_loot` | The fallen creature's ID | The plain goods it left for the village stock, such as meat. `details.goods` maps each item name to its count. Before December 23, 2026 it held everything the creature dropped. |
| `loot_gained` | The fallen creature's ID | What one player got in their own pouch. `actor` is that player. `details` holds `v` (1), `creature`, `level` and `goods`, which maps each permanent item ID from `World/items.json` to its count. Once per player per creature per trip. |
| `deep_trip_won` | `deep_wood` | The Old Stump at the end fell. `amount` is the level. |
| `deep_trip_ended` | `deep_wood` | The last player left. Records `finished` or `left`. |

`mossback_defeated` and `wisp_defeated` follow `thornling_defeated`. `foe_attack` gains the attack IDs `mossback_gore`, `mossback_charge`, `wisp_dart` and `wisp_flare`.

`boss_rose` is written when somebody first comes near a buried Old Stump, on Day 8 or in the Deep Wood. The nearest player is `actor` and `old_stump` is `target`. It can appear again after the stump regrows, the clearing resets or the world reloads.

`sword_reforged` is written when a player finishes raising their own sword one level at Tobin's anvil. `target` is `sword`, `details.level` is the new level, `details.name` is the sword's name and `details.spent` maps each item name to the count spent. The player's own pouch pays first, then the village stock.

### Loot, version 1 (December 23, 2026)

Each row holds `v` (1) in `details`. Items are permanent IDs from `World/items.json`.

| Verb | `target` | Written when |
| --- | --- | --- |
| `vest_raised` | `trail_vest` | A player raised their own trail vest one level at Tobin's anvil. `level` is the new level and `spent` maps each item to its count. |
| `pattern_found` | The fallen creature's ID | A player learned a building pattern. `pattern` is its ID in `World/building.json` and `creature` is what taught it. |
| `project_given` | The project's ID in `World/projects.json` | A player gave goods at the noticeboard. `goods` is this gift, `total` is everything given so far and `complete` says whether it was the last one needed. |
| `project_done` | The project's ID | A paid project went up at sunrise. `players` is the village size its price was set for. No `actor`. |

`player_hit` reports the damage after the trail vest. `foe_attack` still reports the blow before it.
