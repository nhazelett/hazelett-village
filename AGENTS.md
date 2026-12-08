# Agent guide: Hazelett Village

Family co-op survival and village-building game for up to 8 players. Not for sale.

## Roles
- **Nick** directs and playtests. He is not a coder and never reads GitHub. Anything he needs goes to him in chat, in plain language.
- **Fable (Claude)** owns design, scope and milestone specs (`docs/`). Spec changes go through Fable.
- **Codex** implements. One milestone at a time, as small pull requests against `main`.

## Rules
1. Work only on the current milestone (see `docs/milestones/`). Nothing from later milestones, even "while we're here".
2. Never call something working unless it was run. Every PR says what was run and attaches the logs.
3. Host-authoritative multiplayer and save/load are not optional for any feature. A feature isn't done until it syncs to 4 players and survives a save/reload.
4. Every meaningful player action writes to the event log (`events.jsonl`). Its format is a versioned contract.
5. No assets ripped from other games. CC0 packs are fine; everything must allow commercial use. Log third-party sources in `art/CREDITS.md`. Placeholder block art until the art track delivers.
6. Godot version is pinned (see `docs/milestones/M1.md`). Don't upgrade without Fable.
7. Tests run headless in CI on every PR. Don't skip or disable tests to get green.

## Docs
- `docs/design.md`: pillars and roadmap.
- `docs/milestones/M1.md`: current milestone spec and Nick's 5-minute acceptance test.
