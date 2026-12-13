# Outfit catalog

261 named outfits in 13 categories, planned by Claude for Nick (2026-12-13). Nick reviews and marks up the readable copy (Claude Doc "Hazelett Village outfit catalog"); this folder is the machine copy ChatGPT builds from. If the two disagree, Nick's latest word in the doc wins and Claude updates these files.

- `catalog.json`: `{version, slots, categories[{key,name,blurb,count}], outfits[...]}`
- `catalog.csv`: the same outfits, one row each.

## Fields

| Field | Meaning |
|---|---|
| `id` | `<category key>_<nn>`, stable; never reuse an id |
| `name` | Display name (original, never copied from another game) |
| `category` | One of the 13 categories |
| `rarity` | Common, Uncommon, Rare, Epic, Legendary, Unique (red box only) |
| `source` | Starter, Clothier, Smith, Shop, Quest, Run drop, Festival, Hearth level, Balloonist, Red box |
| `chapter` | Earliest story chapter it can appear in. `RL25` = run level 25+ (red box rule) |
| `boots`, `pants`, `shirt`, `gloves` | Required on every outfit |
| `scarf`, `head`, `jewelry` | Optional (empty = none) |
| `extra` | Optional outerwear/back/belt piece: cloak, coat, apron, cape, sash, tail, wings. Most flowing cloth lives here |
| `look` | One-line vibe for the art pass |
| `flow` | Pieces worth cloth physics (empty = rigid only) |
| `glow` | What lights up while casting or at night (empty = no glow) |

## Rules for building

- Every piece gets 2-3 dye zones (bible: player equipment). Look and stats are separate (wardrobe), so these are looks first.
- Magic glow colors: Destruction ember-orange, Summoning pale spirit-blue, Wild leaf-green/petals, Trickery purple sparkles + glitchy afterimages.
- Magic outfits never appear before chapter 11 (Ambrose). Red box uniques never before run level 25.
- Showcase order for physics/glow tests: Windmesa Rider, Longcoat Drifter, Maypole Ribbons, Hollow Reaper, Bladedancer's Lamellar, Moth Night-Wing, the four school apprentice sets, Hearthstone Plate, Stargazer's Loft, Echo Weaver, Galaxy Mantle, Timestop Regent. Stress test later: Thousand-Thread Robe.
- No Meshy credits get spent on outfits without Nick's OK on a credit estimate first.
