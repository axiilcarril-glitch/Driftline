# Biome potions — notes for the next session (2026-12-01)

Not a design yet: the owner's answers so far, the open questions, and the potion catalog.

## Owner's answers
- **Trigger biomes:** Glitched, Dreamspace, Radiant Forest, Cyberspace (one checkbox each).
- **Potions the owner uses:** Oblivion, Heavenly, Godlike, Bound, "Rose" = Miracle rose, Warp, Transcendent.
- **Flow (owner):** open the inventory, look which of those potions are there, use the ones chosen. The user
  chooses which potions are used and a limit.
- **Fishing stops** when one of these biomes arrives (Exit the fishing panel, use the potions).

## Owner's answers, second round (2026-12-01, after the usage reset)
- **Biome ends:** resume fishing on its own (walk back to the spot, like after a merchant).
- **Limit:** reserve only: use every ticked potion, but always keep Y of each in stock.
- **"Rose":** the owner means **"Miracle rose"** (not in the bloxodes potion list; check its exact in-game name
  and whether it sits in the Potion section).

## Still needed
- Screenshot: inventory → Items → Potion section (exact names, incl. Miracle rose) and the Use screen with its
  quantity field.

## Already in Driftline
- Biome detection from the Roblox log (BiomeAlerts / BloxstrapParser → `model.currentBiome`), never checked
  live. The game also shows the biome bottom-left ("[STARFALL]"): a second source by OCR.
- Using an inventory item: inventory → Items → search → select → Use (Merchant Teleporter flow, MerchantVisit).

## Potion catalog
Source: the bloxodes wiki page "All 49 Sol's RNG potions", updated 2026-11-17 (read 2026-12-01). A cross-check
on the solrng wiki disagrees almost everywhere and looks unreliable. Verify names in game before relying on them.

**The owner's potions (exact names on bloxodes):**

| Name | Effect | Lasts |
|---|---|---|
| Oblivion Potion | +60,000,000 % luck | next 1 roll |
| Heavenly Potion | +15,000,000 % luck (effect named "Heavenly Potion II") | 1 roll |
| Heavenly Potion I | +1,500,000 % luck (listed as unobtainable) | 1 roll |
| Godlike Potion | +40,000,000 % luck | 1 roll |
| Potion of Bound | +5,000,000 % luck | 1 roll |
| Warp Potion | rolling cooldown instant | next 2,000 rolls |
| Transcendent Potion | no rolling cooldown | 20,000 rolls |

**All other potions listed (49 in total):**
- One roll: Popping Potion, Potion of the Dune, Red Moon Potion I, Red Moon Potion II, Tutorial Potion,
  Tear of the Goddess (event, ended), Void Heart.
- Roll count: Tidal Shifter Potion (event, unobtainable).
- Timed: Huge Fortune Potion I, Fortune Spoid I–III, Gladiator Potion, Lucky Potion, Lucky Potion L,
  Lucky Potion XL, Mixed Potion, Sizemax Potion, Sizemin Potion, Speed Potion, Speed Potion L, Speed Potion XL,
  Strange Potion I, Strange Potion II, Universe Potion I, Raid Potion, Forbidden Potion I–III (Limbo only),
  Fortune Potion I–III, Godly Potion (Zeus), Godly Potion (Poseidon), Godly Potion (Hades), Haste Potion I–III,
  Jewelry Potion, Zombie Potion, Diver Potion, Rage Potion.
