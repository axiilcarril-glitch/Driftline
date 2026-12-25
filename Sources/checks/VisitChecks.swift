import CoreGraphics
import Foundation
import DriftlineCore

@MainActor
func visitChecks(_ t: CheckRunner) {
    t.run("merchant visit") {
        let p = CGPoint(x: 0.5, y: 0.5)
        let wish = [WishItem(name: "Lucky Potion", max: false, amount: 3)]
        var v = MerchantVisit(wishlist: wish, bought: [:], minCoins: 0)
        t.check("starts by opening the inventory", v.next(.nothing, nowMs: 0) == .openInventory)
        let gears = VisitObservation.inventory(itemsTab: CGPoint(x: 0.6, y: 0.2), searchField: nil, teleporter: nil, useButton: nil, itemsActive: false)
        t.check("opens on Gears: click Items first", v.next(gears, nowMs: 500) == .click(CGPoint(x: 0.6, y: 0.2)))
        let items = VisitObservation.inventory(itemsTab: nil, searchField: CGPoint(x: 0.7, y: 0.25), teleporter: nil, useButton: nil, itemsActive: true)
        t.check("then click the search field", v.next(items, nowMs: 1000) == .click(CGPoint(x: 0.7, y: 0.25)))
        t.check("and type 'mer'", v.next(items, nowMs: 1300) == .type([.m, .e, .r]))
        let tile = VisitObservation.inventory(itemsTab: nil, searchField: nil, teleporter: CGPoint(x: 0.66, y: 0.35), useButton: nil, itemsActive: true)
        t.check("click the teleporter tile", v.next(tile, nowMs: 1800) == .click(CGPoint(x: 0.66, y: 0.35)))
        let use = VisitObservation.inventory(itemsTab: nil, searchField: nil, teleporter: nil, useButton: CGPoint(x: 0.52, y: 0.4), itemsActive: true)
        t.check("click Use", v.next(use, nowMs: 2200) == .click(CGPoint(x: 0.52, y: 0.4)))
        t.check("wait for the teleport", v.next(.nothing, nowMs: 2300) == .wait(2500))
        // Camera facing away: turn until "Talk" shows (owner).
        t.check("no Talk: turn the camera", v.next(.nothing, nowMs: 5000) == .turnCamera(.right, ms: 150))
        t.check("Talk seen: press E", v.next(.talkPrompt, nowMs: 5300) == .press(.e))
        t.check("dialog: click Open", v.next(.dialog(open: p), nowMs: 6000) == .click(p))

        // Shop: Lucky Potion selected, stock 25, 1,000 coins, coins plenty → buy 3.
        let slots = ["Lucky Potion", "Fortune Spoid I", "Mixed Potion", "Speed Potion", "Lucky Potion"].enumerated().map {
            TextBox(text: $1, rect: CGRect(x: 0.3 + Double($0) * 0.1, y: 0.8, width: 0.08, height: 0.03)) }
        let shop = ShopScreen(merchant: .mari, selected: "Lucky Potion", stockLeft: 25, unitPrice: 1000, slots: slots,
                              purchase: CGPoint(x: 0.4, y: 0.75), quantityField: CGPoint(x: 0.35, y: 0.7), close: CGPoint(x: 0.9, y: 0.2))
        let a = v.next(.shop(shop, coins: 100_000), nowMs: 7000)
        t.check("selects the first wanted slot", a == .click(slots[0].center), "\(a)")
        let b = v.next(.shop(shop, coins: 100_000), nowMs: 7400)
        t.check("buys 3 (the wish)", b == .buy(quantityField: CGPoint(x: 0.35, y: 0.7), quantity: 3, purchase: CGPoint(x: 0.4, y: 0.75)), "\(b)")
        var after = shop; after.stockLeft = 22      // the 3 were really bought
        var c = v.next(.shop(after, coins: 97_000), nowMs: 8000)
        if case .click(let q) = c, q == slots[4].center { c = v.next(.shop(after, coins: 97_000), nowMs: 8400) }
        t.check("second Lucky Potion slot: wish already met → close", c == .click(CGPoint(x: 0.9, y: 0.2)), "\(c)")
        let d = v.next(.nothing, nowMs: 9000)
        t.check("finished with a summary", { if case .finished(let s) = d { s.contains("3") && s.contains("Lucky Potion") } else { false } }(), "\(d)")
        t.check("session counts updated", v.bought["Lucky Potion"] == 3)

        // Never finds Talk: one full turn then teleport again; after 3 tries give up.
        var g = MerchantVisit(wishlist: wish, bought: [:], minCoins: 0)
        var last = VisitCommand.wait(0), steps = 0
        while steps < 500 {
            let obs: VisitObservation
            switch last {
            case .openInventory: obs = tile
            case .click(let q) where q == CGPoint(x: 0.66, y: 0.35): obs = use
            default: obs = .nothing
            }
            last = g.next(obs, nowMs: steps * 400)
            if case .giveUp = last { break }
            steps += 1
        }
        t.check("no Talk after 3 teleports: give up", { if case .giveUp = last { true } else { false } }(), "\(last) after \(steps)")
    }
}

