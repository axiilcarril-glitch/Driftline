# Driftline Merchants Implementation Plan (plan 3)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** While fishing, Driftline notices Mari/Jester in the chat, alerts, and (if enabled) teleports to Mari, buys the owner's wishlist within limits, then walks back to fishing on its own.

**Architecture:** Pure logic in `DriftlineCore` (chat parsing, arrival de-duplication, merchant config, purchase planner, HUD currency and shop-screen readers on OCR boxes, the search-walk generator), each checked. The app target adds the chat peek, the merchant visit flow and the return search, run by `FishingRunner` between fishing cycles (never during a reel).

**Tech Stack:** Swift 6, Vision OCR (existing `TextReader`), CGEvent via `InputPoster`, SwiftUI.

**Spec:** `docs/superpowers/specs/2026-12-01-merchants-design.md`

## Global Constraints

- In scope: **Mari** (travel + buy) and alerts for **Mari and Jester**. Jester buy/sell UI is saved in config but not executed (needs recordings). No Rin.
- Chat line format: `[Merchant]: <Name> has arrived on the island.`
- Chat is revealed by moving the pointer over the chat area **every 20 s**, only between fishing steps, never during a reel.
- **Once a merchant is detected, no further checks for that merchant for 180 s** (owner: never spam the teleporter while the merchant is still there). Also no chat checks at all during a visit.
- Merchant Teleporter: unlimited; **3 tries per visit** for Talk/Open, then give up + alert.
- Session = one Start→Stop; counters reset at Start. **Max** = as much as stock and the coin minimum allow.
- Never buy below the owner's coin minimum; never buy items not on the wishlist.
- Return search: reset → W 2 s → turn with ← or → → W + jump in 1 s legs, checking for the Fish panel after each leg; 30 s per attempt; up to **20 resets**; each attempt different.
- New allowed keys: ← (123), → (124), M (46), digits 0–9 (29,18,19,20,21,23,22,26,28,25), Delete (51). Still no modifiers or Q.
- All clicks target text/buttons found by OCR in the current frame.

## Review Focus

1. **Merchant line still visible on the next peek** → handled once (180 s suppression). Test in Task 2.
2. **Coins near the minimum** → buys only what keeps coins ≥ minimum; 0 if even one would cross it. Test in Task 4.
3. **OCR reads digits with separators/typos** ("559,887", "1.000", "Stock Left: 25", "Stock Left 0") → parsed correctly or rejected (never a wrong big number). Test in Task 5.
4. **Shop closes or merchant leaves mid-purchase** (shop text gone) → stop buying, close, return; no blind clicks. Test in Task 6.
5. **Search walk never finds the panel** → stops after 20 resets with an alert; never loops forever. Test in Task 7.

---

### Task 1: New game keys
**Files:** Modify `Sources/DriftlineCore/Input/GameKey.swift`; Test `Sources/checks/InputChecks.swift`
- Produces: `GameKey` cases `left, right, m, d0…d9, delete` with the key codes above; `static func digits(_ n: Int) -> [GameKey]`.
- [ ] Failing checks: codes match; `digits(205) == [.d2,.d0,.d5]`; still no modifier/Q codes. → implement → PASS → commit `feat(core): arrow, digit, M and delete keys`.

### Task 2: Chat merchant detection with suppression
**Files:** Create `Sources/DriftlineCore/Merchants/MerchantChat.swift`; Test `Sources/checks/MerchantChecks.swift`
- Produces: `enum Merchant: String, Codable, CaseIterable, Sendable { case mari = "Mari", jester = "Jester" }`;
  `enum MerchantChat { static func arrivals(in texts: [String]) -> [Merchant] }` (matches "has arrived on the island", tolerant of OCR "o/a" and "[Merchant]:" prefix; Rin and unknown names ignored);
  `struct MerchantWatch: Sendable { init(suppressSeconds: Double = 180); mutating func shouldHandle(_ m: Merchant, at: Double) -> Bool }`.
- [ ] Failing checks: "[Merchant]: Mari has arrived on the island." → [.mari]; "Jester hos orrived on the islond" → [.jester]; "Rin has arrived…" → []; watch: Mari at 0 → true, Mari at 60 → false, Mari at 181 → true, Jester at 60 → true. → implement → PASS → commit.

### Task 3: Merchant config
**Files:** Create `Sources/DriftlineCore/Merchants/MerchantConfig.swift`; Modify `AppConfig.swift`; Test `MerchantChecks.swift`
- Produces: `struct WishItem: Codable, Equatable, Sendable { var name: String; var max: Bool; var amount: Int }`;
  `struct MerchantConfig: Codable, Equatable, Sendable { var alerts = true; var goToMerchants = false; var minCoins = 0; var mariWishlist: [WishItem] = []; var jesterBuy: [WishItem] = []; var jesterSell: [WishItem] = []; var jesterKeepAtLeast = 0; var minDarkPoints = 0; var returnResets = 20 }` (lenient decode); `AppConfig.merchants`; `enum MerchantCatalog { static let mari: [String]; static let jesterBuy: [String]; static let jesterSell: [String] }` with the spec §5 names.
- [ ] Failing checks: defaults; partial JSON keeps given fields; catalog counts (Mari 15, Jester buy 21, sell 10). → implement → PASS → commit.

