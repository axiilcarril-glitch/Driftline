import CoreGraphics
import Foundation
import DriftlineCore

@MainActor
func merchantChecks(_ t: CheckRunner) {
    t.run("merchant chat") {
        t.check("Mari line", MerchantChat.arrivals(in: ["[Merchant]: Mari has arrived on the island."]) == [.mari])
        t.check("OCR typos", MerchantChat.arrivals(in: ["[Merchont]: Jester hos orrived on the islond."]) == [.jester])
        t.check("Rin announced (owner 2026-12-02)", MerchantChat.arrivals(in: ["[Merchant]: Rin has arrived on the island."]) == [.rin])
        t.check("unrelated chat ignored", MerchantChat.arrivals(in: ["[Tip]: Merchants appear periodically on the map."]).isEmpty)
        let mari = "[Merchant]: Mari has arrived on the island.", jester = "[Merchant]: Jester has arrived on the island."
        var w = MerchantWatch()
        _ = w.newArrivals(in: ["hi"], at: 0)
        let r = [w.newArrivals(in: ["hi", mari], at: 20), w.newArrivals(in: ["hi", mari, jester], at: 600)]
        t.check("after a merchant, nothing for 15 min (next merchant ≥ 15 min later)", r == [[.mari], []], "\(r)")
        t.check("cooling down right after a merchant", w.isCoolingDown(at: 100))
        t.check("not cooling down 15 min later", !w.isCoolingDown(at: 921))
    }
    t.run("merchant config") {
        let c = MerchantConfig()
        t.check("defaults", c.alerts && !c.goToMerchants && c.minCoins == 0 && c.mariWishlist.isEmpty && c.returnResets == 20)
        let p = try JSONDecoder().decode(MerchantConfig.self, from: Data(#"{"minCoins": 50000, "mariWishlist":[{"name":"Lucky Potion","max":false,"amount":10}]}"#.utf8))
        t.check("partial json", p.minCoins == 50000 && p.mariWishlist.first?.amount == 10 && p.alerts && p.returnResets == 20)
        t.check("catalog sizes", MerchantCatalog.mari.count == 15 && MerchantCatalog.jesterBuy.count == 19 && MerchantCatalog.jesterSell.count == 10)
        t.check("app config holds merchants", AppConfig().merchants == MerchantConfig())
    }
    t.run("purchase planner") {
        let ten = WishItem(name: "Lucky Potion", max: false, amount: 10), mx = WishItem(name: "Lucky Potion", max: true, amount: 0)
        t.check("remaining wish", PurchasePlanner.quantity(wish: ten, boughtThisSession: 4, stock: 25, unitPrice: 1000, coins: 100_000, minCoins: 0) == 6)
        t.check("max limited by coins", PurchasePlanner.quantity(wish: mx, boughtThisSession: 0, stock: 25, unitPrice: 1000, coins: 10_500, minCoins: 0) == 10)
        t.check("minimum respected", PurchasePlanner.quantity(wish: mx, boughtThisSession: 0, stock: 25, unitPrice: 1000, coins: 10_500, minCoins: 10_000) == 0)
        t.check("partial within minimum", PurchasePlanner.quantity(wish: mx, boughtThisSession: 0, stock: 25, unitPrice: 1000, coins: 15_000, minCoins: 10_000) == 5)
        t.check("no stock", PurchasePlanner.quantity(wish: ten, boughtThisSession: 0, stock: 0, unitPrice: 1000, coins: 100_000, minCoins: 0) == 0)
        t.check("wish already met", PurchasePlanner.quantity(wish: ten, boughtThisSession: 10, stock: 5, unitPrice: 1, coins: 100, minCoins: 0) == 0)
    }
}

@MainActor
func shopReaderChecks(_ t: CheckRunner) {
    t.run("numbers") {
        t.check("comma thousands", NumberText.parse("559,887") == 559_887)
        t.check("dot thousands", NumberText.parse("1.000") == 1000)
        t.check("inside text", NumberText.parse("Purchase for (4,000 Coins)") == 4000)
        t.check("stock", NumberText.parse("Stock Left: 25") == 25 && NumberText.parse("Stock Left 0") == 0)
        t.check("garbage rejected", NumberText.parse("Roll") == nil)
        let hud = [TextBox(text: "987", rect: CGRect(x: 0.01, y: 0.88, width: 0.04, height: 0.02)),
                   TextBox(text: "254", rect: CGRect(x: 0.01, y: 0.915, width: 0.04, height: 0.02)),
                   TextBox(text: "559,887", rect: CGRect(x: 0.01, y: 0.95, width: 0.06, height: 0.02)),
                   TextBox(text: "Roll", rect: CGRect(x: 0.45, y: 0.95, width: 0.05, height: 0.03))]
        t.check("coins = lowest number at bottom-left", HUD.coins(texts: hud) == 559_887)
    }
    t.run("shop screen") {
        func read(_ name: String) throws -> ShopScreen? { ShopReader.read(try TextReader.read(Fixtures.cgImage(name, folder: "merchant"))) }
        let s1 = try read("shop-1")
        t.check("shop-1: Mari, Lucky Potion, stock 25, 1,000 coins",
                s1?.merchant == .mari && s1?.selected == "Lucky Potion" && s1?.stockLeft == 25 && s1?.unitPrice == 1000, "\(String(describing: s1))")
        t.check("shop-1: 5 slots incl. Fortune Spoid I", s1?.slots.count == 5 && (s1?.slots.contains { $0.text.contains("Fortune Spoid") } ?? false),
                "\(s1?.slots.map(\.text) ?? [])")
        t.check("shop-1: purchase, quantity and close found", s1?.purchase != nil && s1?.quantityField != nil && s1?.close.map { $0.x > 0.85 && $0.y < 0.3 } == true,
                "\(String(describing: s1?.close))")
        let s2 = try read("shop-2")
        t.check("shop-2: Mixed Potion, stock 1, 3,000 coins", s2?.selected == "Mixed Potion" && s2?.stockLeft == 1 && s2?.unitPrice == 3000, "\(String(describing: s2))")
        let s3 = try read("shop-3")
        t.check("shop-3: stock 24 after one purchase", s3?.stockLeft == 24, "\(String(describing: s3?.stockLeft))")
        let d = DialogReader.openButton(try TextReader.read(Fixtures.cgImage("dialog", folder: "merchant")))
        t.check("dialog: Open button on the left", d.map { $0.x < 0.35 && $0.y > 0.5 } ?? false, "\(String(describing: d))")
        t.check("fishing frame is not a shop", ShopReader.read(try TextReader.read(Fixtures.cgImage("waiting-1"))) == nil)
    }
}

@MainActor
func itemNameChecks(_ t: CheckRunner) {
    t.run("item names") {
        func name(_ line: String) -> String {
            let title = TextBox(text: "Mori's Shop", rect: CGRect(x: 0.4, y: 0.1, width: 0.1, height: 0.03))
            return ShopReader.read([title, TextBox(text: line, rect: CGRect(x: 0.3, y: 0.2, width: 0.3, height: 0.03))])?.selected ?? "nil"
        }
        t.check("keeps the roman numeral", name("Fortune Spoid I | Uncommon") == "Fortune Spoid I", name("Fortune Spoid I | Uncommon"))
        t.check("separator read as I", name("Lucky Potion I Uncommon") == "Lucky Potion", name("Lucky Potion I Uncommon"))
        t.check("separator dropped", name("Mixed Potion Uncommon") == "Mixed Potion", name("Mixed Potion Uncommon"))
    }
}

@MainActor
func chatHistoryChecks(_ t: CheckRunner) {
    t.run("old chat announcements") {
        var w = MerchantWatch()
        let old = ["[Merchant]: Mari has arrived on the island.", "[Tip]: Thank you so much for playing our game!"]
        t.check("announcement already in the chat at Start is ignored", w.newArrivals(in: old, at: 0).isEmpty)
        t.check("same old line later is still ignored", w.newArrivals(in: old, at: 30).isEmpty)
        let fresh = old + ["[Merchant]: Jester has arrived on the island."]
        t.check("a new announcement is reported", w.newArrivals(in: fresh, at: 60) == [.jester])
        t.check("and only once", w.newArrivals(in: fresh, at: 63).isEmpty)
    }
}

@MainActor
func leaveTimerChecks(_ t: CheckRunner) {
    t.run("merchant leave timer") {
        t.check("reads 'Leaves in 00m 55s'", MerchantChat.leavesIn(["Leoves in 00m 55s"]) == 55)
        t.check("reads '02m 15s'", MerchantChat.leavesIn(["Leaves in 02m 15s"]) == 135)
        var w = MerchantWatch()
        _ = w.newArrivals(in: ["[Merchant]: Mari has arrived on the island."], at: 0)
        w.merchantLeaves(inSeconds: 150, at: 30)          // seen at t=30: leaves at t=180
        t.check("15 min counted from when the merchant leaves", w.isCoolingDown(at: 1000) && !w.isCoolingDown(at: 1081))
    }
}

/// Owner 2026-12-02: Rin's arrival must reach Discord too, even though Driftline doesn't visit her.
@MainActor
func rinChecks(_ t: CheckRunner) {
    t.run("Rin is announced, never confused") {
        t.check("Rin arrives", MerchantChat.arrivals(in: ["[Merchant]: Rin has arrived on the island!!"]) == [.rin])
        t.check("OCR spelling", MerchantChat.arrivals(in: ["[Merchont]: Rin hos orrived on the islond!!"]) == [.rin])
        t.check("'rin' inside another word isn't Rin", MerchantChat.arrivals(in: ["[Merchant]: Mari has arrived on the island, bring coins"]) == [.mari])
    }
}

/// Owner 2026-12-02 10:14: after a Mari visit the inventory and Mari's dialog stayed open, the Fish
/// button did nothing for 20 minutes and the run ended.
@MainActor
func leftoverWindowChecks(_ t: CheckRunner) {
    t.run("leftover windows after a visit") {
        func find(_ n: String) throws -> LeftoverWindow? { LeftoverWindow.find(try TextReader.read(Fixtures.cgImage(n, folder: "merchant"))) }
        if case .merchantDialog(let leave)? = try find("dialog") {
            t.check("Mari's dialog: clicks Leave (right side, button row)", leave.x > 0.7 && leave.y > 0.6 && leave.y < 0.75)
        } else { t.check("Mari's dialog is found", false) }
        if case .inventory? = try find("inventory-open") { t.check("open inventory is found", true) }
        else { t.check("open inventory is found", false) }
        t.check("the shop alone is not a leftover dialog", try find("shop-1").map { if case .merchantDialog = $0 { return false }; return true } ?? true)
        let fishing = [TextBox(text: "Fishing", rect: CGRect(x: 0.4, y: 0.7, width: 0.1, height: 0.03)),
                       TextBox(text: "Fish", rect: CGRect(x: 0.42, y: 0.77, width: 0.04, height: 0.03))]
        t.check("the fishing panel alone: nothing to close", LeftoverWindow.find(fishing) == nil)
    }
    t.run("Fish clicked again and again without casting") {
        var w = CastWatch()
        t.check("1st and 2nd cast clicks: keep trying", !w.cast() && !w.cast())
        t.check("3rd in a row: look for a window in the way", w.cast())
        t.check("starts counting again after that", !w.cast())
        var v = CastWatch(); _ = v.cast(); _ = v.cast(); v.progressed()
        t.check("a real cast resets the count", !v.cast() && !v.cast())
    }
}

/// Owner 2026-12-02 13:05: merchants were missed (the chat was read only while waiting for a bite,
/// gaps of 10-15 min). Now: once each time the Fish button comes back, after a minigame.
@MainActor
func peekAfterCatchChecks(_ t: CheckRunner) {
    t.run("the chat is read once each time the Fish button comes back") {
        var g = CatchPeekGate()
        t.check("first Fish button of the run: read", g.shouldPeek(atFishButton: true))
        t.check("still the Fish button: not again", !g.shouldPeek(atFishButton: true))
        t.check("waiting for a bite: no", !g.shouldPeek(atFishButton: false))
        t.check("reeling: no", !g.shouldPeek(atFishButton: false))
        t.check("Fish button back after the minigame: read", g.shouldPeek(atFishButton: true))
        t.check("and only once", !g.shouldPeek(atFishButton: true))
    }
}

/// Owner 2026-12-02 12:29: an old "Mari has arrived" was taken for a new one (OCR read "[Merchantj:" the
/// second time, so the line wasn't recognised) and Driftline left fishing for nothing.
@MainActor
func oldAnnouncementChecks(_ t: CheckRunner) {
    t.run("an old announcement misread differently isn't a new merchant") {
        let mari = "[Merchant]: Mari has arrived on the island..."
        var w = MerchantWatch()
        _ = w.newArrivals(in: ["[Tip]: Craft better gear", mari, "[Tip]: Merchants appear periodically"], at: 0)
        t.check("bracket misread: not new", w.newArrivals(in: ["[Merchantj: Mari has arrived on the island...",
                                                              "[Tip]: Merchants appear periodically", "[Snowy]: White snow"], at: 10).isEmpty)
        var v = MerchantWatch()
        _ = v.newArrivals(in: ["[Tip]: Craft better gear", mari, "[Tip]: Merchants appear periodically"], at: 0)
        t.check("nothing else recognised, same Mari line: not new",
                v.newArrivals(in: ["lerchant]: Mari has arrived on the islond...", "[Rainy]: Strong winds", "[Tip]: Thank you"], at: 10).isEmpty)
        var g = MerchantWatch()
        _ = g.newArrivals(in: ["[Tip]: Craft better gear", "[Tip]: Merchants appear periodically"], at: 0)
        t.check("a real new arrival still seen", g.newArrivals(in: ["[Tip]: Craft better gear", "[Tip]: Merchants appear periodically", mari], at: 10) == [.mari])
        var h = MerchantWatch()
        _ = h.newArrivals(in: ["[Tip]: one", mari, "[Tip]: two"], at: 0)
        t.check("a second Mari line below the first: new",
                h.newArrivals(in: [mari, "[Tip]: two", "[Snowy]: snow", mari], at: 2_000) == [.mari])
    }
}

/// Owner 2026-12-02 12:29: no teleporter in the inventory, the visit waited 2 minutes.
@MainActor
func noTeleporterChecks(_ t: CheckRunner) {
    t.run("searched the inventory, no teleporter: give up quickly") {
        var v = MerchantVisit(wishlist: [], bought: [:], minCoins: 0)
        t.check("opens the inventory", v.next(.nothing, nowMs: 0) == .openInventory)
        let search = CGPoint(x: 0.4, y: 0.37)
        let inv = VisitObservation.inventory(itemsTab: nil, searchField: search, teleporter: nil, useButton: nil, itemsActive: true)
        t.check("clicks search", v.next(inv, nowMs: 1_000) == .click(search))
        t.check("types", v.next(inv, nowMs: 2_000) == .type([.m, .e, .r]))
        t.check("waits a little", v.next(inv, nowMs: 5_000) == .wait(300))
        t.check("nothing found after a while: no merchant", v.next(inv, nowMs: 13_000) == .noMerchant)
    }
}

/// Owner 2026-12-02: walking back to the spot took up to 10 tries (37 s each). The way that worked last
/// time is tried first, and remembered.
@MainActor
func learnedReturnChecks(_ t: CheckRunner) {
    t.run("walk back: the way that worked last time first") {
        let plain = SearchWalk.attempts(count: 5)
        let won = SearchAttempt(turnKey: .left, turnMs: 700)
        let a = SearchWalk.attempts(count: 5, first: won)
        t.check("it goes first", a.first == won)
        t.check("not tried twice, same count", a.count == 5 && a.filter { $0 == won }.count == 1)
        t.check("no hint: unchanged", SearchWalk.attempts(count: 5, first: nil) == plain)
        var cfg = MerchantConfig()
        t.check("nothing remembered at first", cfg.returnHint == nil)
        cfg.returnHint = won
        t.check("remembered", cfg.returnHint == won)
        let back = try? JSONDecoder().decode(MerchantConfig.self, from: JSONEncoder().encode(cfg))
        t.check("kept across restarts", back?.returnHint == won)
    }
}

/// Owner 2026-12-02 16:31: Mari came while the search bar still read "controller" (left by the potions): no
/// search field was read, and the visit sat on the open inventory for 2 minutes.
@MainActor
func stuckInventoryChecks(_ t: CheckRunner) {
    t.run("inventory open, nothing usable read: give up after 15 s") {
        var v = MerchantVisit(wishlist: [], bought: [:], minCoins: 0)
        _ = v.next(.nothing, nowMs: 0)
        let inv = VisitObservation.inventory(itemsTab: nil, searchField: nil, teleporter: nil, useButton: nil, itemsActive: true)
        t.check("waits at first", v.next(inv, nowMs: 2_000) == .wait(300))
        t.check("15 s with nothing to click: no merchant (not 2 minutes)", v.next(inv, nowMs: 16_000) == .noMerchant)
    }
}

/// Owner 2026-12-02 18:08: the remembered turn (right 1100 ms) failed, "left 150 ms" worked after 10 tries.
/// Roblox seems to respawn at a few different spots: the last few turns that worked are all tried first.
@MainActor
func severalReturnHintsChecks(_ t: CheckRunner) {
    t.run("walk back: the last few turns that worked, first") {
        let r1100 = SearchAttempt(turnKey: .right, turnMs: 1100), l150 = SearchAttempt(turnKey: .left, turnMs: 150)
        var hints = SearchWalk.remember(r1100, in: [])
        hints = SearchWalk.remember(l150, in: hints)
        t.check("newest first", hints == [l150, r1100])
        t.check("worked again: moves to the front, not twice", SearchWalk.remember(r1100, in: hints) == [r1100, l150])
        var many: [SearchAttempt] = []
        for ms in [100, 200, 300, 400, 500, 600] { many = SearchWalk.remember(SearchAttempt(turnKey: .left, turnMs: ms), in: many) }
        t.check("4 kept at most", many.count == 4)
        let a = SearchWalk.attempts(count: 10, firsts: [l150, r1100])
        t.check("both tried first", Array(a.prefix(2)) == [l150, r1100])
        t.check("same count, none twice", a.count == 10 && Set(a.map { "\($0.turnKey)\($0.turnMs)" }).count == 10)
        var cfg = MerchantConfig(); cfg.returnHints = [l150, r1100]
        let back = try? JSONDecoder().decode(MerchantConfig.self, from: JSONEncoder().encode(cfg))
        t.check("saved in the settings", back?.returnHints == [l150, r1100])
        let old = try? JSONDecoder().decode(MerchantConfig.self, from: Data(#"{"returnHint":{"turnKey":"left","turnMs":150}}"#.utf8))
        t.check("the single remembered turn of 0.2.5 is kept", old?.returnHints == [l150])
    }
}
