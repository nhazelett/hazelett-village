# Design pillars and roadmap

Up to **8 players** (6 minimum). Small-group co-op, never massive.

## Pillars
1. **Better together.** Every system is more fun with 2 to 4 people. Jobs overlap so people need each other.
2. **The village is the save file.** What you build stays built. Nothing important resets.
3. **The world remembers.** Meaningful actions go in the event log (who, what, where, when). Between sessions, content is added that traces back to real player actions. The in-game town chronicle shows that history.
4. **Grounded frontier, warm hearth.** Dangerous, slightly serious wilderness; safe, cozy, lit village.
5. **Get better by doing.** Jobs level from use. No grind walls, no punished chores.
6. **Easy to pick up.** A non-gamer learns the controls in 5 minutes. Forgiving death.

Out of scope: PvP, selling, live LLM/API calls in game, procedural endless worlds, always-on servers.

## Roadmap (each milestone playable in 5 minutes; next starts only after the current works with the family from M2 on)
1. M1 Campfire: 2-4 local copies in one block clearing, movement, save/reload, logs, event log stub.
2. M2 Family online: Steam lobbies (GodotSteam), private Steam app, auto-updating builds.
3. M3 Gather: chop trees, mine rocks, shared stockpile, persistent.
4. M4 Build: block floors, walls, doors, roofs from the stockpile.
5. M5 Night falls: day/night, one monster, health, weapon, campfire respawn.
6. M6 First harvest: till, plant, water, harvest; growth across days and sessions.
7. M7 Jobs: woodcutting, building, farming level by doing.
8. M8 Town chronicle: in-game history from the event log; first between-session content drop.
9. M9 Animals: chickens, goats, feeding, produce.
10. M10 Hunter and smith: bow, hunting, forge, tool tiers.

## Visual standard
See `docs/concept.png`. Stylized low-poly, chunky shapes, no realistic textures. Timber-frame and stone cottages, forge, palisade, fenced garden, dog companion. Dusk palette: warm lantern/fire orange inside the village vs cool purple sky and misty dark pines outside. Protect the warm-inside, cold-outside contrast. Placeholder block art should already use this palette and lighting.

## Settled rules (Nick, 2026-12-09)
- Plain materials auto-deposit to the shared village stockpile from anywhere; unique items go to a personal bag; shared chests for pooling.
- Building is forgiving like Palworld: no structural collapse, beasts never damage the village. The village is always safe.
- Everyone starts with crude stone tools.
- Full design bible lives in a Claude Doc; a public copy (family names replaced) is `docs/bible.md`, kept in sync by Claude.

## Replay-friendly from M3 on (planned "Smoke memories")
Magic moments will later be recorded and re-watched at the campfire as in-engine replays (not video). To keep that cheap, from M3 onward:
- World changes and effects are host events with a timestamp (tree felled, rock mined, effect spawned), never hidden local-only state.
- Player pose and animation state stay compact and serializable (they already sync at 20 Hz), so the host can later keep a rolling 30 s buffer.
No replay code is needed yet; just don't build systems that can't be replayed from events plus poses.

## Village layout (Nick, 2026-12-09) - input for M4 building
- Building is allowed only inside the village area (one named place, about 120-150 m across at start, spanning several 32 m grid sectors).
- Rings around the campfire: town center with reserved lots only the game or DM drops fill; market street lots for player storefronts; homestead plots (one claim per player); village edge for fields, pens, workshops.
- Boundary stones, earned at milestones, widen the buildable area outward.
- Snap pieces paid from the shared stockpile, full refund on pickup, no collapse. Height by material tier (wood ~2 floors, timber ~3, stone higher). Optional naming of buildings with a crafted tool.
- Villagers (later) move into player-built homes, run storefronts, path on player roads and step aside from build ghosts. Keep the village area data-driven so it can grow.

### New Arrivals — future village residents

Nick chose the six people in the original *New Arrivals* sheet as future villagers. The sheet sets their appearances. Names, stories and arrival order are open.

![Six prospective village residents lined up in their frontier clothes](characters/new-arrivals.webp)

From left to right on the sheet:

1. A curly-haired human woman in an ochre vest and teal neckerchief.
2. A broad, bald human man with a ginger beard and a faded indigo overshirt.
3. An older human woman with silver hair pinned up and a plum coat with deep pockets.
4. A dwarf woman with a long auburn braid and a moss-green embroidered tunic.
5. A dark-haired elf man in a short blue shoulder cape with a round clasp.
6. A russet beast-folk villager with curled horns, a cream ruff and a teal cape.

## Hearth and Bloom: how the world gets better (Nick, 2026-12-09)
Two growth systems, both host-tracked, data-driven (events -> points table), saved, and NEVER punishing (levels reached are kept forever).
- **Hearth** (village-wide level 1..N, open-ended so updates can add levels). Shown by the whole campfire AREA, not a number: each level adds pieces to the gathering place (seating, string lights, bunting, lanterns, stage, banners, flower beds). Sources: quests, villagers using/wearing/eating player-made goods, decor and beauty (higher quality counts more), villagers' lives (homes, food variety, outfits, winter warmth, commissions), music/magic at the fire, togetherness (players at the fire at night, group hunts, family requests, festivals). Fire time is a hidden perk, never required or announced. Feedback: gentle in-world lines and the fire swelling, no numbers or point popups; level-up = Mayor announces at the fire + new fire-area pieces appear. Unlocks: band mood tier, dancing, villager move-ins, festivals, magic-moment rate.
- **Bloom** (per 32 m sector, stages 1 Tired, 2 Waking, 3 Growing, 4 Thriving, 5 Wondrous with one unique wonder per sector). Pushed by planting/healing, clearing monsters, returning wildlife, restorations/roads, crystal lamps, Wild magic. Visuals swap per stage (grass color, foliage, ambient creatures, sounds, particles). Map shows bloom colors.
- Story beats key off Hearth level + number of bloomed sectors. Magic-moment odds scale with both.

## No minigames (Nick, 2026-12-09)
No minigames anywhere (crafting/forging = short timer + animation; sitting in with the band autoplays). Fishing is the only exception.