### Task 4: Purchase planner
**Files:** Create `Sources/DriftlineCore/Merchants/PurchasePlanner.swift`; Test `MerchantChecks.swift`
- Produces: `enum PurchasePlanner { static func quantity(wish: WishItem, boughtThisSession: Int, stock: Int, unitPrice: Int, coins: Int, minCoins: Int) -> Int }`.
- [ ] Failing checks: wish 10, bought 4, stock 25, price 1000, coins 100_000, min 0 → 6; Max, stock 25, price 1000, coins 10_500, min 0 → 10; coins 10_500, min 10_000 → 0; stock 0 → 0; price 0 → min(stock, remaining). → implement → PASS → commit.

### Task 5: Reading numbers, coins and the shop screen
**Files:** Create `Sources/DriftlineCore/Merchants/ShopReader.swift`; Fixtures `Fixtures/merchant/*.png` (crops of the owner's recording: dialog, shop with 3 different selected items); Test `MerchantChecks.swift`
- Produces: `enum NumberText { static func parse(_ s: String) -> Int? }` (handles `559,887`, `1.000`, `(4,000 Coins)`, rejects mixed garbage);
  `enum HUD { static func coins(texts: [TextBox]) -> Int? }` (lowest number box in the bottom-left quarter);
  `struct ShopScreen: Equatable, Sendable { var merchant: Merchant; var selected: String; var stockLeft: Int?; var unitPrice: Int?; var slots: [TextBox]; var purchase: CGPoint?; var quantityField: CGPoint?; var close: CGPoint? }`;
  `enum ShopReader { static func read(_ texts: [TextBox]) -> ShopScreen? }` (title "<Name>'s Shop"; slots = the 5 boxes on the lowest row under "Purchase"; close = title-relative like result windows);
  `enum DialogReader { static func openButton(_ texts: [TextBox]) -> CGPoint? }` ("Open").
- [ ] Failing checks: number cases; on fixtures (via `TextReader`): shop → merchant .mari, 5 slots incl. "Lucky Potion", stockLeft and price read; dialog → Open button found; non-shop frame → nil. → implement → PASS → commit.

### Task 6: Visit flow (state machine)
**Files:** Create `Sources/DriftlineCore/Merchants/MerchantVisit.swift`; Test `MerchantChecks.swift`
- The inventory opens on the **Gears** tab: click the **Items** tab (found by OCR) before searching (owner).
- Produces: `enum VisitStep: Equatable { case openInventory, itemsTab, searchTeleporter, useTeleporter, talk, open, shop, done(String), giveUp(String) }`; `struct MerchantVisit: Sendable { init(maxTries: Int = 3); mutating func next(seen: VisitObservation, nowMs: Int) -> VisitCommand }` with observations (inventoryOpen(itemsTab: CGPoint?), itemsTabActive, teleporterTile(CGPoint), useButton(CGPoint), talkPrompt, openButton(CGPoint), shop(ShopScreen), nothing) and commands (click(CGPoint), hoverInventoryIcons, type([GameKey]), press(GameKey), buy(slot: CGPoint, quantity: Int), close(CGPoint), wait(Int), finished(summary), giveUp(reason)).
- After teleport, if no "Talk" prompt: command `turnCamera(.right, ms: 150)` and look again, up to 24 steps (one full turn), then re-teleport (owner).
- [ ] Failing checks: inventory open on Gears → click Items tab before typing; no Talk after teleport → turnCamera steps until Talk seen, then press E; 24 steps without Talk → teleport again; happy path to shop; shop → buys wishlist slots via planner, then close, then `finished`; shop disappears mid-buy → no further clicks, `finished` with partial summary; Talk/Open not seen 3 times → `giveUp`. → implement → PASS → commit.

### Task 7: Search walk generator
**Files:** Create `Sources/DriftlineCore/Navigation/SearchWalk.swift`; Test `Sources/checks/SearchWalkChecks.swift`
- Produces: `struct SearchAttempt: Equatable, Sendable { var turnKey: GameKey; var turnMs: Int }`; `enum SearchWalk { static func attempts(count: Int) -> [SearchAttempt] }` (distinct, alternating ← / →, turn 150–1500 ms spread); `static let straightMs = 2000, legMs = 1000, attemptMs = 30_000`.
- [ ] Failing checks: 20 attempts all distinct; both keys used; every turnMs in 150…1500. → implement → PASS → commit.

### Task 8: App wiring, Merchants tab, install
**Files:** Create `Sources/Driftline/Features/MerchantRunner.swift`, `Sources/Driftline/UI/MerchantsView.swift`; Modify `FishingRunner.swift`, `MainWindow.swift`, `AppModel.swift`
- Chat peek every 20 s between fishing steps (hover chat area x 0.02–0.30, y 0.08–0.30 of the window; OCR that region; pointer back). On arrival: alert (Mac + Discord); if `goToMerchants` and merchant == .mari → visit (Task 6) → return search (Task 7 + Esc/R reset, Fish-panel check after each leg) → resume fishing. Session counters reset at Start.
- Merchants tab: alerts toggle, "Go to merchants (needs Merchant Controller pass)", coin minimum, Mari wishlist (pick from catalog or type a name; amount or Max), Jester sections (saved, marked "coming soon").
- [ ] `swift build`; `swift run checks` all PASS; `scripts/check-secrets.sh --all`; `scripts/build-app.sh --release --local --install`; owner test: Mari arrival alert; visit buys wishlist and respects minimum; walks back and fishes. Commit `feat(app): merchants`.
