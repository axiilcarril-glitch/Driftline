import CoreGraphics
import Foundation
import DriftlineCore

/// Owner 2026-12-03: Driftline visits Jester: exchange the ticked items (never under their "keep at
/// least"), then buy his list with Dark Points. Screens from the wiki's pictures (JesterUi1/JesterUi2).
@MainActor
func jesterChecks(_ t: CheckRunner) {
    func box(_ s: String, _ x: Double, _ y: Double, _ w: Double = 0.08) -> TextBox {
        TextBox(text: s, rect: CGRect(x: x - w / 2, y: y - 0.012, width: w, height: 0.024))
    }

    t.run("Jester: exchange list and settings") {
        let e = MerchantCatalog.jesterExchange
        t.check("11 items", e.count == 11, "\(e.count)")
        t.check("Void Coin 250 points", e.first { $0.name == "Void Coin" }?.points == 250)
        t.check("Curruptaine 18 points (game spelling)", e.first { $0.name == "Curruptaine" }?.points == 18)
        t.check("nothing ticked at first", MerchantConfig().jesterExchange.isEmpty)
        let c = try JSONDecoder().decode(MerchantConfig.self, from: Data(#"{"jesterExchange":{"Void Coin":3,"Icicle":0}}"#.utf8))
        t.check("saved ticks and limits load", c.jesterExchange == ["Void Coin": 3, "Icicle": 0])
    }

    t.run("Jester: Dark Points on the HUD") {
        // Owner's HUD: 9,589 / (P) 5,252 / coins 491,232, top to bottom.
        let hud = [box("9,589", 0.05, 0.905), box("5,252", 0.05, 0.94), box("491,232", 0.05, 0.975), box("Roll", 0.5, 0.95)]
        t.check("Dark Points = the counter just above the coins", HUD.darkPoints(texts: hud) == 5252)
        t.check("coins unchanged", HUD.coins(texts: hud) == 491_232)
        t.check("only coins shown: no points", HUD.darkPoints(texts: [box("491,232", 0.05, 0.975)]) == nil)
    }

    // The Item Exchanger as in the wiki's picture.
    func exchanger(selected: String = "Curruptaine", qty: String = "1") -> [TextBox] {
        [box("Item Exchanger", 0.6, 0.12, 0.15), box(selected, 0.55, 0.2), box("A very deeply Contaminated mineral.", 0.65, 0.24, 0.3),
         box(qty, 0.45, 0.45, 0.02), box("x18 Points in Total", 0.65, 0.45, 0.12), box("Set to Max", 0.8, 0.45),
         box("Exchonge", 0.55, 0.52), box("Curruptaine", 0.42, 0.6), box("Eternal Flame", 0.53, 0.6),
         box("Feather Vial", 0.64, 0.6), box("Hour Glass", 0.75, 0.6), box("Icicle", 0.86, 0.6, 0.05)]
    }

    t.run("Jester: Item Exchanger reader") {
        let s = ExchangeReader.read(exchanger())
        t.check("read", s != nil)
        t.check("selected item", s?.selected == "Curruptaine", "\(String(describing: s?.selected))")
        t.check("quantity shown", s?.quantity == 1)
        t.check("5 items in the row", s?.slots.map(\.text) == ["Curruptaine", "Eternal Flame", "Feather Vial", "Hour Glass", "Icicle"], "\(s?.slots.map(\.text) ?? [])")
        t.check("Exchange, Set to Max and the quantity box found", s?.exchange != nil && s?.setMax != nil && s?.quantityField != nil)
        t.check("Mari's shop is not the exchanger", ExchangeReader.read([box("Mari's Shop", 0.6, 0.12)]) == nil)
        let d = [box("Open", 0.3, 0.88), box("Exchange", 0.45, 0.88), box("Who are you?", 0.6, 0.88), box("Leave", 0.75, 0.88)]
        t.check("Jester's dialog: Exchange button", DialogReader.exchangeButton(d).map { abs($0.x - 0.45) < 0.01 } ?? false)
        t.check("Mari's dialog: no Exchange", DialogReader.exchangeButton([box("Open", 0.3, 0.88), box("Leave", 0.7, 0.88)]) == nil)
    }

    t.run("Jester visit: exchange, then shop") {
        let open = CGPoint(x: 0.3, y: 0.88), exch = CGPoint(x: 0.45, y: 0.88)
        var v = MerchantVisit(wishlist: [], bought: [:], minCoins: 0, exchange: ["Curruptaine": 2, "Icicle": 5])
        t.check("dialog: Exchange first", v.next(.jesterDialog(open: open, exchange: exch), nowMs: 0) == .click(exch))
        let other = ExchangeReader.read(exchanger(selected: "Eternal Flame"))!
        let cur = other.slots[0].center
        t.check("click the ticked item", v.next(.exchanger(other), nowMs: 500) == .click(cur))
        let sel = ExchangeReader.read(exchanger())!
        t.check("selected: Set to Max to learn how many", v.next(.exchanger(sel), nowMs: 1000) == .click(sel.setMax!))
        let maxed = ExchangeReader.read(exchanger(qty: "7"))!
        _ = v.next(.exchanger(maxed), nowMs: 1400)                // first read: wait for a second one
        t.check("own 7, keep 2: exchange 5",
                v.next(.exchanger(maxed), nowMs: 1500) == .buy(quantityField: maxed.quantityField!, quantity: 5, purchase: maxed.exchange!))
        // Set to Max again: 2 left, so the 5 really went.
        t.check("after the trade: Set to Max to see what is left", v.next(.exchanger(sel), nowMs: 1600) == .click(sel.setMax!))
        let left = ExchangeReader.read(exchanger(qty: "2"))!
        t.check("2 left: look twice", v.next(.exchanger(left), nowMs: 1700) == .wait(300))
        let icicle = left
        t.check("then the next ticked item", v.next(.exchanger(icicle), nowMs: 2000) == .click(icicle.slots[4].center))
        let ice = ExchangeReader.read(exchanger(selected: "Icicle"))!
        _ = v.next(.exchanger(ice), nowMs: 2500)                  // Set to Max
        let few = ExchangeReader.read(exchanger(selected: "Icicle", qty: "4"))!
        _ = v.next(.exchanger(few), nowMs: 2800)
        let afterFew = v.next(.exchanger(few), nowMs: 3000)
        t.check("the trade is reported once checked", v.summary.contains("Exchanged 5 × Curruptaine") && !v.summary.contains("confirmed"), v.summary)
        t.check("own 4, keep 5: nothing traded, window closed", afterFew == .click(few.close!), "\(afterFew)")
        t.check("back at the dialog: Open the shop", v.next(.jesterDialog(open: open, exchange: exch), nowMs: 3500) == .click(open))

        var plain = MerchantVisit(wishlist: [], bought: [:], minCoins: 0)
        t.check("nothing ticked: straight to the shop", plain.next(.jesterDialog(open: open, exchange: exch), nowMs: 0) == .click(open))

        var void = MerchantVisit(wishlist: [], bought: [:], minCoins: 0, exchange: ["Void Coin": 0])
        _ = void.next(.jesterDialog(open: open, exchange: exch), nowMs: 0)
        @MainActor func row(_ q: String) -> ExchangeScreen {
            ExchangeReader.read([box("Item Exchanger", 0.6, 0.12, 0.15), box("Void Coin", 0.55, 0.2), box(q, 0.45, 0.45, 0.02),
                                 box("Set to Max", 0.8, 0.45), box("Exchange", 0.55, 0.52), box("Void Coin", 0.42, 0.6)])!
        }
        _ = void.next(.exchanger(row("1")), nowMs: 500)            // already selected: Set to Max
        let vs = row("3")
        _ = void.next(.exchanger(vs), nowMs: 800)
        t.check("Void Coins can be traded too (keep 0 of 3: all 3)",
                void.next(.exchanger(vs), nowMs: 1000) == .buy(quantityField: vs.quantityField!, quantity: 3, purchase: vs.exchange!))
    }
}

@MainActor
func jesterVisitRuleChecks(_ t: CheckRunner) {
    t.run("Jester: when to visit") {
        var c = MerchantConfig()
        t.check("Mari: always", c.shouldVisit(.mari))
        t.check("Jester with nothing to do: no trip", !c.shouldVisit(.jester))
        c.jesterExchange = ["Void Coin": 1]
        t.check("Jester with an exchange tick: go", c.shouldVisit(.jester))
        c.jesterExchange = [:]; c.jesterBuy = [WishItem(name: "Rune of Wind")]
        t.check("Jester with a list: go", c.shouldVisit(.jester))
        t.check("Rin: not yet", !c.shouldVisit(.rin))
    }
}

@MainActor
func exchangerLeftoverChecks(_ t: CheckRunner) {
    t.run("Jester: a forgotten Item Exchanger gets closed") {
        func box(_ s: String, _ x: Double, _ y: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x - 0.04, y: y - 0.012, width: 0.08, height: 0.024)) }
        let ex = [box("Item Exchanger", 0.6, 0.12), box("Icicle", 0.55, 0.2), box("Set to Max", 0.8, 0.45), box("Exchange", 0.55, 0.52), box("Icicle", 0.42, 0.6)]
        if case .exchanger? = LeftoverWindow.find(ex) { t.check("found", true) } else { t.check("found", false, "\(String(describing: LeftoverWindow.find(ex)))") }
    }
}