/// Review 2026-12-01: never buy what isn't on the wishlist, never without checking the selection or the price.
@MainActor
func shopSafetyChecks(_ t: CheckRunner) {
    t.run("merchant shop: exact names, selected item checked, unreadable price buys nothing") {
        func slot(_ s: String, _ x: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: 0.5, width: 0.08, height: 0.02)) }
        let field = CGPoint(x: 0.3, y: 0.7), purchase = CGPoint(x: 0.35, y: 0.75)
        func shop(_ slots: [TextBox], selected: String, price: Int?) -> VisitObservation {
            .shop(ShopScreen(merchant: .mari, selected: selected, stockLeft: 5, unitPrice: price, slots: slots, purchase: purchase,
                             quantityField: field, close: CGPoint(x: 0.8, y: 0.2)), coins: 100_000)
        }
        let xl = slot("Lucky Potion XL", 0.4)
        var v = MerchantVisit(wishlist: [WishItem(name: "Lucky Potion", amount: 2)], bought: [:], minCoins: 0)
        t.check("'Lucky Potion XL' isn't 'Lucky Potion': closes", v.next(shop([xl], selected: "Lucky Potion XL", price: 1000), nowMs: 0) == .click(CGPoint(x: 0.8, y: 0.2)))

        let lucky = slot("Lucky Potion", 0.4), mixed = slot("Mixed Potion", 0.5)
        var w = MerchantVisit(wishlist: [WishItem(name: "Lucky Potion", amount: 2)], bought: [:], minCoins: 0)
        t.check("clicks Lucky Potion", w.next(shop([mixed, lucky], selected: "Mixed Potion", price: 3000), nowMs: 0) == .click(lucky.center))
        // Owner 2026-12-04 01:38: the shop takes a moment to show the clicked item; two quick clicks then
        // giving up after 1.4 s bought nothing. Give it a few looks before clicking again.
        t.check("the shop still shows Mixed Potion selected: wait, no purchase",
                w.next(shop([mixed, lucky], selected: "Mixed Potion", price: 3000), nowMs: 500) == .wait(400))
        t.check("still not selected: wait once more",
                w.next(shop([mixed, lucky], selected: "Mixed Potion", price: 3000), nowMs: 900) == .wait(400))
        t.check("still not selected after that: click again",
                w.next(shop([mixed, lucky], selected: "Mixed Potion", price: 3000), nowMs: 1300) == .click(lucky.center))
        t.check("Lucky Potion selected: buy 2",
                w.next(shop([mixed, lucky], selected: "Lucky Potion", price: 1000), nowMs: 1000) == .buy(quantityField: field, quantity: 2, purchase: purchase))

        t.check("unreadable price: buy nothing",
                PurchasePlanner.quantity(wish: WishItem(name: "Lucky Potion", max: true), boughtThisSession: 0, stock: 25, unitPrice: 0, coins: 50_000, minCoins: 40_000) == 0)
    }
    // Owner 2026-12-06: nothing was ever bought. Every shop read "coins ?": the game hides the
    // coin counters while a shop is open, so they must be read before and remembered.
    t.run("merchant shop: coins read before the shop opens") {
        let hud = try TextReader.read(Fixtures.cgImage("hud-coins", folder: "merchant"))
        t.check("the real HUD: coins 594,688", HUD.coins(texts: hud) == 594_688, "\(hud.map(\.text))")
        t.check("the real HUD: Dark Points 3,682", HUD.darkPoints(texts: hud) == 3_682)

        func slot(_ s: String, _ x: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: 0.5, width: 0.08, height: 0.02)) }
        let field = CGPoint(x: 0.3, y: 0.7), purchase = CGPoint(x: 0.35, y: 0.75)
        let gear = slot("Gear B", 0.4), lucky = slot("Lucky Potion", 0.5)
        func shop(selected: String, price: Int, _ m: Merchant = .mari, stock: Int = 5) -> VisitObservation {
            .shop(ShopScreen(merchant: m, selected: selected, stockLeft: stock, unitPrice: price, slots: [gear, lucky], purchase: purchase,
                             quantityField: field, close: CGPoint(x: 0.8, y: 0.2)), coins: nil)
        }
        var v = MerchantVisit(wishlist: [WishItem(name: "Gear B", max: true), WishItem(name: "Lucky Potion", amount: 1)], bought: [:], minCoins: 150_000)
        v.sawHUD(coins: 172_000, darkPoints: 900)
        _ = v.next(shop(selected: "Gear B", price: 10_000), nowMs: 0)
        t.check("coins hidden in the shop: the ones read before are used (Gear B ×2 keeps 150,000)",
                v.next(shop(selected: "Gear B", price: 10_000), nowMs: 500) == .buy(quantityField: field, quantity: 2, purchase: purchase))
        _ = v.next(shop(selected: "Gear B", price: 10_000, stock: 3), nowMs: 900)
        t.check("what was spent is taken off: Lucky Potion still fits (152,000 left)",
                v.next(shop(selected: "Lucky Potion", price: 1_000), nowMs: 1_300) == .buy(quantityField: field, quantity: 1, purchase: purchase))

        var none = MerchantVisit(wishlist: [WishItem(name: "Gear B", max: true)], bought: [:], minCoins: 0)
        _ = none.next(shop(selected: "Gear B", price: 10_000), nowMs: 0)
        t.check("coins never read: buy nothing", none.next(shop(selected: "Gear B", price: 10_000), nowMs: 500) == .click(CGPoint(x: 0.8, y: 0.2)))

        var j = MerchantVisit(wishlist: [WishItem(name: "Gear B", max: true)], bought: [:], minCoins: 0)
        j.sawHUD(coins: 172_000, darkPoints: 900)
        _ = j.next(shop(selected: "Gear B", price: 400, .jester), nowMs: 0)
        t.check("Jester: Dark Points are used, not coins (900 / 400 = 2)",
                j.next(shop(selected: "Gear B", price: 400, .jester), nowMs: 500) == .buy(quantityField: field, quantity: 2, purchase: purchase))
    }
}

