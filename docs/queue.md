# Task queue

Nick no longer pastes long prompts. He tells Codex **"do the next task"** and
Codex follows this file. Claude (Fable) owns the order and writes every task
file; Nick decides what goes in.

## How Codex uses it

1. Take the first row under **Up next** whose owner is `Codex`. If a row is
   already **In progress** for Codex, finish that one first.
2. Read its task file in `docs/tasks/` and `AGENTS.md`.
3. Move the row to **In progress** in your branch (add your branch name), do
   the work, open one PR against `main`.
4. Don't change the version number (see AGENTS.md, "Versions"). Claude stamps
   it when merging.
5. When the PR is open and green, tell Nick in plain words what to try.
6. If **Up next** has nothing for Codex, say so to Nick and stop. Don't invent
   work.

Claude moves rows to **Done** when it merges.

## In progress

| Task | Owner | File | Branch / PR |
| --- | --- | --- | --- |
| C2 chopping and mining feel (round 2: two-handed swings) | Claude | [C2-gather-feel.md](milestones/C2-gather-feel.md) | `claude/c2-gather-feel`, PR #77 |

## Up next

| Task | Owner | File |
| --- | --- | --- |
| W1 Whisperwood foes: Thornling and Mossback | Codex | [W1-whisperwood-foes.md](tasks/W1-whisperwood-foes.md) |
| A24 Song map: band and dancers move with the music (GPT-6.3 Astra; Claude supervises) | Codex | [A24-song-map-band-sync.md](tasks/A24-song-map-band-sync.md) |
| C4 sword and shield, parry, lock-on (Stellar Blade feel) | Claude | (Claude writes it) |

## Done (newest first)

| Task | Version | PR |
| --- | --- | --- |
| C1 feel lab (F7 sliders + move picker) | v0.6.3 (with C2) | #75 |
| Process: queue, versions at merge, F8 reports | (no bump) | #74 |
| C5 wild critters | v0.6.2 | #73 |
| C5 art: hare, deer, stag, boar models | (art only) | #72 |
| C3 health, stamina, getting back up | v0.6.1 | #71 |
| C1 movement foundation | v0.6.0 | #70 |
| A23 realistic Hearth fire | v0.5.8 | #69 |
| A6b finish the first evening | v0.5.7 | #68 |
