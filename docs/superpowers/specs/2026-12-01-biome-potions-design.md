# Biome potions — short design (2026-12-01)

Background, catalog and the owner's answers: `2026-12-01-biome-potions-notes.md`.

## Intent
When a rare biome arrives, use ("pop") the owner's luck potions automatically, then go back to fishing.

## What the owner decided
- Trigger biomes: one checkbox each (Glitched, Dreamspace, Radiant Forest, Cyberspace; others can be added).
- Potions: every potion of the catalog is listed in the biome section (plus Miracle rose), each with
  a number of pops per biome: 1, 2, 3… or **Max**.
- Driftline stops popping a potion when it no longer appears in the inventory search.
- Fishing stops while popping (Exit), and resumes on its own after the biome ends, **on the same spot**
  (owner: no need to change spot). If the Fishing panel isn't back: press E once, then walk back as a last resort.

## How (one sensible way: reuse the Merchant Teleporter flow)
- Biome: the Roblox log (`BiomeAlerts`, existing); the biome name shown bottom-left is a later OCR backup.
- For each ticked potion, in catalog order: inventory → Items → click the search bar → type the name →
  wait for the result tile (name as OCR reads it, "Godly Potion x1") → click the tile → check the left panel
  changed → quantity field "1" → Use → read the tile again. Repeat until the pops are done or the tile is gone.
- Nothing found for a name → skip it (logged).
- Close the inventory (existing X logic), then wait in place until the biome ends, then fish again here.
- Potions come before merchants when both happen.

## Screens (owner's screenshots, Fixtures/potions)
- `search-godly.png`: search "Godly", one tile "Godly Potion x1"; the left panel still shows the previous item
  (Merchant Teleporter) → clicking the tile is required.
- `godly-selected.png`: tile clicked, left panel shows its description; quantity field "1" then "Use".

## Builder's calls (mine, correctable)
- Each pop is quantity 1 + Use, then a re-read, so a vanished tile stops it at once.
- "Godlike" (owner's word) vs "Godly Potion" (game): the list uses the game's names.
- New tab "Potions"; off by default.
- Search word = the longest distinctive word of the name ("bound", "godly"): no space typed. Q is never sent.
- Tile names are read on the tile cut out alone (full-frame OCR misses the small cyan text).
- The selection is confirmed (review 2026-12-01) when, after clicking our tile, the left-panel description is a clearly
  new text (not an OCR variant of the old one, not another potion's learned text), or matches this potion's learned
  text; Godly versions also need their Lord of the Sky/Sea/Hell. Otherwise no Use. Learned texts are kept in the config.
- The quantity field must show a single narrow glyph ("1", read by pixels: OCR misses it) before Use.
- "Pop now" button in the tab, to try it without a biome. Fishing-off mode pops too.
- Biome comes from the Roblox log only for now (never checked live).
