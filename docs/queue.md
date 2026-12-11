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
| C4b Sword and shield on the buttons, parry, lock-on | Claude | [C4b-sword.md](milestones/C4b-sword.md) | `claude/sword-combat` |
| W2 Whisperwood, the place | Codex | [W2-whisperwood-place.md](tasks/W2-whisperwood-place.md) | `codex/w2-whisperwood` (#81) |
| A25 Fix Bramble's banjo arms (Astra) | Codex | [A25-banjo-arm.md](tasks/A25-banjo-arm.md) | `codex/a25-banjo-arm` (#83) |
| A24 Song map (Astra; Claude supervises) | Codex | [A24-song-map-band-sync.md](tasks/A24-song-map-band-sync.md) | `codex/a24-song-map` (#85) |

## Up next

| Task | Owner | File |
| --- | --- | --- |
| P1 Character creator: bodies + lineup (P1a), creator screen (P1b), hair/beards/hats (P1c). Astra runs it, Claude reviews and makes the Meshy pieces | Codex | [P1-character-creator.md](tasks/P1-character-creator.md) |
| A26 Sword moves: make every move look great in Combo Studio, on the P1 lineup bodies (Astra; after P1a) | Codex | [A26-sword-moves.md](tasks/A26-sword-moves.md) |
| F1 First crops: plant, wait a day, harvest | Codex | [F1-first-crops.md](tasks/F1-first-crops.md) |
| W3 Waystones: respawn near where you were (after W2) | Codex | [W3-waystones.md](tasks/W3-waystones.md) |
| S1 Controls page: see and change every key | Codex | [S1-controls-page.md](tasks/S1-controls-page.md) |

## Done (newest first)

| Task | Version | PR |
| --- | --- | --- |
| C4a Combo Studio (F6): tap the rhythm, pose each hit, play it back | v0.6.8 | #84 |
| No clipping: arms, seats, fingers, held instruments, living motion | v0.6.7 | #82 |
| W1 foe moves: Mossback clips, Thornling hops | v0.6.6 | #80 |
| v0.6.3 playtest fixes: camera, F8 typing, brightness, fireflies, Shift+Ctrl dodge | v0.6.5 | #79 |
| W1 Whisperwood foes: Thornling and Mossback | v0.6.4 | #78 |
| C2 chopping and mining feel (two-handed swings) | v0.6.3 | #77 |
| C1 feel lab (F7 sliders + move picker) | v0.6.3 (with C2) | #75 |
| Process: queue, versions at merge, F8 reports | (no bump) | #74 |
| C5 wild critters | v0.6.2 | #73 |
| C5 art: hare, deer, stag, boar models | (art only) | #72 |
| C3 health, stamina, getting back up | v0.6.1 | #71 |
| C1 movement foundation | v0.6.0 | #70 |
| A23 realistic Hearth fire | v0.5.8 | #69 |
| A6b finish the first evening | v0.5.7 | #68 |
