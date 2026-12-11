# A19: Focused conversations and scenes that play by themselves (v0.5.2, coded by Claude)

Nick's v0.5.0 playtest (2026-12-10): "When you hit E, it should zoom in and focus the conversation. The walking-by thing doesn't work. And we also have to hit a button to be directed to watch the cut scene. The game should force you to do so." He also saw the Mayor's arms tucked into his body.

## What changed
- **Conversations** (`world/evening/talk_focus.gd`, wired in `evening_view.gd`):
  - Pressing E near Bramble, Clem or the Mayor freezes the local player (`controls_enabled = false`).
  - The camera eases (0.45 s) into an over-the-shoulder two-shot (`TalkFocus.two_shot`). The player turns to the villager. A standing villager turns to face the player (Mayor: `morning_view.face_target`).
  - The villager's lines show in a dialogue card at the bottom of the screen instead of a speech bubble. E, Space, Enter or a left click goes to the next line, and E on the last line ("Goodbye") steps back out. Esc leaves any time.
  - If the host sends nothing within 1.6 s (for example, a talk cooldown), the camera quietly returns.
  - Only the lines of the villager you're talking to go to the card. Everything else still uses bubbles.
  - The host logic and network messages are unchanged.
- **Story scenes play by themselves.** The wagon arrival and the Mayor's welcome take the camera for everyone with no V/Watch prompt, and the player can't move during them.
  - X skips only a scene this device has already seen. That's tracked in `Preferences.seen(scene)` / `mark_seen(scene)`, section `scenes` of the device's front-door cfg.
  - Scenes are marked seen when they finish or are skipped. IDs: `wagon_arrival`, `mayor_welcome`.
- **Animated villagers' arms** (Mayor, Bramble, Clem): their Meshy rest pose is an A-pose but the shared Quaternius clips expect the T-pose silhouette, which pushed the upper arms into the torso. The fix is `retarget/rest_fixer/fix_silhouette/enable = true` in each character's `.glb.import`. **Any new animated Meshy character needs the same import flag.**

## Rules for later work
- New talkable villagers: add the id to `TalkFocus.NAMES` and give `evening_view._villager(id)` its position and seated state.
- New story scenes: start them with the camera taken (no opt-in), lock controls through `_lock_for_scene`, and give them a scene id for `Preferences.mark_seen`.
- Tests: `tests/test_talk_focus.gd`. The 8-player check now presses X on every seat, and only seats that have seen the welcome skip it.
- Capture: `tests/network/talk_capture.tscn` (seed with `seed_mayor.tscn`).
