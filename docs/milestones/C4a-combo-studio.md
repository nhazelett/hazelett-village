# C4a Combo Studio (F6)

Nick's idea (2026-12-11): build combos by feel instead of by numbers.

- **F6** (testing tools on) opens the studio on the left. Feel lab (F7) still works on the right.
- **Record rhythm**: tap Space or click the game once per hit. The gaps between taps become the hit times (the first hit lands 0.22 s after the button).
- **Hits**: pick one (1, 2, 3...), choose Swing / Heavy / Spell / Dodge and whether it hits, then pose it. Your own character holds the pose so you can walk the camera round it.
- **Sliders** (`game/world/combo_pose.gd` PARAMS): waist twist, bend, lean, crouch, pull feet up, head; each arm's lift, forward swing (180 = overhead), elbow; whole body jump height, travel forward/sideways, spins round, forward flips, cartwheels (in whole turns: 3 = three spins by that hit).
- **Play / Slow** runs the combo on your character. Jumps always land; spins end on whole turns so you face forward again; travel is kept.
- **Save** writes `user://combos.json` (and a dated copy in `user://combos/`). Claude copies Nick's combos into `game/world/data/combos.json`.

Code: `combo_pose.gd` is a SkeletonModifier3D on the settler (`settler_visual.gd` `combo`), plus static load/save/sample. `game/ui/combo_studio.gd` is the panel. Spell steps are ordinary beats with type `spell`, so a spell can sit anywhere in a melee combo.

Next (C4b): hook combos to LMB (swing chain), hold LMB (heavy), RMB block/parry, the spell side button; weapon in hand; hit timing from the beats; mouse-drag posing (round two).

## Timing update (C4f, 2026-12-12)

Nick inputs combo rhythms himself; Chat poses them to match (with Stellar Blade clips as the speed reference).

- **Record rhythm** now uses the real buttons: Space or left click = swing, right click = heavy, the spell button (side mouse button / Q) = spell. The first tap is the start of the combo (waiting before it adds nothing). The button shows "Recording… 2 hits", then "Got 3 hits!".
- **Tap it**: the combo plays and you click where each hit should land; the hits move there and it plays back.
- **Timeline** (`game/ui/combo_timeline.gd`): gold diamonds = hits (draggable, gaps shown), blue = wind-up, red = locked follow-through, green = dodge/block can cancel (drag its edge: `cancel_after` in the combo, honoured by `sword_play.can_cancel`), end line = recovery (draggable).
- **Save** also writes `user://combo_timing/<combo>.json` (first hit after press, hit times and types, gaps, cancel_after, recover, total) and `<combo>.png` of the timeline, and reloads the sword's combos so new timing is live on the buttons at once. On Nick's PC: `%APPDATA%\Godot\app_userdata\Hazelett Village\combo_timing\` (combos in `combos.json` next to it).
