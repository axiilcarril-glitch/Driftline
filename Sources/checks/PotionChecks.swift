import CoreGraphics
import Foundation
import DriftlineCore

/// Biome potions (owner, 2026-12-01; design docs/superpowers/specs/2026-12-01-biome-potions-design.md).
@MainActor
func potionChecks(_ t: CheckRunner) {
    t.run("potion settings: off by default, owner's biomes, pops per potion, lenient") {
        let c = PotionConfig()
        t.check("off by default", !c.enabled)
        t.check("owner's 4 biomes ticked", c.biomes == ["Glitched", "Dreamspace", "Radiant Forest", "Cyberspace"])
        t.check("no potion used until chosen", c.pops.isEmpty)
        t.check("every catalog potion listed, with Miracle rose and the game's Godly Potion",
                PotionCatalog.all.contains("Miracle Rose") && PotionCatalog.all.contains("Godly Potion") && PotionCatalog.all.count > 30)
        let back = try JSONDecoder().decode(PotionConfig.self, from: Data(#"{"enabled":true,"pops":{"Godly Potion":999}}"#.utf8))
        t.check("missing keys keep defaults", back.enabled && back.biomes == c.biomes && back.pops["Godly Potion"] == PotionConfig.max)
        let cfg = try JSONDecoder().decode(AppConfig.self, from: Data("{}".utf8))
        t.check("old config files load", cfg.potions == PotionConfig())
    }

    t.run("search word: one distinctive word, no Q, no space") {
        t.check("Godly Potion → godly", PotionCatalog.searchWord("Godly Potion") == "godly")
        t.check("Potion of Bound → bound", PotionCatalog.searchWord("Potion of Bound") == "bound")
        t.check("Red Moon Potion II → moon", PotionCatalog.searchWord("Red Moon Potion II") == "moon")
        t.check("all searchable keys exist", PotionCatalog.all.allSatisfy { GameKey.letters(PotionCatalog.searchWord($0)) != nil })
    }

    t.run("biome trigger: once per biome, only ticked ones") {
        var c = PotionConfig(); c.enabled = true; c.pops = ["Godly Potion": 1]
        var tr = PotionTrigger()
        t.check("normal: nothing", !tr.shouldPop(biome: "NORMAL", config: c))
        t.check("GLITCHED (log spelling) arrives: pop", tr.shouldPop(biome: "GLITCHED", config: c))
        t.check("same biome: not twice", !tr.shouldPop(biome: "GLITCHED", config: c))
        t.check("biome still on", tr.isActive(biome: "GLITCHED", config: c) && !tr.isActive(biome: "NORMAL", config: c))
        var rf = PotionTrigger()
        t.check("RADIANT FOREST matches", rf.shouldPop(biome: "RADIANT FOREST", config: c))
        _ = tr.shouldPop(biome: "NORMAL", config: c)
        t.check("next glitched: pop again", tr.shouldPop(biome: "GLITCHED", config: c))
        var off = c; off.enabled = false
        var t1 = PotionTrigger()
        t.check("switched off: never", !t1.shouldPop(biome: "GLITCHED", config: off))
        var none = c; none.pops = [:]
        var t2 = PotionTrigger()
        t.check("no potion chosen: never", !t2.shouldPop(biome: "GLITCHED", config: none))
    }

    t.run("owner's screenshots: potion tile, its stock, Use and quantity placed from the tabs") {
        let img = Fixtures.cgImage("search-godly", folder: "potions")
        let s = try PotionInventoryReader.read(img)
        t.check("inventory open, Items tab active", s.isOpen && s.itemsActive, "\(s)")
        t.check("one tile: Godly Potion x1", s.tiles.count == 1 && s.tiles.first?.name == "Godly Potion" && s.tiles.first?.count == 1, "\(s.tiles)")
        if let tile = s.tiles.first {
            t.check("tile centre on the tile", abs(tile.center.x - 0.442) < 0.012 && abs(tile.center.y - 0.457) < 0.02, "\(tile.center)")
        }
        t.check("Use button", s.use.map { abs($0.x - 0.355) < 0.012 && abs($0.y - 0.549) < 0.012 } ?? false, "\(String(describing: s.use))")
        t.check("quantity field", s.quantity.map { abs($0.x - 0.295) < 0.012 && abs($0.y - 0.549) < 0.012 } ?? false, "\(String(describing: s.quantity))")
        t.check("search bar, right part", s.search.map { $0.x > 0.6 && $0.x < 0.745 && abs($0.y - 0.359) < 0.01 } ?? false, "\(String(describing: s.search))")
        t.check("teleporter still selected: not a potion", !s.selectedLooksLikePotion, s.description)
        let sel = try PotionInventoryReader.read(Fixtures.cgImage("godly-selected", folder: "potions"))
        t.check("after the click: description changed, looks like a potion", sel.description != s.description && sel.selectedLooksLikePotion, sel.description)
        let closed = try PotionInventoryReader.read(Fixtures.cgImage("waiting-1"))
        t.check("fishing screen: inventory closed", !closed.isOpen)
    }

    t.run("pop steps: search, click the tile, confirm the selection, 1 + Use, until the count or the tile is gone") {
        let tabs = CGPoint(x: 0.66, y: 0.33), search = CGPoint(x: 0.7, y: 0.36), use = CGPoint(x: 0.355, y: 0.55), qty = CGPoint(x: 0.295, y: 0.55)
        func inv(_ tiles: [PotionTile], desc: String, active: Bool = true) -> PotionObservation {
            .inventory(PotionScreen(isOpen: true, itemsActive: active, itemsTab: tabs, search: search, tiles: tiles, description: desc, use: use, quantity: qty))
        }
        let tele = "A Mysterious mechanical device that Teleports you"
        let godlyDesc = "Gives you 4 hours of Lord of the Sea -50% Luck"
        func godly(_ n: Int) -> PotionTile { PotionTile(name: "Godly Potion", count: n, center: CGPoint(x: 0.44, y: 0.46)) }

        var p = PotionPopper(plan: [("Godly Potion", 2)])
        t.check("opens the inventory", p.next(.closed) == .openInventory)
        t.check("Items tab", p.next(inv([], desc: "", active: false)) == .click(tabs))
        t.check("types the search word", p.next(inv([], desc: tele)) == .search(search, "godly"))
        t.check("clicks the tile", p.next(inv([godly(3)], desc: tele)) == .click(CGPoint(x: 0.44, y: 0.46)))
        t.check("selection confirmed → 1 + Use", p.next(inv([godly(3)], desc: godlyDesc)) == .use(quantity: qty, use: use))
        t.check("count dropped: next pop", p.next(inv([godly(2)], desc: godlyDesc)) == .use(quantity: qty, use: use))
        t.check("2 pops done: close", p.next(inv([godly(1)], desc: godlyDesc)) == .close)
        t.check("closed: finished", p.next(.closed) == .finished("Used 2 × Godly Potion"))

        var still = PotionPopper(plan: [("Godly Potion", 1)])
        _ = still.next(.closed); _ = still.next(inv([], desc: tele)); _ = still.next(inv([godly(1)], desc: tele))
        t.check("selection didn't change: click again, never Use", still.next(inv([godly(1)], desc: tele)) == .click(CGPoint(x: 0.44, y: 0.46)))
        t.check("still the teleporter: skip the potion", still.next(inv([godly(1)], desc: tele)) == .close)

        var gone = PotionPopper(plan: [("Godly Potion", PotionConfig.max), ("Warp Potion", 1)])
        _ = gone.next(.closed); _ = gone.next(inv([], desc: tele)); _ = gone.next(inv([godly(1)], desc: tele))
        _ = gone.next(inv([godly(1)], desc: godlyDesc))
        t.check("tile gone after Use (last one): next potion's search", gone.next(inv([], desc: godlyDesc)) == .search(search, "warp"))
        t.check("not in the inventory: keep waiting a moment", gone.next(inv([], desc: godlyDesc)) == .wait(500))
        _ = gone.next(inv([], desc: godlyDesc)); _ = gone.next(inv([], desc: godlyDesc))
        t.check("still nothing: done", gone.next(inv([], desc: godlyDesc)) == .close)
        t.check("summary", gone.next(.closed) == .finished("Used 1 × Godly Potion"))

        var stuck = PotionPopper(plan: [("Godly Potion", 5)])
        _ = stuck.next(.closed); _ = stuck.next(inv([], desc: tele)); _ = stuck.next(inv([godly(4)], desc: tele))
        _ = stuck.next(inv([godly(4)], desc: godlyDesc))
        t.check("Use did nothing once: try again", stuck.next(inv([godly(4)], desc: godlyDesc)) == .use(quantity: qty, use: use))
        t.check("twice: give up this potion", stuck.next(inv([godly(4)], desc: godlyDesc)) == .close)

        var wrong = PotionPopper(plan: [("Heavenly Potion", 1)])
        _ = wrong.next(.closed); _ = wrong.next(inv([], desc: tele))
        let one = PotionTile(name: "Heavenly Potion I", count: 1, center: CGPoint(x: 0.44, y: 0.46))
        t.check("only a different potion found: never clicked", wrong.next(inv([one], desc: tele)) == .wait(500))
    }
}
