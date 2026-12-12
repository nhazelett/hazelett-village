# W3 Waystones: respawn near where you were

**Owner:** Codex (after W2 merges; needs the Whisperwood entrance). No version change in the PR.

## Goal (Nick, 2026-12-10)
Respawn is at the Hearth, but walking all the way back to Whisperwood every
time is a chore. Add **waystones**: a small standing stone near each area
entrance. Touch it once (E) and it lights up for the whole village; after
that, a downed player picks where to get up: the Hearth or any lit waystone.

## Rules
- First waystone: just outside the Whisperwood entrance (from `areas.json`).
  Data-driven list (`game/world/data/waystones.json`), so later areas only add a row.
- Lighting a waystone is shared (everyone gets it), saved, and logged
  (`waystone_lit`, actor). It stays lit forever.
- The respawn prompt (C3: hold R) gets a choice when more than one place is
  lit: Hearth or a waystone, chosen with a simple list. The default stays the Hearth.
- A friend can still help you up (hold E) with no time limit. Nothing about
  that changes.
- "Lose items" bags still wait outside the area entrance where you died (W2).
- Placeholder stone art (Claude will swap in a Meshy model); a soft glow when lit.
- Host-authoritative, synced, saved (schema bump with defaults).

## Tests
- Lit state survives save and reload and reaches every player.
- Respawn at a waystone puts you there with full health and stamina.
- With no waystone lit, the prompt behaves exactly like today.

## You may propose a better way
If you'd do it differently, say "Can I try this instead?" in the PR and try it.
