# Process improvements (Claude, 2026-12-11)

Nick approved three changes to how we work.

1. **Task queue** (`docs/queue.md`). Nick says "do the next task"; Codex takes
   the top Codex row. Claude keeps the queue ordered and writes task files in
   `docs/tasks/`.
2. **Versions are stamped at merge.** PRs never change
   `config/version` or the README version. When Claude merges, it runs
   `python3 tools/set_version.py X.Y.Z` on the branch (or right after) so two
   PRs can never claim the same number.
3. **F8 "report a problem"** (`game/ui/problem_report.gd`, autoload
   `ProblemReport`). Anywhere in the game, F8 captures the screen, asks "What
   looks wrong?", and saves `user://reports/<time>/` with `screenshot.png`,
   `note.txt`, `log.txt` (last 600 lines of that copy's log) and `info.json`
   (version, player, position, scene). On Nick's PC that is
   `%APPDATA%\Godot\app_userdata\Hazelett Village\reports\`. Claude reads it
   from there to see exactly what Nick saw. Don't bind F8 to anything else.
