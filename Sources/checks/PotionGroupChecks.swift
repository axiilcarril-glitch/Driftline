import DriftlineCore

/// Owner 2026-12-03: the long potion list split into Big luck, Small luck, Speed and Special.
@MainActor
func potionGroupChecks(_ t: CheckRunner) {
    t.run("potion groups") {
        let g = PotionCatalog.groups
        t.check("four groups in order", g.map(\.title) == ["Big luck", "Small luck", "Speed", "Special"], "\(g.map(\.title))")
        let all = g.flatMap(\.names)
        t.check("every potion in exactly one group", all.sorted() == PotionCatalog.potions.sorted() && Set(all).count == all.count)
        t.check("Oblivion is big luck", g[0].names.contains("Oblivion Potion"))
        t.check("Lucky Potion is small luck", g[1].names.contains("Lucky Potion"))
        t.check("Haste Potion I is speed", g[2].names.contains("Haste Potion I"))
        t.check("Sizemax is special", g[3].names.contains("Sizemax Potion"))
        t.check("each group alphabetical", g.allSatisfy { $0.names == $0.names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending } })
    }
}
