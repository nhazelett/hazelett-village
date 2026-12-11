# S1 Controls page: see and change every key

**Owner:** Codex. No version change in the PR.

## Goal
Nick keeps adjusting keys (Shift+Ctrl dodge, side mouse buttons saved for
combat, Ctrl lock-on). Give players a **Controls** page in Settings that lists
every action with its key or mouse button, lets them click one and press a
new key, and has "Back to defaults".

## Rules
- Read the actions from the InputMap (`game/project.godot`), with a friendly
  name per action in a small table (`game/ui/control_names.json`). Unknown
  actions still show, with their raw name.
- Mouse buttons count, including the two side buttons (Mouse 4 and 5) and
  chords like Shift+Ctrl (`dodge_chord` + `run`, see `game/world/player.gd`
  `shift_ctrl_dodge()`): show chords as "Shift + Ctrl".
- If a new key is already used, show which action has it and ask to swap.
- Saved per player in user prefs (`game/ui/preferences.gd` or similar), loaded
  at start. Never saved into the shared world.
- Text boxes must not swallow game keys (see `SessionUI.typing()`).
- Keep F6, F7, F8, F9, F10, F11 reserved for testing tools; they aren't rebindable.

## Tests
- Rebinding an action changes InputMap and survives a restart (prefs file).
- Defaults restore the original bindings.
- A conflict swap leaves both actions bound.

## You may propose a better way
If you'd do it differently, say "Can I try this instead?" in the PR and try it.
