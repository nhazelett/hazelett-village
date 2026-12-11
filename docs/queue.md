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
| C5 wild critters: fix the CI loot-pickup failure, then merge | Codex | [C5-wild-critters.md](tasks/C5-wild-critters.md) | `codex/c5-wild-critters`, PR #73 |
| Process: queue, version stamping, F8 problem reports | Claude | [process.md](tasks/process.md) | `claude/process` |

## Up next

| Task | Owner | File |
| --- | --- | --- |
| C1 tuning + practice yard (walk/run/dodge feel) | Claude | docs/milestones/C1-movement.md |
| C4 sword and shield, lock-on | Claude | (Claude writes it) |

Claude adds the next Codex task as soon as C5 merges.

## Done (newest first)

| Task | Version | PR |
| --- | --- | --- |
| C5 art: hare, deer, stag, boar models | (art only) | #72 |
| C3 health, stamina, getting back up | v0.6.1 | #71 |
| C1 movement foundation | v0.6.0 | #70 |
| A23 realistic Hearth fire | v0.5.8 | #69 |
| A6b finish the first evening | v0.5.7 | #68 |
