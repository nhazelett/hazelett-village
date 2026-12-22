# Agent guide: Hazelett Village

Co-op survival and village-building game for up to 8 players. Not for sale.

## Unreal migration · December 17, 2026

Nick chose **Unreal Engine 5.9 and C++** for the full port. New gameplay work belongs in [unreal/](unreal/README.md). The active milestone is **Campfire**, the first local co-op slice. Use [M1](docs/milestones/M1.md) for its player-facing acceptance checks. Older Godot-specific implementation instructions describe the reference game.

**Tutorial track (Nick, December 19, 2026).** After Campfire, Codex works through [the tutorial build order](docs/tasks/tutorial-build-order.md) one job at a time. Its specs are [progression](docs/progression.md), [trades](docs/trades.md) and [tutorial missions](docs/tutorial-missions.md).

Keep Godot 4.6.1, its tests, original assets and existing saves intact while the port is underway. Verify the port in Unreal. Use isolated test worlds. Only mark a system as migrated after it runs with real peers and survives save and reload.

## Roles
- **Nick** directs and playtests. He is not a coder and never reads GitHub. Anything he needs goes to him in chat, in plain language.
- **Fable (Claude)** owns design, scope and milestone specs (`docs/`). Spec changes go through Fable.
- **Claude writes everything the player reads** (Nick, December 21, 2026): dialogue, boards, cards, hints, item names and quest text. Codex marks a gap `"draft": true` with a plain description and Claude fills it. Don't reword finished lines. The checker rejects drafts in the eleven tutorial days.
- **Codex** implements. One milestone at a time, as small pull requests against `main`.

## Reviews and merging · December 17, 2026

- Nick authorizes Codex to push substantial changes to GitHub as small milestone PRs against `main` and merge after tests and CI pass. Include the test results, relevant sanitized logs and outstanding limitations. Keep private saves, credentials, local paths and unapproved assets out of commits.
- Nick brings Claude in for review when needed. Routine PRs can proceed without Claude. If Nick requests a review, address it before merging. Nick settles design disagreements.

## Rules
1. Work only on the current milestone (see `docs/milestones/`). Nothing from later milestones, even "while we're here".
2. Never call something working unless it was run. Every PR says what was run and attaches the logs.
3. Host-authoritative multiplayer and save/load are not optional for any feature. A feature isn't done until it syncs to 4 players and survives a save/reload.
4. Every meaningful player action writes to the event log (`events.jsonl`). Its format is a versioned contract.
5. No assets ripped from other games. CC0 packs are fine; everything must allow commercial use. Log third-party sources in `art/CREDITS.md`. Placeholder block art until the art track delivers.
6. Godot version is pinned (see `docs/milestones/M1.md`). Don't upgrade without Fable.
7. Tests run headless in CI on every PR. Don't skip or disable tests to get green.
8. Nick, Dec 20, 2026. Anyone can play together. Gameplay, prompts and dialogue must leave the players' relationships up to them. Use the village, campers, players or a person's name. A shared record belongs to the village. Named story characters can still have relatives.

## Use the game's own files (Nick, December 21, 2026)
- Anything already in the game files on Nick's PC is fair game for Claude and Codex: models, animations, film tracks, sounds, textures. Copy it into your own build folder and use it without asking.
- Before making a stand-in or testing with placeholder shapes, check whether the real asset is already there. Look at new scenes with the real characters in them.
- Copy, never move or edit the originals. Private files stay out of GitHub unless Nick has approved committing them. Nick's saves and credentials are not game files.

## LOCKED: one body per sex (Nick, 2026-12-14)
- Every character, player or NPC, uses ONE standard male body or ONE standard female body. **Height is the only size control.**
- Do NOT make, offer or pitch other body sizes or builds: no Lean, Muscular, Large, Heavy, Petite, Stout, belly, weight, width or muscle options, presets or sliders. The larger bodies kept looking wrong; this is settled, not a "Can I try this instead?" topic.
- **The two builds (Nick, 2026-12-14), original designs:**
  - **Female: fit and athletic.** Slim and toned, a clearly defined waist, flat stomach, natural chest and hips, lean strong legs, slim toned arms, an upright confident posture. Fit, not skinny and not bulky. Standard height 172 cm (5'8").
  - **Male: athletic everyman.** Lean-muscular, not bulky: moderate shoulders a bit broader than the hips, defined but not big arms and chest, flat stomach, average neck, strong legs. Reads as a capable adventurer, not a bodybuilder. Standard height 181 cm (5'11").
  - Both keep natural adult proportions (head about 1/7.5 of height) and look like the same world as the Movement Lab 04 / Ridge 02 work. No soft, heavy, chubby or bulky variants anywhere.
- Variety comes from classes (look sets: heads, hair, beards, default outfits), faces, hair, clothes, colors and height.
- One exception: a single named NPC may get its own special body when the story needs it (for example Mags). Never a choice for players, never a class.
- Code: `game/characters/settler_body.gd` (`FITS`, `clean()` snaps every shape to a fit). Check: `tests/test_one_body_rule.gd` fails if a third body or a build option appears.

## You may propose a better way (Nick, 2026-12-11)
- If you think a different approach would work better than the one in the task file, say "Can I try this instead?" in your PR description, explain why in plain words, and go ahead and try it on your own branch. You have permission. Nick decides and can request a Claude review.

## Docs
- `docs/bible.md`: the game bible, the source of truth for WHAT the game is. Read the sections your task touches before you start. Don't change a decided rule, character or system on your own; DO look for efficiencies and pitch them as "Can I try this instead?". Claude keeps it in sync with Nick's master copy.
- `docs/design.md`: pillars and roadmap.
- `docs/milestones/M1.md`: current milestone spec and Nick's 5-minute acceptance test.

## Development tools
- Use Unreal Engine 5.9 and C++ for the port. The original game uses Godot 4.6.1 and GDScript. Use Blender for model work and [Three.js Asset Studio](tools/asset-studio/README.md) to inspect GLBs, skeletons, animations and lighting. Playwright checks the browser preview. Verify final appearance, performance and gameplay in Unreal.
- Check the current machine or workspace before relying on a tool. On Windows, look in `%LOCALAPPDATA%\Hazelett Village\DevTools\Launch` or Start → **Hazelett Dev Tools**. The project installer is `Setup Development Tools.bat`. Check for existing tools before reinstalling.
- **Development Console** exposes Node.js, npm, Blender and `%GODOT%`. It starts in a managed preview copy. Edit the actual checkout and test its `tools/asset-studio` directory using the linked README. Use `npm test` there for preview changes. A Windows installation does not carry over to cloud sessions.

## Task queue
- Use the current Unreal milestone for port work. For tasks Nick assigns from the design queue, follow `docs/queue.md`: take the top Codex row under "Up next" (or finish the one already "In progress"), read its file in `docs/tasks/`, and open one PR.

## Versions
- Never change `config/version` in `game/project.godot` or the version in `README.md` in a PR. For a Godot release Claude stamps the version separately (`python3 tools/set_version.py X.Y.Z`). This stops two PRs claiming the same number.

## Problem reports
- F8 in game saves a report to `user://reports/<time>/` (screenshot, note, log tail, info.json). Keep F8 free for it. See `docs/tasks/process.md`.

## Character art
- Before working on a face, hairstyle, facial animation or body fit, read [the character workflow](art/character-workflow.md). Start from a verified copy and preserve Nick's approved Ridge 02.
