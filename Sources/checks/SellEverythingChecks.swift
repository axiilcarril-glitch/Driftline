import CoreGraphics
import Foundation
import DriftlineCore

/// Owner 2026-12-03 (feedback from a player): most players sell every fish. "Sell everything" is the
/// default; the per-fish lists are only for those who want to keep some.
@MainActor
func sellEverythingChecks(_ t: CheckRunner) {
    t.run("sell everything mode") {
        t.check("new settings: sell everything", FishSaleConfig().sellEverything)

        let old = Data(#"{"sellFish":["Flounder"],"sellMutations":["None"],"autoSell":true}"#.utf8)
        let o = try JSONDecoder().decode(FishSaleConfig.self, from: old)
        t.check("older settings with lists: keep their lists (no surprise sale)", !o.sellEverything)
        var all = FishSaleConfig(); all.sellEverything = false
        all.sellFish = Set(FishCatalog.all.map(\.name)); all.sellMutations = Set([FishSaleConfig.noMutation] + FishMutation.allCases.map(\.rawValue))
        var allJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(all)) as! [String: Any]
        allJSON.removeValue(forKey: "sellEverything")
        let a = try JSONDecoder().decode(FishSaleConfig.self, from: JSONSerialization.data(withJSONObject: allJSON))
        t.check("older settings with everything ticked: sell everything", a.sellEverything)
        let back = try JSONDecoder().decode(FishSaleConfig.self, from: JSONEncoder().encode(FishSaleConfig()))
        t.check("saved and read back", back.sellEverything)

        let e = FishSaleConfig()
        t.check("sells a mutated legendary", e.decision(for: "Fragmented Sharko") == .sell)
        t.check("sells a name it can't read", e.decision(for: "Zqkfx") == .sell)
        t.check("an empty name is never sold", e.decision(for: " ") == .keep)
        var lists = FishSaleConfig(); lists.sellEverything = false
        t.check("lists mode: unknown names kept", lists.decision(for: "Zqkfx") == .keep)

        var trip = FishSaleTrip(config: e, builtIn: nil)
        let tile = TextBox(text: "Zqkfx", rect: CGRect(x: 0.40, y: 0.42, width: 0.06, height: 0.02))
        let shop = FishShopScreen(tiles: [tile], selected: nil, sellButton: CGPoint(x: 0.27, y: 0.75), close: CGPoint(x: 0.76, y: 0.27))
        t.check("clicks an unreadable fish", trip.next(.shop(shop), nowMs: 0) == .click(tile.center))
        let sell = CGPoint(x: 0.42, y: 0.59), cancel = CGPoint(x: 0.58, y: 0.59)
        t.check("confirm naming another fish: sold anyway", trip.next(.confirm(name: "Tainted Rosefin", sell: sell, cancel: cancel), nowMs: 500) == .click(sell))
        _ = trip.next(.shop(shop), nowMs: 1000)
        t.check("confirm naming no fish: cancelled", trip.next(.confirm(name: "", sell: sell, cancel: cancel), nowMs: 1500) == .click(cancel))
    }
}

extension FishSaleConfig {
    /// The per-fish lists mode, with its default lists (what the older checks were written for).
    static var lists: FishSaleConfig { var c = FishSaleConfig(); c.sellEverything = false; return c }
}
