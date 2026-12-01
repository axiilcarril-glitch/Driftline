# Merchants + Return to Fishing — Design

Date: 2026-12-01 · Builds on `2026-11-30-sols-rng-macro-design.md` (fishing in place works and is merged).

## 1. Intent and why

While Driftline fishes AFK, merchants spawn for about a minute. The owner wants Driftline to:
go to the merchant, buy what *they* chose (and, for Jester, sell what they chose), then get back to
fishing on its own — all without the owner present. Each merchant's stock is random every visit,
so choices are a wishlist, not a fixed order. MacScope offered similar settings; Driftline should be
at least as configurable but reliable.

## 2. Goals

1. **Detect** a merchant arrival from the game's chat line
   `[Merchant]: <Name> has arrived on the island.` — merchants in scope: **Mari** and **Jester**.
2. **Travel** with the in-game **Merchant Teleporter** (requires the owner's *Merchant Controller*
   game pass): open inventory → Items → use Merchant Teleporter → **E** (Talk) → **Open**.
3. **Buy** from the shop's 5 slots only items on the owner's wishlist for that merchant, up to a
   **per-session total** per item (a number or **Max**), never letting a currency go **below a
   minimum** the owner sets (Coins for Mari, Dark Points for Jester).
4. **Sell to Jester** (Exchange) the items the owner chose, each with a per-session limit or **Max**,
   to earn Dark Points.
5. **Return to fishing**: reset, then a **search walk** until the Fish button appears (§6).
6. Alerts (macOS + Discord, existing) for: merchant arrived, bought/sold summary, gave up.

## 3. Non-goals

- **Rin** (talisman questline — a different case).
- Captain Flarg (fish sell/shop) — later.
- Merchant detection without the chat (Roblox log has no merchant lines — checked).
- Recorded routes (spawn points vary — proven unreliable).

## 4. Anti-goals

- Spending below the owner's minimums, or buying anything not on the wishlist.
- Clicking blind: every click targets text/buttons found on screen in the current frame.
- Wandering forever: the search has hard limits, then stops and alerts.
- Any input while the owner clicks/types (existing supervisor rule).
- Injection/executors (never).

## 5. Known items (from MacScope's lists; names as shown in game where known)

- **Mari (Coins):** Fortune Spoid I/II/III, Gear A, Gear B, Lucky Penny, Lucky Potion, Lucky
  Potion L, Lucky Potion XL, Mixed Potion, Rainbow Syrup, Speed Potion, Speed Potion L, Speed
  Potion XL, Void Coin.
- **Jester — buy (Dark Points):** Heavenly Potion, Lucky Potion, Merchant Tracker, Oblivion Potion,
  Potion of Bound, Random Potion Sack, Rune of Corruption/Dust/Eclipse/Everything/Frost/Galaxy/
  Hell/Nothing/Rainstorm/Wind, Speed Potion, Stella's Candle, Stella's Star, Strange Potion I/II.
- **Jester — sell (Exchange):** Corruptaine, Eternal Flame, Hour Glass, Icicle, NULL, Piece of Star,
  Rainy Bottle, Stella's Star, Void Coin, Wind Essence.
- The settings UI also accepts **a typed item name** (game updates add items).

## 6. Return-to-fishing search walk (owner's recipe)

Per attempt:
1. Reset (Esc → R), wait for respawn (~3.5 s).
2. Walk **straight (W) for 2 s**.
3. **Turn to one side**: hold **← or →** (camera turn keys) for a varying duration.
4. Walk **straight while jumping**, in **1-second legs**; after each leg stop briefly and look for the
   **Fish** button / Fishing panel. Found → stop walking, resume fishing.
5. Not found within **30 s** → next attempt with a **different side/turn amount** (no two attempts
   alike; cycle through a list of variations).
- Limits: up to **20 resets** for the search (configurable), then stop + alert.
- Arrow keys ← (123) and → (124) are added to the allowed game keys (not modifiers).

## 7. Shop interaction (from the owner's recording)

- Shop window "<Name>'s Shop": selected item shows **name | rarity**, **Stock Left N**, a quantity
  field, **Set to Max**, **Purchase for (X Coins)**; the 5 item slot buttons are along the bottom;
  a close **X** top-right; "Leaves in 00m NNs" timer on screen.
