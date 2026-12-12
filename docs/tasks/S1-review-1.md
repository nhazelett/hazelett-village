# S1 controls page PR #115: Claude review 1 (the one pass)

Verdict: **approve after one must-fix.** Per-card bindings, swap on
conflict, reserved F-keys, safe loading of old/odd saves, mouse buttons:
good. Honoring the chosen Interact for talk, satchels and help-up was the
right extra step.

## Must-fix
1. **Main moved under you.** After you merge main:
   - Keys **1** (`weapon_sword`) and **2** (`weapon_hammer`) are new InputMap
     actions (hammers, v0.6.19). Give them names in `control_names.json`
     ("Sword and shield", "Two-handed hammer") so the page never shows a raw
     action name. A test that every non-`ui_` action has a name would stop
     this happening again.
   - Add **F12** to `RESERVED` (Forge bench, v0.6.20).

## Smaller notes (fix if cheap, no re-review)
- Hold-R-to-respawn and the waystone choice (W3) are literal keys. Either
  move them into InputMap ("Get up / respawn") or show them on the page as
  fixed rows, so nobody hunts for them.
- The build palette's 1-6 are literal too; if 1/2 get rebound for weapons,
  check the page doesn't suggest they're free in build mode (a note on the
  row is enough).
