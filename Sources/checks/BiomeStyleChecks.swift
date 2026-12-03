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