- Read slot labels by OCR; click a wanted slot; read stock and price; type the quantity
  (min(remaining wish, stock, affordable within the minimum)); click Purchase; repeat per slot;
  close with X. Currencies are read from the HUD (bottom-left: Coins, Dark Points counters).
- Jester's sell (Exchange) flow wasn't recorded yet — needs a recording before building that part.

## 8. Approaches

| Approach | Trade-off | Verdict |
|---|---|---|
| Screen-driven (OCR + colour), like fishing | Works windowed, any size; needs recordings of each screen | **Chosen** |
| Fixed click coordinates (FishSol/MacScope style) | Simple but breaks with window size/position | Rejected |

## 9. Open items for the builder
- Exact on-screen layout of the inventory Items tab, the teleporter "Use" button, Jester's shop and
  Exchange screen: from the owner's recordings (Mari's flow is recorded; Jester's is not).
- How Driftline pauses fishing: finish the current reel, then go (never interrupt a minigame).

## 10. Decisions settled during review (builder's calls; owner may override)
- **Order of work:** merchant **detection + alerts** first (useful to everyone, no game pass needed);
  then **Mari** travel/buy (recorded); **Jester** buy/sell only after the owner records Jester's
  shop and Exchange screens. Settings UI shows Jester's sections from the start (saved for later).
- **Without the Merchant Controller pass:** alerts only; "Go to merchants" is a separate toggle, off
  by default.
- **"Session"** = one Start→Stop run. Per-item counters reset at Start. **Max** = buy as much as
  the visit allows (stock and currency minimum), every visit.
- **Selling Max to Jester** = sell all owned except a **keep at least N** floor (default 0).
  Items bought during the session are never sold back in the same session.
- **Chat visibility (owner):** the Roblox chat collapses on its own. Driftline reveals it by moving
  the pointer over the chat area (top-left of the window) **every 20 s** — only between fishing
  steps, never during a reel — reads it, then moves the pointer back. Merchants stay ~1 min, so a
  20 s check never misses one. Each arrival line is handled once (de-duplicated by name + time).
- **Merchant Teleporter (owner):** unlimited uses, no cooldown → if Talk/Open fails, teleport again
  (up to 3 tries per visit), then give up on that visit and alert.
- **Inventory tab (owner):** the inventory opens on **Gears**; click **Items** before searching for
  the Merchant Teleporter.
- **Camera after teleport (owner):** the camera can face away so the "E · Talk" prompt isn't shown.
  If "Talk" isn't visible after teleporting, turn the camera in small steps (→, ~150 ms each),
  checking for "Talk" after each step, up to one full turn; then press E. No "Talk" after a full
  turn → teleport again (counts toward the 3 tries).

- **Chat without hover (owner, supersedes the 20 s hover):** never move the pointer over the chat. The
  chat unfolds by itself when a message arrives; Driftline reads the chat area every 3 s between
  fishing steps (and right after each reel).
- **Rin:** shown in the Merchants tab as *Work in progress*.
- **Chat hover restored (owner, supersedes the no-hover rule):** hover the chat every 20 s while waiting for a bite.

## 11. To do next session (owner notes, 2026-12-01 night)
1. **The Merchant Controller can't be used while actively fishing.** Before teleporting, leave the
   fishing state (e.g. click **Exit** on the waiting panel, or only go when the cast prompt shows).
2. **Checking rhythm:** from Start, check the chat every **20 s until a merchant appears**; then pause
   **15 min counted from the merchant's departure** (Leaves-in timer), then resume 20 s checks.
3. **Starting point in the chat:** at Start, remember the **last chat message** as the starting point
   and ignore everything before it — **except** if that last message *is* a merchant announcement:
   then the merchant is here now → go (teleport).
Later: biome-based automatic potion use.
4. **Reset the starting point after the first merchant:** identical announcement lines can appear
   again later (same text), so once the first merchant has been handled, drop the stored starting
   point/seen lines and rely on the 15 min + Leaves-in timer instead.
5. **No merchant → error message:** using the Merchant Controller when no merchant is present shows an
   error message in game. Read it (OCR), close/ignore the visit, and **resume the previous task**
   (fishing) instead of turning the camera or retrying. Record the exact text from the owner's next
   recording/screenshot.