/// Owner 2026-12-25: "it tells me it bought, but it didn't". At 04:11 Lucky Penny's stock stayed at 3 after
/// the click on Purchase, yet "Bought 3 × Lucky Penny" was reported; then the X was missed for 90 seconds.
@MainActor
func purchaseProofChecks(_ t: CheckRunner) {
    let field = CGPoint(x: 0.627, y: 0.584), purchase = CGPoint(x: 0.614, y: 0.629), close = CGPoint(x: 0.943, y: 0.348)
    let penny = TextBox(text: "Lucky Penny", rect: CGRect(x: 0.56, y: 0.67, width: 0.08, height: 0.02))
    func shop(stock: Int?, price: Int) -> VisitObservation {
        .shop(ShopScreen(merchant: .mari, selected: "Lucky Penny", stockLeft: stock, unitPrice: price, slots: [penny],
                         purchase: purchase, quantityField: field, close: close), coins: nil)
    }
    func buying() -> MerchantVisit {
        var v = MerchantVisit(wishlist: [WishItem(name: "Lucky Penny", max: true)], bought: [:], minCoins: 150_000)
        v.sawHUD(coins: 907_394, darkPoints: nil)
        _ = v.next(shop(stock: 3, price: 77_777), nowMs: 0)
        t.check("buys 3", v.next(shop(stock: 3, price: 77_777), nowMs: 500) == .buy(quantityField: field, quantity: 3, purchase: purchase))
        return v
    }
    func text(_ c: VisitCommand) -> String { switch c { case .finished(let s), .giveUp(let s): s; default: "\(c)" } }

    t.run("purchase: the stock must go down before it counts as bought") {
        var v = buying()
        t.check("stock still 3: look once more", v.next(shop(stock: 3, price: 233_331), nowMs: 1000) == .wait(400))
        t.check("still 3, the total for 3 is shown: press Purchase again", v.next(shop(stock: 3, price: 233_331), nowMs: 1400) == .click(purchase))
        t.check("stock 0: bought, close the shop", v.next(shop(stock: 0, price: 77_777), nowMs: 2000) == .click(close))
        t.check("reported as bought", text(v.next(.nothing, nowMs: 3000)) == "Bought 3 × Lucky Penny")

        var n = buying()
        var presses = 0, last = VisitCommand.wait(0)
        for i in 0..<20 { last = n.next(shop(stock: 3, price: 233_331), nowMs: 1000 + i * 400); if last == .click(purchase) { presses += 1 }; if last == .click(close) { break } }
        t.check("never goes down: 2 more presses, then the shop is closed", presses == 2 && last == .click(close), "\(presses) \(last)")
        let s = text(n.next(.nothing, nowMs: 12_000))
        t.check("not reported as bought", !s.contains("Bought") && s.contains("Couldn't buy Lucky Penny"), s)
        t.check("not counted for the session", n.bought["Lucky Penny", default: 0] == 0)
        t.check("the missed purchase is flagged for a picture", n.missedPurchases == 1)

        var r = buying()
        _ = r.next(shop(stock: 3, price: 77_777), nowMs: 1000)
        t.check("the quantity wasn't taken: type it again", r.next(shop(stock: 3, price: 77_777), nowMs: 1400) == .buy(quantityField: field, quantity: 3, purchase: purchase))

        var o = buying()
        var c = VisitCommand.wait(0)
        for i in 0..<8 { c = o.next(shop(stock: nil, price: 77_777), nowMs: 1000 + i * 400); if c == .click(close) { break } }
        t.check("everything was bought and no stock shows any more: bought", c == .click(close) && text(o.next(.nothing, nowMs: 9000)) == "Bought 3 × Lucky Penny")

        var e = buying()
        t.check("the shop closed before it could be checked: said so", text(e.next(.nothing, nowMs: 1000)).contains("not confirmed"))
    }

    t.run("shop: the X is found when it isn't read, and never clicked forever") {
        let texts = try TextReader.read(Fixtures.cgImage("shop-1", folder: "merchant"))
        guard let title = texts.first(where: { $0.text.lowercased().contains("shop") }) else { t.check("title read", false); return }
        var noX = texts.filter { !(abs($0.rect.midY - title.rect.midY) < 0.03 && $0.rect.midX > 0.8) }
        // The real X: 1741 of 1911 px wide.
        func ok(_ b: [TextBox]) -> Bool { ShopReader.read(b)?.close.map { abs($0.x - 0.911) < 0.006 && abs($0.y - 0.2) < 0.01 } ?? false }
        t.check("long last name", ok(noX), "\(String(describing: ShopReader.read(noX)?.close))")
        if let i = noX.indices.max(by: { (noX[$0].rect.midY > 0.64 && noX[$0].rect.midY < 0.7 ? noX[$0].rect.midX : 0) < (noX[$1].rect.midY > 0.64 && noX[$1].rect.midY < 0.7 ? noX[$1].rect.midX : 0) }) {
            let r = noX[i].rect
            noX[i] = TextBox(text: "Gear B", rect: r.insetBy(dx: r.width * 0.27, dy: 0))
        }
        t.check("short last name (Gear B, missed for 90 s on 2026-12-25)", ok(noX), "\(String(describing: ShopReader.read(noX)?.close))")

        var v = MerchantVisit(wishlist: [], bought: [:], minCoins: 0)
        var clicks = 0, last = VisitCommand.wait(0)
        for i in 0..<30 { last = v.next(shop(stock: 3, price: 77_777), nowMs: i * 700); if case .click = last { clicks += 1 } else { break } }
        t.check("the X does nothing 8 times: give up", clicks == 8 && { if case .giveUp = last { true } else { false } }(), "\(clicks) \(last)")
    }
}