/// Review 2026-12-03: trades can't be undone, so every doubt means "don't trade".
@MainActor
func jesterSafetyChecks(_ t: CheckRunner) {
    func box(_ s: String, _ x: Double, _ y: Double, _ w: Double = 0.08) -> TextBox {
        TextBox(text: s, rect: CGRect(x: x - w / 2, y: y - 0.012, width: w, height: 0.024))
    }
    func screen(_ sel: String, _ qty: String?, total: String = "x18 Points in Total") -> ExchangeScreen {
        var b = [box("Item Exchanger", 0.6, 0.12, 0.15), box(sel, 0.55, 0.2), box(total, 0.65, 0.45, 0.12),
                 box("Set to Max", 0.8, 0.45), box("Exchange", 0.55, 0.52), box("Curruptaine", 0.42, 0.6), box("Icicle", 0.6, 0.6)]
        if let qty { b.append(box(qty, 0.45, 0.45, 0.02)) }
        return ExchangeReader.read(b)!
    }

    t.run("Jester safety: quantity only left of the points total") {
        let split = ExchangeReader.read([box("Item Exchanger", 0.6, 0.12, 0.15), box("Icicle", 0.55, 0.2), box("126", 0.62, 0.45, 0.03),
                                         box("Points in Total", 0.7, 0.45, 0.1), box("Set to Max", 0.8, 0.45), box("Exchange", 0.55, 0.52)])
        t.check("a split total isn't the quantity", split?.quantity == nil, "\(String(describing: split?.quantity))")
    }

    t.run("Jester safety: Set to Max must be confirmed") {
        // The box still shows 5 (typed for the previous item) and Set to Max didn't change it: skip.
        var v = MerchantVisit(wishlist: [], bought: [:], minCoins: 0, exchange: ["Icicle": 2])
        _ = v.next(.jesterDialog(open: CGPoint(x: 0.3, y: 0.88), exchange: CGPoint(x: 0.45, y: 0.88)), nowMs: 0)
        let stale = screen("Icicle", "5")
        t.check("selected: Set to Max", v.next(.exchanger(stale), nowMs: 100) == .click(stale.setMax!))
        let r1 = v.next(.exchanger(stale), nowMs: 200), r2 = v.next(.exchanger(stale), nowMs: 300)
        t.check("unchanged after Set to Max: never trades", ![r1, r2].contains { if case .buy = $0 { true } else { false } }, "\(r1) \(r2)")

        // Read once at 6 then 7 (still updating): wait for two equal reads.
        var w = MerchantVisit(wishlist: [], bought: [:], minCoins: 0, exchange: ["Icicle": 2])
        _ = w.next(.jesterDialog(open: CGPoint(x: 0.3, y: 0.88), exchange: CGPoint(x: 0.45, y: 0.88)), nowMs: 0)
        _ = w.next(.exchanger(screen("Icicle", "1")), nowMs: 100)
        let first = w.next(.exchanger(screen("Icicle", "6")), nowMs: 200)
        t.check("first read: wait for a second", { if case .buy = first { false } else { true } }(), "\(first)")
        let second = w.next(.exchanger(screen("Icicle", "7")), nowMs: 300)
        t.check("changed: still waiting", { if case .buy = second { false } else { true } }(), "\(second)")
        let s7 = screen("Icicle", "7")
        t.check("same twice: trade 7 − 2", w.next(.exchanger(s7), nowMs: 400) == .buy(quantityField: s7.quantityField!, quantity: 5, purchase: s7.exchange!))
    }

    // Owner 2026-12-25: "Exchanged" was said as soon as Exchange was clicked.
    t.run("Jester: a trade is only reported once it is seen") {
        @MainActor func traded(keep: Int, own: Int) -> MerchantVisit {
            var v = MerchantVisit(wishlist: [], bought: [:], minCoins: 0, exchange: ["Icicle": keep])
            _ = v.next(.jesterDialog(open: CGPoint(x: 0.3, y: 0.88), exchange: CGPoint(x: 0.45, y: 0.88)), nowMs: 0)
            _ = v.next(.exchanger(screen("Icicle", "1")), nowMs: 100)
            _ = v.next(.exchanger(screen("Icicle", "\(own)")), nowMs: 200)
            let c = v.next(.exchanger(screen("Icicle", "\(own)")), nowMs: 300)
            t.check("trades \(own - keep)", { if case .buy(_, own - keep, _) = c { true } else { false } }(), "\(c)")
            return v
        }
        var no = traded(keep: 2, own: 7)
        var trades = 0, last = VisitCommand.wait(0)
        for i in 0..<40 {
            last = no.next(.exchanger(screen("Icicle", "7")), nowMs: 400 + i * 300)
            if case .buy = last { trades += 1 }
            if case .giveUp = last { break }
        }
        t.check("still 7: said, and never traded again", no.summary.contains("Couldn't exchange Icicle") && !no.summary.contains("Exchanged") && trades == 0, no.summary)
        t.check("the X does nothing 8 times: give up", { if case .giveUp = last { true } else { false } }(), "\(last)")

        var all = traded(keep: 0, own: 7)
        let without = ExchangeReader.read([box("Item Exchanger", 0.6, 0.12, 0.15), box("Curruptaine", 0.55, 0.2), box("Set to Max", 0.8, 0.45),
                                           box("Exchange", 0.55, 0.52), box("Curruptaine", 0.42, 0.6)])!
        _ = all.next(.exchanger(without), nowMs: 500); _ = all.next(.exchanger(without), nowMs: 900)
        t.check("all traded: the item is gone", all.summary.contains("Exchanged 7 × Icicle") && !all.summary.contains("confirmed"), all.summary)

        let cut = traded(keep: 0, own: 7)
        t.check("not seen yet: not confirmed", cut.summary.contains("exchange not confirmed: 7 × Icicle"), cut.summary)
    }

    t.run("Jester: Exchange all button") {
        var c = MerchantConfig()
        c.jesterExchange = ["Void Coin": 3]
        t.check("not all yet", !c.allExchangesTicked)
        c.tickAllExchanges()
        t.check("all 11 ticked, the limit already set stays", c.allExchangesTicked && c.jesterExchange.count == 11 && c.jesterExchange["Void Coin"] == 3 && c.jesterExchange["Icicle"] == 0)
    }

    t.run("Jester safety: Oblivion Potion keeps its Void Coins") {
        var c = MerchantConfig()
        c.jesterExchange = ["Void Coin": 2, "Icicle": 0]
        t.check("no Oblivion on the list: limits as set", c.effectiveJesterExchange == ["Void Coin": 2, "Icicle": 0])
        c.jesterBuy = [WishItem(name: "Oblivion Potion")]
        t.check("Oblivion on the list: 5 more Void Coins kept", c.effectiveJesterExchange == ["Void Coin": 7, "Icicle": 0])
    }

    t.run("Jester safety: Dark Points only with all three counters") {
        let two = [box("5,252", 0.05, 0.94), box("491,232", 0.05, 0.975)]
        t.check("two counters: unknown", HUD.darkPoints(texts: two) == nil)
    }

    t.run("Jester safety: an Exchange button that does nothing") {
        var v = MerchantVisit(wishlist: [], bought: [:], minCoins: 0, exchange: ["Icicle": 0])
        let open = CGPoint(x: 0.3, y: 0.88), exch = CGPoint(x: 0.45, y: 0.88)
        let r = (0..<4).map { v.next(.jesterDialog(open: open, exchange: exch), nowMs: $0 * 1000) }
        t.check("3 tries, then the shop", r == [.click(exch), .click(exch), .click(exch), .click(open)], "\(r)")
    }
}
