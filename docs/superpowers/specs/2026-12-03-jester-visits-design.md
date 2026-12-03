# Jester visits: exchange, then buy (2026-12-03)

## Why
Jester sells things Mari doesn't (runes, Oblivion Potion, Heavenly Potion), paid for in Dark Points,
which you get by trading him biome items. The owner wants Driftline to do the whole visit by itself.

## What it does
When "Teleport and buy" is on and Jester's arrival shows in the chat, Driftline:
1. teleports to him with the Merchant Teleporter, the same way as for Mari;
2. **Exchange:** clicks "Exchange" in his dialog. In the Item Exchanger it trades each item ticked
   in the Merchants tab, but never goes under that item's "keep at least" number. Driftline gets the
   amount you own from "Set to Max", then types (owned − keep). Every exchangeable item can be
   ticked, Void Coins included (owner: "even trade void coins… put a limit"). Nothing is ticked at
   the start;
3. **Buy:** opens his shop and buys the Jester list like Mari's. Dark Points are read from the HUD's
   middle counter (purple P), and Driftline never lets them drop under "Never go below (Dark Points)".
   The Oblivion Potion is priced in Void Coins; the game refuses the purchase if you don't have enough;
4. closes the windows (the leftover sweep) and goes back to fishing.

## Exchange list (points each, from the Sol's RNG wiki / Rblxguide)
Icicle 1, Wind Essence 1, Rainy Bottle 1, Stella's Star 3, Hour Glass 7, Eternal Flame 13,
Piece of Star 15, Feather Vial 16, Curruptaine 18, NULL? 27, Void Coin 250.

## Saved settings
`merchants.jesterExchange: [name: keepAtLeast]`: a name present means ticked. `jesterBuy` and
`minDarkPoints` already exist.

## Approaches
1. **Extend MerchantVisit with an exchange phase (picked):** one visit, the same teleport and dialog
   code, and an ExchangeReader beside ShopReader.
2. A separate JesterVisit: duplicates the teleport and dialog steps.

## Risks
Jester spawns 10% of the time; the screens are built from the wiki's pictures (shop, Item Exchanger),
not from the owner's game. Untested in game until he comes; the owner watches the first visit.
