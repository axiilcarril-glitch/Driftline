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
                PotionCatalog.all.contains("Miracle Rose") && PotionCatalog.all.count > 30)
        t.check("Godlike and the three Godly versions are separate (wiki names)",
                ["Godlike Potion", "Godly Potion (Zeus)", "Godly Potion (Poseidon)", "Godly Potion (Hades)"].allSatisfy(PotionCatalog.owners.contains)
                && !PotionCatalog.all.contains("Godly Potion"))
        t.check("Godly versions search 'godly', Godlike 'godlike'",
                PotionCatalog.searchWord("Godly Potion (Hades)") == "godly" && PotionCatalog.searchWord("Godlike Potion") == "godlike")
        t.check("the game shows every version as 'Godly Potion'", PotionCatalog.tileName("Godly Potion (Zeus)") == "Godly Potion")
        let back = try JSONDecoder().decode(PotionConfig.self, from: Data(#"{"enabled":true,"pops":{"Godly Potion (Zeus)":999}}"#.utf8))
        t.check("missing keys keep defaults", back.enabled && back.biomes == c.biomes && back.pops["Godly Potion (Zeus)"] == PotionConfig.max)
        let cfg = try JSONDecoder().decode(AppConfig.self, from: Data("{}".utf8))
        t.check("old config files load", cfg.potions == PotionConfig())
    }

    t.run("search word: one distinctive word, no Q, no space") {
        t.check("Godly Potion → godly", PotionCatalog.searchWord("Godly Potion") == "godly")
        t.check("Potion of Bound → bound", PotionCatalog.searchWord("Potion of Bound") == "bound")
        t.check("Red Moon Potion II → moon", PotionCatalog.searchWord("Red Moon Potion II") == "moon")
        t.check("digits typed on the digit keys", GameKey.letters("12") == [.d1, .d2] && GameKey.letters("q") == nil)
        t.check("all searchable keys exist", PotionCatalog.all.allSatisfy { GameKey.letters(PotionCatalog.searchWord($0)) != nil })
    }

    t.run("biome trigger: once per biome, only ticked ones") {
        var c = PotionConfig(); c.enabled = true; c.pops = ["Godlike Potion": 1]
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
        t.check("the selected one is Poseidon's (Lord of the Sea), not Zeus'",
                PotionCatalog.isVersion("Godly Potion (Poseidon)", description: sel.description)
                && !PotionCatalog.isVersion("Godly Potion (Zeus)", description: sel.description)
                && PotionCatalog.isVersion("Godlike Potion", description: sel.description))
        let closed = try PotionInventoryReader.read(Fixtures.cgImage("waiting-1"))
        t.check("fishing screen: inventory closed", !closed.isOpen)
    }

    t.run("pop steps: search, click the tile, confirm the selection, quantity 1, Use, until the count or the tile is gone") {
        let tabs = CGPoint(x: 0.66, y: 0.33), search = CGPoint(x: 0.7, y: 0.36), use = CGPoint(x: 0.355, y: 0.55), qty = CGPoint(x: 0.295, y: 0.55)
        let at = CGPoint(x: 0.44, y: 0.46)
        func inv(_ tiles: [PotionTile], desc: String, active: Bool = true, one: Bool = true) -> PotionObservation {
            .inventory(PotionScreen(isOpen: true, itemsActive: active, itemsTab: tabs, search: search, tiles: tiles, description: desc,
                                    use: use, quantity: qty, quantityIsOne: one))
        }
        let tele = "A Mysterious mechanical device that Teleports you to the location of a Suspicious Merchant"
        let sea = "Gives you 4 hours of [Lord of the Sea] -50% Luck, +75% Roll Speed"
        let warp = "Your rolling cooldown becomes instant for the next 2000 rolls"
        func godly(_ n: Int) -> PotionTile { PotionTile(name: "Godly Potion", count: n, center: at) }

        var p = PotionPopper(plan: [("Godly Potion (Poseidon)", 2)])
        t.check("opens the inventory", p.next(.closed) == .openInventory)
        t.check("Items tab", p.next(inv([], desc: "", active: false)) == .click(tabs))
        t.check("types the search word", p.next(inv([], desc: tele)) == .search(search, "godly"))
        t.check("clicks the tile", p.next(inv([godly(3)], desc: tele)) == .click(at))
        t.check("selection confirmed, quantity not 1: set it", p.next(inv([godly(3)], desc: sea, one: false)) == .setQuantity(qty))
        t.check("quantity reads 1: Use", p.next(inv([godly(3)], desc: sea)) == .use(use))
        t.check("description learned", p.learned["Godly Potion (Poseidon)"] == sea)
        t.check("count dropped: next pop", p.next(inv([godly(2)], desc: sea)) == .use(use))
        t.check("2 pops done: close", p.next(inv([godly(1)], desc: sea)) == .close)
        t.check("closed: finished", p.next(.closed) == .finished("Used 2 × Godly Potion (Poseidon)"))

        var q = PotionPopper(plan: [("Warp Potion", 1)])
        _ = q.next(.closed); _ = q.next(inv([], desc: tele))
        let w = PotionTile(name: "Warp Potion", count: 3, center: at)
        _ = q.next(inv([w], desc: tele))
        _ = q.next(inv([w], desc: warp, one: false)); _ = q.next(inv([w], desc: warp, one: false))
        t.check("quantity never reads 1: skip, never Use", q.next(inv([w], desc: warp, one: false)) == .close)

        var still = PotionPopper(plan: [("Warp Potion", 1)])
        _ = still.next(.closed); _ = still.next(inv([], desc: tele)); _ = still.next(inv([w], desc: tele))
        t.check("selection didn't change: click again, never Use", still.next(inv([w], desc: tele)) == .click(at))
        t.check("still the old item: skip the potion", still.next(inv([w], desc: tele)) == .close)
        t.check("summary says it was skipped", still.next(.closed) == .finished("No potion used. Not confirmed, skipped: Warp Potion"))

        // Review 2026-12-01: a failed click with ANOTHER potion still selected must never Use.
        var other = PotionPopper(plan: [("Warp Potion", 1)], known: ["Godly Potion (Poseidon)": sea])
        _ = other.next(.closed); _ = other.next(inv([], desc: sea)); _ = other.next(inv([w], desc: sea))
        t.check("Poseidon's text still there: click again", other.next(inv([w], desc: sea)) == .click(at))
        t.check("never Use on Poseidon's potion", other.next(inv([w], desc: sea)) == .close)
        var noisy = PotionPopper(plan: [("Warp Potion", 1)])
        _ = noisy.next(.closed); _ = noisy.next(inv([], desc: tele)); _ = noisy.next(inv([w], desc: tele))
        t.check("OCR noise on the same text is not a change", noisy.next(inv([w], desc: tele.replacingOccurrences(of: "Suspicious", with: "Suspiclous"))) == .click(at))

        var known = PotionPopper(plan: [("Warp Potion", 1)], known: ["Warp Potion": warp])
        _ = known.next(.closed); _ = known.next(inv([], desc: warp)); _ = known.next(inv([w], desc: warp))
        t.check("already selected and learned before: Use", known.next(inv([w], desc: warp)) == .use(use))

        var gone = PotionPopper(plan: [("Godly Potion (Poseidon)", PotionConfig.max), ("Warp Potion", 1)])
        _ = gone.next(.closed); _ = gone.next(inv([], desc: tele)); _ = gone.next(inv([godly(1)], desc: tele))
        _ = gone.next(inv([godly(1)], desc: sea))
        t.check("tile gone after Use (last one): next potion's search", gone.next(inv([], desc: sea)) == .search(search, "warp"))
        t.check("not in the inventory: keep waiting a moment", gone.next(inv([], desc: sea)) == .wait(500))
        _ = gone.next(inv([], desc: sea)); _ = gone.next(inv([], desc: sea))
        t.check("still nothing: done", gone.next(inv([], desc: sea)) == .close)
        t.check("summary", gone.next(.closed) == .finished("Used 1 × Godly Potion (Poseidon)"))

        var stuck = PotionPopper(plan: [("Godly Potion (Poseidon)", 5)])
        _ = stuck.next(.closed); _ = stuck.next(inv([], desc: tele)); _ = stuck.next(inv([godly(4)], desc: tele))
        _ = stuck.next(inv([godly(4)], desc: sea))
        t.check("Use did nothing once: try again", stuck.next(inv([godly(4)], desc: sea)) == .use(use))
        t.check("twice: give up this potion", stuck.next(inv([godly(4)], desc: sea)) == .close)

        var wrong = PotionPopper(plan: [("Heavenly Potion", 1)])
        _ = wrong.next(.closed); _ = wrong.next(inv([], desc: tele))
        let one = PotionTile(name: "Heavenly Potion I", count: 1, center: at)
        t.check("only a different potion found: never clicked", wrong.next(inv([one], desc: tele)) == .wait(500))
    }

    t.run("Godly versions: several 'Godly Potion' tiles, the description tells which one") {
        let search = CGPoint(x: 0.7, y: 0.36), use = CGPoint(x: 0.355, y: 0.55), qty = CGPoint(x: 0.295, y: 0.55)
        let a = CGPoint(x: 0.44, y: 0.46), b = CGPoint(x: 0.50, y: 0.46)
        func inv(_ desc: String, tiles: [PotionTile]? = nil) -> PotionObservation {
            .inventory(PotionScreen(isOpen: true, itemsActive: true, itemsTab: nil, search: search,
                                    tiles: tiles ?? [PotionTile(name: "Godly Potion", count: 2, center: a), PotionTile(name: "Godly Potion", count: 1, center: b)],
                                    description: desc, use: use, quantity: qty, quantityIsOne: true))
        }
        let tele = "A Mysterious mechanical device that Teleports you"
        let sea = "Gives you 4 hours of [Lord of the Sea] -50% Luck, +75% Roll Speed"
        let sky = "Gives you 4 hours of [Lord of the Sky] +200% Luck, +30% Roll Speed"
        var p = PotionPopper(plan: [("Godly Potion (Zeus)", 1)])
        _ = p.next(.closed)
        t.check("searches 'godly'", p.next(inv(tele, tiles: [])) == .search(search, "godly"))
        t.check("clicks the first Godly tile", p.next(inv(tele)) == .click(a))
        t.check("it's Poseidon's: try the next Godly tile, no Use", p.next(inv(sea)) == .click(b))
        t.check("Zeus' (Lord of the Sky): Use", p.next(inv(sky)) == .use(use))
        var slid = PotionPopper(plan: [("Godly Potion (Zeus)", PotionConfig.max)])
        _ = slid.next(.closed); _ = slid.next(inv(tele)); _ = slid.next(inv(tele)); _ = slid.next(inv(sea)); _ = slid.next(inv(sky))
        t.check("last Zeus used, Poseidon's tile slid into its place: stop, no Use",
                slid.next(inv(sea, tiles: [PotionTile(name: "Godly Potion", count: 2, center: a)])) == .close)
        var none = PotionPopper(plan: [("Godly Potion (Hades)", 1)])
        _ = none.next(.closed); _ = none.next(inv(tele)); _ = none.next(inv(tele))
        _ = none.next(inv(sea))
        t.check("no Hades among them: next potion, never Use", none.next(inv(sky)) == .close)
    }

    t.run("quantity field read by its pixels (owner's screenshots show 1)") {
        for name in ["search-godly", "godly-selected"] {
            let s = try PotionInventoryReader.read(Fixtures.cgImage(name, folder: "potions"))
            t.check("\(name): quantity reads 1", s.quantityIsOne)
        }
        // Same frame with a second glyph drawn in the field: "11" is not 1.
        let img = Fixtures.cgImage("godly-selected", folder: "potions")
        let ctx = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 600, y: img.height - 650, width: 3, height: 20))   // CG origin is bottom-left
        let eleven = try PotionInventoryReader.read(ctx.makeImage()!)
        t.check("two glyphs: not 1", !eleven.quantityIsOne)
    }
}

