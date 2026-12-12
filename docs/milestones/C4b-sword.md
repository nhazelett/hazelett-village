# C4b Sword and shield (Claude, 2026-12-11)

Nick asked for Stellar Blade style combat. Claude wired the buttons; Astra
(Codex) owns how the moves look (`docs/tasks/A26-sword-moves.md`).

- Buttons: LMB click = next light hit (chain of 4), hold LMB = heavy, LMB
  while sprinting = dash cut (hold = spinning leap), pause after light 2 then
  LMB = lunge thrust. Spell = mouse side button or Q (after a light hit it is
  the finisher). RMB tap = parry, hold = block. Ctrl alone = lock on / let go,
  Tab = next target, tap Shift while locked on = dodge (hold = sprint).
  Right after a parry, perfect dodge or spell, LMB plays the counter.
- Rules and numbers: `game/world/data/moveset.json`. Poses: `combos.json`
  (Combo Studio, F6). State machine: `game/world/sword_play.gd`. Lock-on:
  `game/world/lock_on.gd`. Damage and guard outcomes are decided by the host in
  `game/network/combat_session.gd` (`strike`, `set_guard`, `guard_result`).
- Foes: a foe brain asks `guard_result` before its strike lands. Gold attacks
  can be parried or blocked; red ones only dodged. A parry staggers the foe.
- Gathering still owns LMB when you aim at a tree or rock and no foe is near.
