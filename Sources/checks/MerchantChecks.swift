import CoreGraphics
import Foundation
import DriftlineCore

@MainActor
func merchantChecks(_ t: CheckRunner) {
    t.run("merchant chat") {
        t.check("Mari line", MerchantChat.arrivals(in: ["[Merchant]: Mari has arrived on the island."]) == [.mari])
        t.check("OCR typos", MerchantChat.arrivals(in: ["[Merchont]: Jester hos orrived on the islond."]) == [.jester])
        t.check("Rin ignored", MerchantChat.arrivals(in: ["[Merchant]: Rin has arrived on the island."]).isEmpty)
        t.check("unrelated chat ignored", MerchantChat.arrivals(in: ["[Tip]: Merchants appear periodically on the map."]).isEmpty)
        var w = MerchantWatch()
        let r = [w.shouldHandle(.mari, at: 0), w.shouldHandle(.mari, at: 60), w.shouldHandle(.jester, at: 60), w.shouldHandle(.mari, at: 181)]
        t.check("once per visit: suppressed for 180 s", r == [true, false, true, true], "\(r)")
    }
    t.run("merchant config") {
        let c = MerchantConfig()
        t.check("defaults", c.alerts && !c.goToMerchants && c.minCoins == 0 && c.mariWishlist.isEmpty && c.returnResets == 20)
        let p = try JSONDecoder().decode(MerchantConfig.self, from: Data(#"{"minCoins": 50000, "mariWishlist":[{"name":"Lucky Potion","max":false,"amount":10}]}"#.utf8))
        t.check("partial json", p.minCoins == 50000 && p.mariWishlist.first?.amount == 10 && p.alerts && p.returnResets == 20)
        t.check("catalog sizes", MerchantCatalog.mari.count == 15 && MerchantCatalog.jesterBuy.count == 21 && MerchantCatalog.jesterSell.count == 10)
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
