import Foundation
import DriftlineCore

/// Owner 2026-12-03: one potion list (each potion once), and each biome with its own icon and colour.
@MainActor
func redesignChecks(_ t: CheckRunner) {
    t.run("one potion list") {
        let p = PotionCatalog.potions
        t.check("Heavenly Potion once", p.filter { $0 == "Heavenly Potion" }.count == 1)
        t.check("no Heavenly Potion I", !p.contains("Heavenly Potion I") && !PotionCatalog.all.contains("Heavenly Potion I"))
        t.check("no potion twice", Set(p).count == p.count)
        t.check("alphabetical", p == p.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending })
        t.check("owner's potions still there", ["Oblivion Potion", "Godly Potion (Zeus)", "Miracle Rose"].allSatisfy(p.contains))

        let a = try JSONDecoder().decode(PotionConfig.self, from: Data(#"{"pops":{"Heavenly Potion I":2}}"#.utf8))
        t.check("a saved Heavenly Potion I moves to Heavenly Potion", a.pops == ["Heavenly Potion": 2], "\(a.pops)")
        let b = try JSONDecoder().decode(PotionConfig.self, from: Data(#"{"pops":{"Heavenly Potion I":1,"Heavenly Potion":3}}"#.utf8))
        t.check("both saved: the larger count", b.pops == ["Heavenly Potion": 3], "\(b.pops)")
    }

    t.run("biome style") {
        for b in PotionConfig.allBiomes {
            t.check("\(b) has its own icon", BiomeStyle.symbol(b) != BiomeStyle.unknownSymbol)
            t.check("\(b) has a colour", BiomeStyle.hue(b) != .grey)
        }
        t.check("log spelling works", BiomeStyle.symbol("GLITCHED") == BiomeStyle.symbol("Glitched"))
        t.check("unknown biome: generic icon, grey", BiomeStyle.symbol("Moonquake") == BiomeStyle.unknownSymbol && BiomeStyle.hue("Moonquake") == .grey)
    }
}

/// Owner 2026-12-03: Jester's shop list, from the Sol's RNG wiki (sol-rng.fandom.com/wiki/Jester).
@MainActor
func jesterShopChecks(_ t: CheckRunner) {
    t.run("Jester's shop list") {
        let s = MerchantCatalog.jesterShop
        t.check("19 items, as on the wiki", s.count == 19, "\(s.count)")
        t.check("no item twice", Set(s.map(\.name)).count == s.count)
        t.check("Oblivion costs 5 Void Coins", s.first { $0.name == "Oblivion Potion" }?.price == "5 Void Coins")
        t.check("Rune of Everything 3000P", s.first { $0.name == "Rune of Everything" }?.price == "3000P")
        t.check("Lucky Potion 1P, 45 in stock", s.first { $0.name == "Lucky Potion" }.map { $0.price == "1P" && $0.stock == 45 } ?? false)
        t.check("runes not on the wiki are gone", !s.contains { $0.name == "Rune of Dust" || $0.name == "Rune of Eclipse" })
        t.check("the old name list matches", MerchantCatalog.jesterBuy == s.map(\.name))
    }
}
