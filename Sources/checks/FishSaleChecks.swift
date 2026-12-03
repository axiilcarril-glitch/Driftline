import Foundation
import DriftlineCore

/// Owner (2026-12-01): choose which fish and which mutations may be sold. A fish is sold only when
/// BOTH its species and its mutation are set to sell.
@MainActor
func fishSaleChecks(_ t: CheckRunner) {
    t.run("fish catalog") {
        func count(_ r: FishRarity) -> Int { FishCatalog.all.filter { $0.rarity == r }.count }
        t.check("15 Common, 17 Uncommon, 12 Rare, 12 Legendary, 2 pearls",
                count(.common) == 15 && count(.uncommon) == 17 && count(.rare) == 12 && count(.legendary) == 12 && count(.special) == 2,
                "\([FishRarity.common, .uncommon, .rare, .legendary, .special].map(count))")
        t.check("Old Boot listed as junk", FishCatalog.all.contains { $0.name == "Old Boot" && $0.rarity == .junk })
        t.check("10 mutations", FishMutation.allCases.count == 10)
        t.check("no duplicate names", Set(FishCatalog.all.map(\.name)).count == FishCatalog.all.count)
    }

    t.run("fish sale rule") {
        var c = FishSaleConfig.lists
        c.sellFish = ["Rosefin", "Zebream"]
        c.sellMutations = [FishSaleConfig.noMutation]
        t.check("plain Rosefin: fish on, no-mutation on → sell", c.decision(for: "Rosefin") == .sell)
        t.check("Tainted Rosefin: fish on, Tainted off → keep", c.decision(for: "Tainted Rosefin") == .keep)
        c.sellMutations.insert("Tainted")
        t.check("Tainted Rosefin: both on → sell", c.decision(for: "Tainted Rosefin") == .sell)
        t.check("Tainted Moonfish: Tainted on, Moonfish off → keep", c.decision(for: "Tainted Moonfish") == .keep)
        c.sellMutations.remove(FishSaleConfig.noMutation)
        t.check("plain Rosefin with 'no mutation' off → keep", c.decision(for: "Rosefin") == .keep)

        // Names as the game font makes OCR read them ("a" read as "o").
        var all = FishSaleConfig.lists
        all.sellFish = Set(FishCatalog.all.map(\.name))
        all.sellMutations = Set(FishMutation.allCases.map(\.rawValue)).union([FishSaleConfig.noMutation])
        for ocr in ["Piranho", "Tunovox", "Zebreom", "Spiroldrift", "Gwrosse", "Bluetong", "Turtlo", "Storfish", "Crusted Bluetong", "Tointed Rosefin"] {
            t.check("OCR '\(ocr)' is recognised", all.decision(for: ocr) == .sell, "\(all.decision(for: ocr))")
        }
        t.check("unknown name → keep (never sell what isn't recognised)", all.decision(for: "Mystery Thing") == .keep)
        t.check("Saw Shark is not Sharko", { var s = FishSaleConfig.lists; s.sellFish = ["Sharko"]; s.sellMutations = [FishSaleConfig.noMutation]
            return s.decision(for: "Saw Shark") == .keep && s.decision(for: "Sharko") == .sell }())
    }

    t.run("fish sale defaults and saving") {
        let d = FishSaleConfig.lists
        t.check("defaults: Common and Uncommon sold, Rare and Legendary kept",
                d.decision(for: "Rosefin") == .sell && d.decision(for: "Moonfish") == .sell
                && d.decision(for: "Marlin") == .keep && d.decision(for: "Starfish") == .keep)
        t.check("defaults: mutated fish kept", d.decision(for: "Crusted Rosefin") == .keep)
        t.check("defaults: Old Boot sold", d.decision(for: "Old Boot") == .sell)
        t.check("app config holds it", AppConfig().fishSale == FishSaleConfig())
        t.check("going to sell is off until the user turns it on", !d.autoSell)
        let on = try JSONDecoder().decode(FishSaleConfig.self, from: Data(#"{"autoSell": true}"#.utf8))
        t.check("autoSell saved", on.autoSell && on.sellFish == d.sellFish)
        let p = try JSONDecoder().decode(AppConfig.self, from: Data(#"{"fishSale": {"sellFish": ["Marlin"]}}"#.utf8))
        t.check("partial json: given list kept, mutations default", p.fishSale.sellFish == ["Marlin"] && p.fishSale.sellMutations == FishSaleConfig.lists.sellMutations)
        let old = try JSONDecoder().decode(AppConfig.self, from: Data(#"{"userInputPauseSeconds": 3}"#.utf8))
        t.check("older config without fishSale gets the defaults", old.fishSale == FishSaleConfig())
    }
}

/// Owner's screenshot (2026-12-01 13:07): "Cannot Fish — You do not have enough inventory space."
@MainActor
func inventoryFullChecks(_ t: CheckRunner) {
    t.run("inventory full") {
        let live = try TextReader.read(Fixtures.cgImage("inventory-full"))
        t.check("owner's screenshot: inventory full is seen", FishingScreenClassifier.isInventoryFull(texts: live), "\(live.map(\.text))")
        let boxes = { (s: [String]) in s.map { TextBox(text: $0, rect: .zero) } }
        t.check("game font typos", FishingScreenClassifier.isInventoryFull(texts: boxes(["Connot Fish", "You do not hove enough inventory spoce."])))
        t.check("a normal cast prompt is not full", !FishingScreenClassifier.isInventoryFull(texts: try TextReader.read(Fixtures.cgImage("fish-button"))))
    }
}
