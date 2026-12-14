# P1 Character creator (Astra runs it; Claude sets the bar and makes the Meshy pieces)

> **SUPERSEDED for bodies (Nick, 2026-12-14):** one male and one female body only, height is the only size control. The build sliders and test lineup below are retired. See AGENTS.md "LOCKED: one body per sex".

Nick, 2026-12-11: "I'd like ChatGPT to run the show ... balanced with Claude's
vision of what right looks like. Claude in charge of Meshy, Chat in charge of
implementation." Nick's worry: everything is tuned on one default body, and the
family's own characters might break the moves and clipping. So this task comes
BEFORE the sword moves get polished (A26).

Ship it in three small PRs. Each must be playable in 5 minutes.

## Why and who
- Up to 8 family players: Nick, his brother, his sister, his mom and friends.
  They need to look like *themselves*: men and women, tall and short, slim and
  heavy, young-ish and older. Today everyone is the same settler in a tinted
  shirt.
- Look: the same world as the Meshy villagers and `docs/concept.png`.
  Grounded frontier folk, slightly stylized, warm. Not chibi, not anime, not
  photoreal. Nobody should look like a joke.

## The rules that protect everything else (non-negotiable)
1. **One skeleton.** Every body uses the settler's `GeneralSkeleton` bone names
   (humanoid BoneMap), so every clip, `two_hand_swing.gd`, Combo Studio and the
   sword moves work unchanged. Proportions may change bone lengths; names and
   hierarchy may not.
2. **Moves adapt to the body.** Arm IK targets, grips, reach, seat height and
   foot plant must read the body they're on, not constants tuned for the
   default settler. If a number assumes the default body, fix it.
3. **Clipping tests run on every body.** `test_body_clipping.gd` style checks
   cover the whole lineup (below), not just the default.
4. **Looks are tiny data.** A look is a small dictionary (numbers + piece ids)
   in the player card. Host-authoritative, synced to all 8 players, saved and
   restored like the name and color. No meshes over the wire.
5. Licences clean for a possible sale (CC0 / our own / MPFB output is CC0).

## P1a The body and the lineup (first PR)
- A body you can shape with a few sliders: **height**, **build** (lean to
  heavy), **belly**, **shoulders** (narrow to broad), **frame** (masculine to
  feminine: hips, chest, waist, jaw). Five sliders, not fifty.
- How is your call. Suggested: MPFB (MakeHuman plugin for Blender; its output
  is CC0) base body with shape keys exported as Godot blend shapes, rigged to
  our skeleton, plus bone scales for height/limb length. If you think another
  way is better, "Can I try this instead?" applies.
- **The extreme-body lineup**: six fixed bodies saved as data and used by tests
  and captures forever:
  `default`, `tall_lean` (about 1.95 m, thin), `short_stout` (about 1.55 m,
  wide), `big_belly`, `broad_strong`, `slight_feminine` (small, narrow).
- Lineup proof: a contact sheet of all six from front, side and back, each
  standing, mid-run, chopping (axe at impact), mining, sword light 1 at the
  hit, shield block, and seated on a Hearth bench.

### What good looks like (Claude reviews against this)
- No arm, hand, sword or tool passing through the body or head, on any body,
  in any of those poses. Big belly is the hardest case: arms go around it.
- Hands actually hold the axe, pick and sword grips on every body.
- Feet on the ground: no floating, no sinking, on every body and while seated.
- Seated bodies sit on the bench, not in it or above it.
- The tall body still fits through a cabin door; the short one can still reach
  the request board.
- Silhouettes read as different people at 15 m.
- Bodies stay "our style": the default should look like it belongs next to
  Bramble and Mags.

## P1b The creator screen (second PR)
- Opens as part of the player card the first time a player joins a world (the
  name + color step already exists), and can be reopened from the pause menu.
- Live preview that turns, with a Random button and Done.
- Choices: body sliders, skin tone (8 to 10 natural tones), face (pick from
  face sets made with `face_paint.gd`, eye color, brows), hair style + color,
  beard (none or a few) + color, hat (none or a few).
- 8 players can join with different looks and everyone sees everyone right,
  including after a host save and reload and a late join.

## P1c Hair, beards, hats (third PR, with Claude's Meshy pieces)
- Claude makes the pieces in Meshy as rigid head pieces (no deforming clothes):
  about 6 hair styles, 4 beards, 6 hats, matching the villagers' style. They
  land in `game/art/meshy/wear/` with an attach note per piece.
- You define the attach spec (head bone socket, per-body offset/scale so a hat
  fits a big head and a small one) and tell Claude in the PR what you need.
- Hair must tint to any hair color; hats must not clip hair or ears.
- Clothes (shirts, coats, dresses) are NOT in P1. They need proper weight
  transfer and come later.

## Done when (each PR)
1. Nick can try it in 5 minutes (say exactly what to press).
2. Full test suite green, plus the lineup clipping checks.
3. PR has the contact sheet / short video. Videos stay out of the repo.
4. One review pass from Claude (AGENTS.md), then merge.