/// Owner 2026-12-01: Strange Controller / Biome Randomizer used like the potions (search, Use), every X
/// minutes (never below the game's cooldown: 20 / 35 min, wiki) and only outside the chosen biomes.
@MainActor
func biomeItemChecks(_ t: CheckRunner) {
    t.run("biome items: every X minutes, only outside the chosen biomes") {
        t.check("cooldowns from the wiki", BiomeItemCatalog.cooldownMinutes["Strange Controller"] == 20
                && BiomeItemCatalog.cooldownMinutes["Biome Randomizer"] == 35)
        t.check("searched by one word", PotionCatalog.searchWord("Strange Controller") == "controller"
                && PotionCatalog.searchWord("Biome Randomizer") == "randomizer")
        t.check("their tiles are recognised", PotionCatalog.canonical("Strange Contraller") == "Strange Controller")

        var c = PotionConfig()
        var timer = BiomeItemTimer()
        t.check("off by default: nothing due", timer.due(nowS: 0, biome: "Normal", config: c).isEmpty)
        c.itemMinutes["Strange Controller"] = 20
        c.itemMinutes["Biome Randomizer"] = 10            // below its cooldown: 35 counts
        t.check("first time: both due, in list order",
                timer.due(nowS: 0, biome: "Normal", config: c) == ["Strange Controller", "Biome Randomizer"])
        t.check("inside a chosen biome: never", timer.due(nowS: 0, biome: "Glitched", config: c).isEmpty)
        timer.used(["Strange Controller", "Biome Randomizer"], nowS: 0)
        t.check("19 min later: not yet", timer.due(nowS: 19 * 60, biome: "Normal", config: c).isEmpty)
        t.check("20 min: the Controller", timer.due(nowS: 20 * 60, biome: "Normal", config: c) == ["Strange Controller"])
        t.check("34 min: Randomizer still waits (35 min cooldown)",
                !timer.due(nowS: 34 * 60, biome: nil, config: c).contains("Biome Randomizer"))
        t.check("35 min: Randomizer", timer.due(nowS: 35 * 60, biome: nil, config: c).contains("Biome Randomizer"))

        let json = #"{"enabled":true,"itemMinutes":{"Strange Controller":30}}"#.data(using: .utf8)!
        let back = try? JSONDecoder().decode(PotionConfig.self, from: json)
        t.check("saved and read back", back?.itemMinutes["Strange Controller"] == 30)
        let old = try? JSONDecoder().decode(PotionConfig.self, from: #"{"enabled":true}"#.data(using: .utf8)!)
        t.check("older settings still load", old?.itemMinutes.isEmpty == true)
    }
}

/// Owner 2026-12-01 23:27: the Strange Controller was searched and clicked but never used — it was
/// already selected, so its description didn't change and it was "not confirmed". Biome items are
/// recognised by their own description words.
@MainActor
func biomeItemConfirmChecks(_ t: CheckRunner) {
    t.run("biome item already selected: recognised by its description, then used") {
        let search = CGPoint(x: 0.73, y: 0.37), tileP = CGPoint(x: 0.44, y: 0.46)
        let use = CGPoint(x: 0.3, y: 0.7), q = CGPoint(x: 0.2, y: 0.7)
        let ctrl = "A Dimension-Manipulating device, that seems somewhat unstable."
        func screen(_ d: String, _ tiles: [PotionTile], one: Bool = true) -> PotionObservation {
            .inventory(PotionScreen(isOpen: true, itemsActive: true, itemsTab: nil, search: search, tiles: tiles,
                                    description: d, use: use, quantity: q, quantityIsOne: one))
        }
        let tile = PotionTile(name: "Strange Controller", count: 1, center: tileP)
        var p = PotionPopper(plan: [("Strange Controller", 1)])
        t.check("search", p.next(screen(ctrl, [])) == .search(search, "controller"))
        t.check("click its tile", p.next(screen(ctrl, [tile])) == .click(tileP))
        t.check("same description (it was already selected): Use", p.next(screen(ctrl, [tile])) == .use(use))

        // Owner 2026-12-08: the Randomizer's real text (read in game), never used because a guessed one was expected.
        let rand = "A Fully Functional Dimension-Manipulating device."
        t.check("Randomizer: its real text", PotionCatalog.isSignature("Biome Randomizer", description: rand))
        t.check("Randomizer: never the Controller's text", !PotionCatalog.isSignature("Biome Randomizer", description: ctrl))
        t.check("Controller: never the Randomizer's text", !PotionCatalog.isSignature("Strange Controller", description: rand))
        let teleporter = "A Mysterious mechanical device that Teleports you to the merchant"
        let rTile = PotionTile(name: "Biome Randomizer", count: 1, center: tileP)
        var r = PotionPopper(plan: [("Biome Randomizer", 1)])
        _ = r.next(screen(teleporter, []))
        t.check("Randomizer (log 08:13): click its tile", r.next(screen(teleporter, [rTile])) == .click(tileP))
        t.check("Randomizer: its text shows after the click: Use", r.next(screen(rand, [rTile])) == .use(use))
        var r2 = PotionPopper(plan: [("Biome Randomizer", 1)])
        _ = r2.next(screen(rand, []))
        _ = r2.next(screen(rand, [rTile]))
        t.check("Randomizer already selected (log 08:48): Use", r2.next(screen(rand, [rTile])) == .use(use))
        var r3 = PotionPopper(plan: [("Biome Randomizer", 1)])
        _ = r3.next(screen(teleporter, []))
        _ = r3.next(screen(teleporter, [rTile]))
        t.check("Randomizer: the Merchant Teleporter's text still showing: never Use", r3.next(screen(teleporter, [rTile])) != .use(use))
        t.check("Controller: not a potion's text", !PotionCatalog.isSignature("Strange Controller", description: "Increases your luck by 50%"))

        var other = PotionPopper(plan: [("Strange Controller", 1)])
        _ = other.next(screen("Increases your luck by 50%", []))
        _ = other.next(screen("Increases your luck by 50%", [tile]))
        t.check("a potion still selected after the click: never Use", other.next(screen("Increases your luck by 50%", [tile])) != .use(use))
    }
}

/// Owner 2026-12-01 23:31: after the biome item, the inventory stayed open and fishing didn't resume.
/// A biome item has no quantity field like the potions: waiting for one never ended.
@MainActor
func biomeItemNoQuantityChecks(_ t: CheckRunner) {
    t.run("biome item: Use without a quantity field, then close") {
        let search = CGPoint(x: 0.73, y: 0.37), tileP = CGPoint(x: 0.44, y: 0.46), use = CGPoint(x: 0.3, y: 0.7)
        let ctrl = "A Dimension-Manipulating device, that seems somewhat unstable."
        func screen(_ tiles: [PotionTile], quantity: CGPoint? = nil) -> PotionObservation {
            .inventory(PotionScreen(isOpen: true, itemsActive: true, itemsTab: nil, search: search, tiles: tiles,
                                    description: ctrl, use: use, quantity: quantity, quantityIsOne: false))
        }
        let tile = PotionTile(name: "Strange Controller", count: 1, center: tileP)
        var p = PotionPopper(plan: [("Strange Controller", 1)])
        _ = p.next(screen([]))
        _ = p.next(screen([tile]))
        t.check("no quantity field: Use right away", p.next(screen([tile])) == .use(use))
        t.check("gone from the inventory: close", p.next(screen([])) == .close)
        var q = PotionPopper(plan: [("Strange Controller", 1)])
        _ = q.next(screen([], quantity: CGPoint(x: 0.2, y: 0.7)))
        _ = q.next(screen([tile], quantity: CGPoint(x: 0.2, y: 0.7)))
        t.check("a quantity field not reading 1: still Use (one item, never types)", q.next(screen([tile], quantity: CGPoint(x: 0.2, y: 0.7))) == .use(use))
    }
}
