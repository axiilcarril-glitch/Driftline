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
        var c = v.next(.shop(shop, coins: 97_000), nowMs: 8000)
        if case .click(let q) = c, q == slots[4].center { c = v.next(.shop(shop, coins: 97_000), nowMs: 8400) }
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
        func shop(selected: String, price: Int, _ m: Merchant = .mari) -> VisitObservation {
            .shop(ShopScreen(merchant: m, selected: selected, stockLeft: 5, unitPrice: price, slots: [gear, lucky], purchase: purchase,
                             quantityField: field, close: CGPoint(x: 0.8, y: 0.2)), coins: nil)
        }
        var v = MerchantVisit(wishlist: [WishItem(name: "Gear B", max: true), WishItem(name: "Lucky Potion", amount: 1)], bought: [:], minCoins: 150_000)
        v.sawHUD(coins: 172_000, darkPoints: 900)
        _ = v.next(shop(selected: "Gear B", price: 10_000), nowMs: 0)
        t.check("coins hidden in the shop: the ones read before are used (Gear B ×2 keeps 150,000)",
                v.next(shop(selected: "Gear B", price: 10_000), nowMs: 500) == .buy(quantityField: field, quantity: 2, purchase: purchase))
        _ = v.next(shop(selected: "Gear B", price: 10_000), nowMs: 900)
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
