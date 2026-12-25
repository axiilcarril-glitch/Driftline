import CoreGraphics
import Foundation
import DriftlineCore

/// The trip to Captain Flarg, from the owner's recording (2026-12-01 12:10): reset → "Respawn" →
/// walk to "Captain Flarg · Talk" → E → [Sell Fish] → Fishing Shop → per fish: tile, Sell, confirm.
@MainActor
func saleScreenChecks(_ t: CheckRunner) {
    t.run("sale trip screens (owner's recording)") {
        func read(_ n: String) throws -> SaleObservation { SaleScreenReader.read(try TextReader.read(Fixtures.cgImage(n, folder: "sale"))) }
        func near(_ p: CGPoint?, _ x: Double, _ y: Double, _ tol: Double = 0.015) -> Bool { p.map { abs($0.x - x) < tol && abs($0.y - y) < tol } ?? false }

        let r = try read("respawn")
        if case .respawnPrompt(let p) = r { t.check("respawn: 'Respawn' button", near(p, 0.4245, 0.4605), "\(p)") } else { t.check("respawn prompt", false, "\(r)") }
        t.check("Captain Flarg · Talk", try read("flarg-talk") == .talk)
        let d = try read("flarg-dialog")
        if case .dialog(let p) = d { t.check("dialog: [Sell Fish] button", near(p, 0.4975, 0.8565, 0.03), "\(p)") } else { t.check("dialog", false, "\(d)") }

        let s = try read("sale-shop")
        if case .shop(let shop) = s {
            let names = shop.tiles.map(\.text)
            t.check("shop: 20 fish tiles", names.count == 20, "\(names)")
            t.check("shop: notifications and tabs are not tiles", !names.contains { $0.contains("Sell") || $0.contains("sold") || $0 == "Buy" })
            t.check("shop: selected fish", shop.selected.map { FishSaleConfig.parse($0)?.fish.name == "Spiraldrift" } ?? false, "\(String(describing: shop.selected))")
            t.check("shop: Sell button (not the tab, not Sell All)", near(shop.sellButton, 0.2685, 0.7365), "\(String(describing: shop.sellButton))")
            t.check("shop: close cross", near(shop.close, 0.759, 0.264, 0.012), "\(String(describing: shop.close))")
        } else { t.check("shop", false, "\(s)") }

        let c = try read("sale-confirm")
        if case .confirm(let name, let sell, let cancel) = c {
            t.check("confirm: fish name", name == "Squibby", name)
            t.check("confirm: its Sell button", near(sell, 0.418, 0.579), "\(sell)")
            t.check("confirm: Cancel", near(cancel, 0.5835, 0.581), "\(String(describing: cancel))")
        } else { t.check("confirm", false, "\(c)") }

        let e = try read("sale-shop-empty")
        if case .shop(let shop) = e { t.check("empty shop: no tiles", shop.tiles.isEmpty, "\(shop.tiles.map(\.text))") } else { t.check("empty shop", false, "\(e)") }
    }
}

@MainActor
func saleTripChecks(_ t: CheckRunner) {
    t.run("sale trip") {
        var cfg = FishSaleConfig.lists
        cfg.sellFish = ["Rosefin"]; cfg.sellMutations = [FishSaleConfig.noMutation]
        let p = CGPoint(x: 0.5, y: 0.5)
        func tile(_ n: String, _ x: Double) -> TextBox { TextBox(text: n, rect: CGRect(x: x, y: 0.4, width: 0.05, height: 0.02)) }
        let rose = tile("Rosefin", 0.40), star = tile("Storfish", 0.48), tainted = tile("Tointed Rosefin", 0.56)
        let sellBtn = CGPoint(x: 0.27, y: 0.73), close = CGPoint(x: 0.76, y: 0.26)

        let shipped = FlargRoute(steps: [RouteStep(key: .w, down: true, atMs: 0), RouteStep(key: .w, down: false, atMs: 8000)], durationMs: 8000)
        var v = FishSaleTrip(config: cfg, builtIn: shipped)
        t.check("starts with a reset", v.next(.nothing, nowMs: 0) == .reset)
        t.check("clicks Respawn", v.next(.respawnPrompt(p), nowMs: 500) == .click(p))
        t.check("waits for the respawn", v.next(.nothing, nowMs: 800) == .wait(3000))
        t.check("sets the camera (Collection)", v.next(.nothing, nowMs: 4000) == .alignCamera)
        t.check("follows the route to Flarg", v.next(.nothing, nowMs: 4500) == .followRoute)
        t.check("Talk seen: press E", v.next(.talk, nowMs: 5000) == .press(.e))
        t.check("dialog: Sell Fish", v.next(.dialog(sellFish: p), nowMs: 6000) == .click(p))

        let shop1 = FishShopScreen(tiles: [rose, star, tainted], selected: "Spiraldrift", sellButton: sellBtn, close: close)
        t.check("selects the first fish to sell (not the Starfish, not the Tainted one)", v.next(.shop(shop1), nowMs: 7000) == .click(rose.center))
        var shop2 = shop1; shop2.selected = "Rosefin"
        t.check("selected: click Sell", v.next(.shop(shop2), nowMs: 7500) == .click(sellBtn))
        t.check("confirm for that fish: Sell", v.next(.confirm(name: "Rosefin", sell: p, cancel: close), nowMs: 8000) == .click(p))
        let shop3 = FishShopScreen(tiles: [star, tainted], selected: nil, sellButton: sellBtn, close: close)
        let look = v.next(.shop(shop3), nowMs: 9000)
        t.check("nothing to sell in view: scroll to check below first", { if case .scroll = look { true } else { false } }(), "\(look)")
        t.check("nothing new below: close the shop", v.next(.shop(shop3), nowMs: 9200) == .click(close))
        let done = v.next(.nothing, nowMs: 9500)
        t.check("finished: 1 sold", { if case .finished(let s) = done { s.contains("1") } else { false } }(), "\(done)")

        // A confirm for another fish than the one chosen is cancelled.
        var x = FishSaleTrip(config: cfg)
        _ = x.next(.nothing, nowMs: 0); _ = x.next(.talk, nowMs: 100); _ = x.next(.dialog(sellFish: p), nowMs: 200)
        _ = x.next(.shop(shop1), nowMs: 300); _ = x.next(.shop(shop2), nowMs: 400)
        t.check("confirm names another fish: Cancel", x.next(.confirm(name: "Starfish", sell: p, cancel: close), nowMs: 500) == .click(close))

        // Owner 2026-12-02 22:00: never stop looking for Flarg (a spawn a few studs off makes the route miss).
        var g = FishSaleTrip(config: cfg)
        var resets = 0, gaveUp = false, steps = 0
        while resets < 50 && steps < 20_000 {
            let cmd = g.next(.nothing, nowMs: steps * 1000)
            steps += 1
            if case .giveUp = cmd { gaveUp = true; break }
            if cmd == .reset { resets += 1 }
        }
        t.check("Flarg never found: still trying after 50 tries", !gaveUp && resets == 50, "resets \(resets) gave up \(gaveUp)")
    }
}

/// Owner (2026-12-01): record the route to Captain Flarg once — Driftline resets, the owner walks
/// with the keyboard, recording stops when "Captain Flarg · Talk" shows; sales replay it.
@MainActor
func routeChecks(_ t: CheckRunner) {
    t.run("route to Captain Flarg") {
        var r = RouteRecorder()
        r.key(code: GameKey.w.keyCode, down: true, isRepeat: false, atMs: 0)
        r.key(code: GameKey.w.keyCode, down: true, isRepeat: true, atMs: 30)        // key repeat: ignored
        r.key(code: GameKey.left.keyCode, down: true, isRepeat: false, atMs: 500)
        r.key(code: GameKey.left.keyCode, down: false, isRepeat: false, atMs: 650)
        r.key(code: 12, down: true, isRepeat: false, atMs: 700)                    // Q: never recorded
        r.key(code: GameKey.e.keyCode, down: true, isRepeat: false, atMs: 800)     // E: not a movement key
        r.key(code: GameKey.space.keyCode, down: true, isRepeat: false, atMs: 900)
        let route = r.finish(atMs: 2000)                                            // W and Space still held → released at the end
        t.check("movement keys only, repeats ignored",
                route.steps == [RouteStep(key: .w, down: true, atMs: 0), RouteStep(key: .left, down: true, atMs: 500),
                                RouteStep(key: .left, down: false, atMs: 650), RouteStep(key: .space, down: true, atMs: 900),
                                RouteStep(key: .w, down: false, atMs: 2000), RouteStep(key: .space, down: false, atMs: 2000)], "\(route.steps)")
        t.check("length and presses", route.durationMs == 2000 && route.presses == 3)
        var empty = RouteRecorder()
        t.check("nothing pressed: no route", empty.finish(atMs: 5000).steps.isEmpty)

        var cfg = FishSaleConfig.lists
        t.check("no route recorded by default", cfg.route == nil)
        cfg.route = route
        let back = try JSONDecoder().decode(FishSaleConfig.self, from: try JSONEncoder().encode(cfg))
        t.check("route saved with the settings", back.route == route)

        // The trip replays the route instead of searching.
        var v = FishSaleTrip(config: cfg)
        _ = v.next(.nothing, nowMs: 0)                                  // reset
        _ = v.next(.respawnPrompt(CGPoint(x: 0.4, y: 0.4)), nowMs: 500) // Respawn
        _ = v.next(.nothing, nowMs: 800)                                // wait for the spawn
        t.check("first sets the camera (Collection)", v.next(.nothing, nowMs: 4000) == .alignCamera)
        t.check("then follows the recorded route", v.next(.nothing, nowMs: 5000) == .followRoute)
        t.check("Talk at the end: E", v.next(.talk, nowMs: 6500) == .press(.e))

        // Not there at the end: Collection and the route again. Owner 2026-12-08: never the old search
        // walk or steps around, only Collection and the route.
        var m = FishSaleTrip(config: cfg)
        var cmds: [SaleCommand] = []
        var now = 0
        while cmds.filter({ $0 == .reset }).count < 31 {
            let c = m.next(.nothing, nowMs: now); now += 600
            if c == .alignCamera { m.cameraSet(true) }
            cmds.append(c)
            if case .giveUp = c { break }
        }
        let routes = cmds.filter { $0 == .followRoute }.count
        let aligns = cmds.filter { $0 == .alignCamera }.count
        let gaveUp = cmds.contains { if case .giveUp = $0 { true } else { false } }
        t.check("30 tries: Collection and the route each time, never gives up", routes == 30 && aligns == 30 && !gaveUp,
                "routes \(routes) aligns \(aligns) last \(cmds.last!)")
        t.check("only reset, Respawn, Collection, route and waits", cmds.allSatisfy { c in
            switch c { case .reset, .alignCamera, .followRoute, .wait: true; default: false } }, "\(Set(cmds.map { "\($0)" }))")
    }
}

/// Owner (2026-12-01): one route recorded by the owner, shipped to every user. Walk speeds differ
/// (speed potions, gears): faster players stop as soon as "Talk" shows (app side); slower ones
/// get a few short steps forward after the route.
@MainActor
func builtInRouteChecks(_ t: CheckRunner) {
    t.run("built-in route") {
        let shipped = FlargRoute(steps: [RouteStep(key: .w, down: true, atMs: 0), RouteStep(key: .w, down: false, atMs: 8000)], durationMs: 8000)
        var cfg = FishSaleConfig.lists
        cfg.route = nil
        t.check("no own route: the built-in one is used", cfg.effectiveRoute(builtIn: shipped) == shipped)
        let own = FlargRoute(steps: [RouteStep(key: .d, down: true, atMs: 0), RouteStep(key: .d, down: false, atMs: 100)], durationMs: 100)
        cfg.route = own
        t.check("an own route wins over the built-in one", cfg.effectiveRoute(builtIn: shipped) == own)
        cfg.route = nil
        t.check("neither: no route", cfg.effectiveRoute(builtIn: nil) == nil)
        var none = FishSaleTrip(config: cfg, builtIn: nil)
        _ = none.next(.nothing, nowMs: 0); _ = none.next(.respawnPrompt(CGPoint(x: 0.4, y: 0.4)), nowMs: 500)
        let noRoute = none.next(.nothing, nowMs: 800)
        t.check("no route at all: selling stops (no search walk)", { if case .giveUp = noRoute { true } else { false } }(), "\(noRoute)")

        var v = FishSaleTrip(config: cfg, builtIn: shipped)
        _ = v.next(.nothing, nowMs: 0); _ = v.next(.respawnPrompt(CGPoint(x: 0.4, y: 0.4)), nowMs: 500); _ = v.next(.nothing, nowMs: 800)
        t.check("built-in route: align, then follow", v.next(.nothing, nowMs: 4000) == .alignCamera && v.next(.nothing, nowMs: 5000) == .followRoute)
        t.check("route over, no Talk yet: look", v.next(.nothing, nowMs: 9000) == .wait(500))
        t.check("and look again (a slower walker arrives a moment later)", v.next(.nothing, nowMs: 9500) == .wait(500))
        t.check("Talk appears: E", v.next(.talk, nowMs: 10_200) == .press(.e))
    }
}

/// Owner (2026-12-01 14:37): after E, Flarg's text shows before his buttons, with "Captain Flarg ·
/// Talk" still visible behind; E was pressed again (restarting the dialog) and the trip reset.
@MainActor
func dialogOpeningChecks(_ t: CheckRunner) {
    t.run("Flarg's dialog opening") {
        let boxes = ["Captain Flarg", "Talk", "Coptain Flarg", "Arrrrrrrrrr... What do you want??", "Click to skip."]
            .enumerated().map { TextBox(text: $1, rect: CGRect(x: 0.4, y: 0.47 + Double($0) * 0.05, width: 0.1, height: 0.02)) }
        t.check("text without buttons yet: the dialog is opening", SaleScreenReader.read(boxes) == .dialogOpening(skip: boxes[4].center))
        let shipped = FlargRoute(steps: [RouteStep(key: .w, down: true, atMs: 0), RouteStep(key: .w, down: false, atMs: 800)], durationMs: 800)
        var v = FishSaleTrip(config: FishSaleConfig.lists, builtIn: shipped)
        _ = v.next(.nothing, nowMs: 0)                                   // reset
        _ = v.next(.respawnPrompt(CGPoint(x: 0.4, y: 0.4)), nowMs: 50)   // Respawn
        _ = v.next(.nothing, nowMs: 80)                                  // wait for the spawn
        _ = v.next(.nothing, nowMs: 90); v.cameraSet(true)               // Collection
        _ = v.next(.nothing, nowMs: 95)                                  // route
        t.check("Talk: E", v.next(.talk, nowMs: 100) == .press(.e))
        var pressedAgain = false
        for i in 1...20 { if v.next(.dialogOpening(skip: nil), nowMs: 100 + i * 500) == .press(.e) { pressedAgain = true } }
        t.check("while it opens, E is never pressed again", !pressedAgain)
        t.check("buttons shown: Sell Fish", v.next(.dialog(sellFish: CGPoint(x: 0.5, y: 0.88)), nowMs: 11_000) == .click(CGPoint(x: 0.5, y: 0.88)))
    }

    t.run("Flarg's dialog: Sell Fish found even when OCR splits or garbles it (owner 18:10: never clicked)") {
        func box(_ s: String, _ x: Double, _ y: Double = 0.85) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: y, width: 0.08, height: 0.028)) }
        let base = [box("Coptain Flarg", 0.385, 0.65), box("Arrrrrrrrrr... What do you want??", 0.38, 0.69), box("Click to skip.", 0.384, 0.786)]
        let split = SaleScreenReader.read(base + [box("/ Open Shop j", 0.27), box("Y Sell", 0.44), box("Fishy", 0.50), box("¡ Leove |", 0.62)])
        if case .dialog(let p) = split { t.check("'Sell' + 'Fish' side by side: between them", abs(p.x - 0.52) < 0.03, "\(p)") } else { t.check("'Sell' + 'Fish' side by side", false, "\(split)") }
        let garbled = SaleScreenReader.read(base + [box("/ Open Shop j", 0.27), box("Y Se!! Fi$hy", 0.44), box("¡ Leove |", 0.62)])
        if case .dialog(let p) = garbled { t.check("unreadable: halfway between Open Shop and Leave", abs(p.x - 0.35 - 0.0) < 0.2 && abs(p.x - (0.31 + 0.66) / 2) < 0.01, "\(p)") }
        else { t.check("unreadable: halfway between Open Shop and Leave", false, "\(garbled)") }
        let fixture = SaleScreenReader.read(try TextReader.read(Fixtures.cgImage("flarg-dialog", folder: "sale")))
        if case .dialog(let p) = fixture { t.check("owner's screenshot still reads Sell Fish", abs(p.x - 0.4975) < 0.02, "\(p)") } else { t.check("owner's screenshot", false, "\(fixture)") }

        var v = FishSaleTrip(config: FishSaleConfig.lists, builtIn: nil)
        _ = v.next(.nothing, nowMs: 0); _ = v.next(.respawnPrompt(CGPoint(x: 0.4, y: 0.4)), nowMs: 50); _ = v.next(.nothing, nowMs: 80)
        _ = v.next(.talk, nowMs: 100)
        let skip = CGPoint(x: 0.4, y: 0.79)
        t.check("buttons not there yet: wait first", v.next(.dialogOpening(skip: skip), nowMs: 1_000) == .wait(400))
        t.check("still nothing after 3 s: click 'Click to skip'", v.next(.dialogOpening(skip: skip), nowMs: 4_100) == .click(skip))
        t.check("not again right away", v.next(.dialogOpening(skip: skip), nowMs: 4_600) == .wait(400))
        var stuck = false
        var reset = false
        for i in 0..<60 {
            let c = v.next(.dialogOpening(skip: skip), nowMs: 5_000 + i * 500)
            if c == .reset { reset = true; break }
            if c == .press(.e) { stuck = true }
        }
        t.check("no buttons ever: reset and try again (never waits forever)", reset && !stuck)
    }
}

/// Owner 18:15: Sell Fish opened the shop, Driftline clicked Spinepuff, then one frame without the shop
/// read ended the trip ("Nothing sold").
@MainActor
func shopBlinkChecks(_ t: CheckRunner) {
    t.run("one unreadable frame doesn't end the sale") {
        var cfg = FishSaleConfig.lists; cfg.sellFish = ["Spinepuff"]
        var v = FishSaleTrip(config: cfg, builtIn: nil)
        let tile = TextBox(text: "Spinepuff", rect: CGRect(x: 0.40, y: 0.42, width: 0.06, height: 0.02))
        let shop = FishShopScreen(tiles: [tile], selected: nil, sellButton: CGPoint(x: 0.27, y: 0.75), close: CGPoint(x: 0.76, y: 0.27))
        t.check("clicks Spinepuff", v.next(.shop(shop), nowMs: 0) == .click(tile.center))
        t.check("shop not read once: wait, don't finish", v.next(.nothing, nowMs: 700) == .wait(400))
        var sel = shop; sel.selected = "Spinepuff"
        t.check("shop back, Spinepuff selected: Sell", v.next(.shop(sel), nowMs: 1_200) == .click(CGPoint(x: 0.27, y: 0.75)))
        var gone = FishSaleTrip(config: cfg, builtIn: nil)
        _ = gone.next(.shop(shop), nowMs: 0)
        var finished = false
        for i in 1...8 { if case .finished = gone.next(.nothing, nowMs: i * 500) { finished = true; break } }
        t.check("really gone for several frames: finished", finished)
        let sellAllMisread = [TextBox(text: "Sell Al", rect: CGRect(x: 0.31, y: 0.74, width: 0.07, height: 0.03)), tile]
        if case .shop = SaleScreenReader.read(sellAllMisread) { t.check("'Sell Al' still the shop", true) } else { t.check("'Sell Al' still the shop", false) }
    }
}

/// Owner 18:32: the shop stayed open but "Sell All" wasn't read for 3 s, so the sale ended after 2 fish.
/// And: everything set to sell → press Sell All.
@MainActor
func sellAllChecks(_ t: CheckRunner) {
    t.run("shop recognised by its title; Sell All when everything is set to sell") {
        func box(_ s: String, _ x: Double, _ y: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: y, width: 0.08, height: 0.025)) }
        let open = [box("Fishing Shop", 0.23, 0.26), box("Buy", 0.47, 0.30), box("Sell", 0.66, 0.30), box("Spinepuff", 0.40, 0.43)]
        t.check("title but no Sell All read: still the shop (wait, don't leave)", SaleScreenReader.read(open) == .shopOpen)
        var cfg = FishSaleConfig.lists; cfg.sellFish = ["Spinepuff"]
        var v = FishSaleTrip(config: cfg, builtIn: nil)
        let tile = TextBox(text: "Spinepuff", rect: CGRect(x: 0.40, y: 0.42, width: 0.06, height: 0.02))
        let shop = FishShopScreen(tiles: [tile], selected: nil, sellButton: CGPoint(x: 0.27, y: 0.75), close: CGPoint(x: 0.76, y: 0.27))
        _ = v.next(.shop(shop), nowMs: 0)
        var left = false
        for i in 1...20 { if case .finished = v.next(.shopOpen, nowMs: i * 500) { left = true } }
        t.check("shop title still there: never leaves", !left)

        var all = FishSaleConfig.lists
        all.sellFish = Set(FishCatalog.all.map(\.name)); all.sellMutations = Set([FishSaleConfig.noMutation] + FishMutation.allCases.map(\.rawValue))
        t.check("everything ticked = sell all", all.sellsEverything && !FishSaleConfig.lists.sellsEverything)
        var a = FishSaleTrip(config: all, builtIn: nil)
        var withAll = shop; withAll.sellAllButton = CGPoint(x: 0.35, y: 0.75)
        // Owner 2026-12-02: Sell All never emptied the shop (no confirm, or a confirm and nothing sold):
        // one by one, each fish checked, even with everything ticked.
        t.check("everything ticked: one by one, never Sell All", a.next(.shop(withAll), nowMs: 0) == .click(tile.center))
        t.check("a confirm naming no fish is never accepted", a.next(.confirm(name: "", sell: CGPoint(x: 0.42, y: 0.59), cancel: CGPoint(x: 0.58, y: 0.59)), nowMs: 800) == .click(CGPoint(x: 0.58, y: 0.59)))
        var notAll = FishSaleTrip(config: cfg, builtIn: nil)
        t.check("not everything ticked: never Sell All", notAll.next(.shop(withAll), nowMs: 0) == .click(tile.center))
    }
}

/// Owner 18:45: mutated fish weren't sold — the grid shows 3 rows, the rest (mutated ones at the bottom)
/// needs scrolling. And OCR misreads like "Turtio", "Cwrosse".
@MainActor
func shopScrollChecks(_ t: CheckRunner) {
    t.run("scroll the shop grid to reach fish below; tolerant names") {
        func tile(_ s: String, _ x: Double, _ y: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: y, width: 0.06, height: 0.02)) }
        var cfg = FishSaleConfig.lists; cfg.sellFish = ["Rosefin"]; cfg.sellMutations = ["Charred"]
        let top = [tile("Spinepuff", 0.40, 0.43), tile("Marlin", 0.48, 0.43), tile("Moonfish", 0.55, 0.55)]
        let close = CGPoint(x: 0.76, y: 0.27)
        func shop(_ t: [TextBox]) -> SaleObservation { .shop(FishShopScreen(tiles: t, selected: nil, sellButton: CGPoint(x: 0.27, y: 0.75), close: close)) }
        var v = FishSaleTrip(config: cfg, builtIn: nil)
        let first = v.next(shop(top), nowMs: 0)
        if case .scroll(let at, let lines) = first { t.check("nothing to sell in view: scroll the grid down", lines > 0 && abs(at.y - 0.47) < 0.1, "\(first)") }
        else { t.check("nothing to sell in view: scroll the grid down", false, "\(first)") }
        let charred = TextBox(text: "Charred Rosefin", rect: CGRect(x: 0.40, y: 0.68, width: 0.06, height: 0.04))
        t.check("a Charred Rosefin appears below: click it", v.next(shop([tile("Moonfish", 0.55, 0.43), charred]), nowMs: 800) == .click(charred.center))

        var bottom = FishSaleTrip(config: cfg, builtIn: nil)
        _ = bottom.next(shop(top), nowMs: 0)
        t.check("scrolling changed nothing: bottom reached, close", bottom.next(shop(top), nowMs: 800) == .click(close))

        t.check("'Turtio' is Turtlo", FishSaleConfig.parse("Turtio")?.fish.name == "Turtlo")
        t.check("'Cwrosse' is Gwrasse", FishSaleConfig.parse("Cwrosse")?.fish.name == "Gwrasse")
        t.check("'Skull Seohorse' is Skull Seahorse", FishSaleConfig.parse("Skull Seohorse")?.fish.name == "Skull Seahorse")
    }
}

@MainActor
func foldCollisionChecks(_ t: CheckRunner) {
    t.run("tolerant name folding keeps every fish and mutation distinct") {
        let fish = FishCatalog.all.map { FishSaleConfig.parse($0.name)?.fish.name }
        t.check("every fish parses to itself", zip(fish, FishCatalog.all).allSatisfy { $0 == $1.name })
        for m in FishMutation.allCases {
            t.check("\(m.rawValue) Rosefin", FishSaleConfig.parse("\(m.rawValue) Rosefin").map { $0.mutation == m && $0.fish.name == "Rosefin" } ?? false)
        }
    }
}

/// Owner 19:01: "Sell AlI" (capital i) wasn't taken for Sell All, the shop looked unreadable, the sale stopped.
@MainActor
func sellAllSpellingChecks(_ t: CheckRunner) {
    t.run("Sell All read in its OCR spellings") {
        for s in ["Sell All", "Sell AlI", "Sell Al", "SellAll", "Sel All", "Sell Ali", "Sell AIl"] {
            let boxes = [TextBox(text: s, rect: CGRect(x: 0.31, y: 0.74, width: 0.07, height: 0.03)),
                         TextBox(text: "Rosefin", rect: CGRect(x: 0.40, y: 0.43, width: 0.06, height: 0.02))]
            if case .shop = SaleScreenReader.read(boxes) { t.check("'\(s)'", true) } else { t.check("'\(s)'", false) }
        }
        for s in ["Sell", "Sell Fish", "Sells for 10"] {
            t.check("'\(s)' is not Sell All", !SaleScreenReader.isSellAll(s))
        }
    }
}

/// Owner 2026-12-01 23:03 (hotfix): "la macro ne vend pas tous les poissons". Sell All was clicked, the game
/// showed no confirm; the next fish's own confirm was taken for Sell All's, that fish stayed "pending", and
/// once it was gone from the grid the sale closed the shop with the rest unsold.
@MainActor
func sellAllNoConfirmChecks(_ t: CheckRunner) {
    t.run("Sell All without a confirm: sell one by one, all of them") {
        func tile(_ s: String, _ x: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: 0.43, width: 0.06, height: 0.02)) }
        var all = FishSaleConfig.lists
        all.sellFish = Set(FishCatalog.all.map(\.name)); all.sellMutations = Set([FishSaleConfig.noMutation] + FishMutation.allCases.map(\.rawValue))
        let sellB = CGPoint(x: 0.27, y: 0.75), allB = CGPoint(x: 0.35, y: 0.75), okB = CGPoint(x: 0.43, y: 0.58)
        let sun = tile("Sunfish", 0.41), marlin = tile("Marlin", 0.48)
        func shop(_ tiles: [TextBox], _ sel: String? = nil) -> SaleObservation {
            .shop(FishShopScreen(tiles: tiles, selected: sel, sellButton: sellB, close: CGPoint(x: 0.76, y: 0.29), sellAllButton: allB))
        }
        var v = FishSaleTrip(config: all, builtIn: nil)
        t.check("one by one from the start", v.next(shop([sun, marlin]), nowMs: 0) == .click(sun.center))
        t.check("Sunfish selected: Sell", v.next(shop([sun, marlin], "Sunfish"), nowMs: 4_000) == .click(sellB))
        t.check("its confirm: Sell", v.next(.confirm(name: "Sunfish", sell: okB, cancel: nil), nowMs: 4_800) == .click(okB))
        t.check("Sunfish gone: next fish, not the end", v.next(shop([marlin]), nowMs: 5_600) == .click(marlin.center))

        t.check("nothing counted as 'everything'", v.sold["everything (Sell All)"] == nil && v.sold["Sunfish"] == 1)
        _ = okB

        var cfg = FishSaleConfig.lists; cfg.sellFish = ["Sunfish", "Marlin"]
        var p = FishSaleTrip(config: cfg, builtIn: nil)
        _ = p.next(shop([sun, marlin]), nowMs: 0)                     // clicks Sunfish
        t.check("chosen fish vanished from the grid: move on", p.next(shop([marlin]), nowMs: 800) == .click(marlin.center))
    }
}

/// Owner 2026-12-01 23:29: users don't record the way to Captain Flarg — the owner does, and it ships
/// with the app.
@MainActor
func shippedRouteChecks(_ t: CheckRunner) {
    t.run("the owner's route ships with the app") {
        for (name, route) in [("Flarg", FlargRoute.builtIn), ("the spot", SpotRoute.builtIn), ("Jake", JakeRoute.builtIn)] {
            guard let r = route else { t.check("a built-in route exists: \(name)", false); continue }
            t.check("\(name): movement keys only", r.steps.allSatisfy { RouteRecorder.allowed.contains($0.key) })
            let held = r.steps.reduce(into: [GameKey: Int]()) { $0[$1.key, default: 0] += $1.down ? 1 : -1 }
            t.check("\(name): every key pressed is released", held.values.allSatisfy { $0 == 0 })
            t.check("\(name): in time order, within its length", zip(r.steps, r.steps.dropFirst()).allSatisfy { $0.atMs <= $1.atMs }
                    && (r.steps.last?.atMs ?? 0) <= r.durationMs)
        }
        t.check("a new user (no own route) follows it", FishSaleConfig.lists.effectiveRoute() == FlargRoute.builtIn)
    }
}

/// Owner 2026-12-01 23:49: "sell all" settings, yet Octo, Monk Fish, Gwrasse and Duskray stayed.
/// The confirm's name was misread ("weighing 23.8?" — the name was on the question's line —, "Fish"
/// for Monk Fish): the sale cancelled and skipped those fish for good. And "Duskrov"/"Ouskroy" weren't
/// recognised as Duskray.
@MainActor
func saleMisreadChecks(_ t: CheckRunner) {
    t.run("misread names don't keep fish unsold") {
        func box(_ s: String, _ x: Double, _ y: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: y, width: 0.2, height: 0.025)) }
        let split = [box("Sell Confirm", 0.45, 0.40), box("Do you really want to sell \"Octo", 0.40, 0.47),
                     box("weighing 23.8?\" kg", 0.42, 0.50), box("Sell", 0.42, 0.57), box("Cancel", 0.55, 0.57)]
        if case .confirm(let name, _, _) = SaleScreenReader.read(split) { t.check("name on the question's line: Octo", name == "Octo", name) }
        else { t.check("name on the question's line: Octo", false) }

        for (read, fish) in [("Duskrov", "Duskray"), ("Ouskroy", "Duskray"), ("Duskroy", "Duskray"), ("Pironho", "Piranha")] {
            t.check("'\(read)' is \(fish)", FishSaleConfig.parse(read)?.fish.name == fish, "\(String(describing: FishSaleConfig.parse(read)?.fish.name))")
        }
        t.check("a real other name still differs", FishSaleConfig.parse("Moonfish")?.fish.name == "Moonfish")

        var cfg = FishSaleConfig.lists; cfg.sellFish = ["Monk Fish", "Gwrasse", "Moonfish"]
        let ok = CGPoint(x: 0.43, y: 0.58), cancel = CGPoint(x: 0.57, y: 0.58), sellB = CGPoint(x: 0.27, y: 0.75)
        let monk = TextBox(text: "Monk Fish", rect: CGRect(x: 0.40, y: 0.43, width: 0.06, height: 0.02))
        let shop = FishShopScreen(tiles: [monk], selected: nil, sellButton: sellB, close: nil)
        var v = FishSaleTrip(config: cfg, builtIn: nil)
        _ = v.next(.shop(shop), nowMs: 0)
        var sel = shop; sel.selected = "Monk Fish"
        _ = v.next(.shop(sel), nowMs: 800)
        t.check("confirm read as 'Fish' for Monk Fish: Sell", v.next(.confirm(name: "Fish", sell: ok, cancel: cancel), nowMs: 1_600) == .click(ok))

        var w = FishSaleTrip(config: cfg, builtIn: nil)
        _ = w.next(.shop(shop), nowMs: 0)
        _ = w.next(.shop(sel), nowMs: 800)
        t.check("confirm names another fish: Cancel", w.next(.confirm(name: "Rosefin", sell: ok, cancel: cancel), nowMs: 1_600) == .click(cancel))
        t.check("…and Monk Fish is tried again later", w.next(.shop(shop), nowMs: 2_400) == .click(monk.center))
    }
}

/// Owner 2026-12-02 13:05: some fish (Sunfish, Squibby, Emberfin, Stonefish) stayed unsold every trip:
/// their tile was clicked but the left panel's name wasn't read, so Sell was never pressed and the
/// fish was skipped. When the panel can't be read, press Sell: the confirm dialog still checks the name.
@MainActor
func unreadPanelChecks(_ t: CheckRunner) {
    t.run("left panel unreadable: press Sell, the confirm checks the fish") {
        var cfg = FishSaleConfig.lists; cfg.sellFish = ["Sunfish", "Octo"]
        var v = FishSaleTrip(config: cfg, builtIn: nil)
        let sun = TextBox(text: "Sunfish", rect: CGRect(x: 0.40, y: 0.42, width: 0.05, height: 0.02))
        let octo = TextBox(text: "Octo", rect: CGRect(x: 0.48, y: 0.42, width: 0.03, height: 0.02))
        let sellB = CGPoint(x: 0.27, y: 0.75)
        let shop = SaleObservation.shop(FishShopScreen(tiles: [sun, octo], selected: nil, sellButton: sellB, close: CGPoint(x: 0.76, y: 0.28)))
        t.check("clicks Sunfish", v.next(shop, nowMs: 0) == .click(sun.center))
        t.check("panel not read: clicks the tile once more", v.next(shop, nowMs: 900) == .click(sun.center))
        t.check("still not read: Sell anyway", v.next(shop, nowMs: 1_800) == .click(sellB))
        let sell = CGPoint(x: 0.42, y: 0.59)
        t.check("confirm names Sunfish: sold", v.next(.confirm(name: "Sunfish", sell: sell, cancel: CGPoint(x: 0.58, y: 0.59)), nowMs: 2_700) == .click(sell))
        t.check("counted", v.sold["Sunfish"] == 1)

        var w = FishSaleTrip(config: cfg, builtIn: nil)
        _ = w.next(shop, nowMs: 0); _ = w.next(shop, nowMs: 900); _ = w.next(shop, nowMs: 1_800)
        let cancel = CGPoint(x: 0.58, y: 0.59)
        t.check("confirm names another fish: Cancel", w.next(.confirm(name: "Octo", sell: sell, cancel: cancel), nowMs: 2_700) == .click(cancel))

        var k = FishSaleTrip(config: cfg, builtIn: nil)
        var named = FishShopScreen(tiles: [sun, octo], selected: "Pelican Eel", sellButton: sellB, close: nil)
        _ = k.next(.shop(named), nowMs: 0)
        var pressed = false
        for i in 1...6 { if k.next(.shop(named), nowMs: i * 900) == .click(sellB) { pressed = true } }
        t.check("panel read as another fish: never Sell", !pressed)
        named.selected = nil
        t.check("why a fish was skipped is kept for the log", k.notes.contains { $0.contains("Sunfish") && $0.contains("Pelican Eel") })
    }
}

/// Owner 2026-12-02 16:29: the tile reads "Zebream", the confirm "Ruffled Zebream weighing 14.7": the tile
/// hides the mutation, so the fish was skipped. The owner sells mutated fish (their settings allow it).
@MainActor
func mutatedConfirmChecks(_ t: CheckRunner) {
    t.run("confirm adds the mutation the tile hides") {
        var cfg = FishSaleConfig.lists; cfg.sellFish = ["Zebream", "Sharko"]
        cfg.sellMutations = [FishSaleConfig.noMutation, "Ruffled", "Tainted"]
        let zeb = TextBox(text: "Zebream", rect: CGRect(x: 0.40, y: 0.42, width: 0.05, height: 0.02))
        let sellB = CGPoint(x: 0.27, y: 0.75), sell = CGPoint(x: 0.42, y: 0.59), cancel = CGPoint(x: 0.58, y: 0.59)
        func trip() -> FishSaleTrip {
            var v = FishSaleTrip(config: cfg, builtIn: nil)
            let shop = SaleObservation.shop(FishShopScreen(tiles: [zeb], selected: "Zebream", sellButton: sellB, close: nil))
            for i in 0..<4 { if v.next(shop, nowMs: i * 900) == .click(sellB) { break } }
            return v
        }
        var a = trip()
        t.check("'Ruffled Zebream' for a 'Zebream' tile, Ruffled allowed: Sell",
                a.next(.confirm(name: "Ruffled Zebream", sell: sell, cancel: cancel), nowMs: 4_000) == .click(sell))
        t.check("counted with its mutation", a.sold["Ruffled Zebream"] == 1, "\(a.sold)")

        var noRuffled = cfg; noRuffled.sellMutations = [FishSaleConfig.noMutation]
        var b = FishSaleTrip(config: noRuffled, builtIn: nil)
        let shop = SaleObservation.shop(FishShopScreen(tiles: [zeb], selected: "Zebream", sellButton: sellB, close: nil))
        for i in 0..<4 { if b.next(shop, nowMs: i * 900) == .click(sellB) { break } }
        t.check("Ruffled not allowed in the settings: Cancel",
                b.next(.confirm(name: "Ruffled Zebream", sell: sell, cancel: cancel), nowMs: 4_000) == .click(cancel))

        var c = trip()
        t.check("another species, even mutated: Cancel",
                c.next(.confirm(name: "Tainted Sharko", sell: sell, cancel: cancel), nowMs: 4_000) == .click(cancel))
    }
}

/// Owner 2026-12-08: after a missed route, the old search (steps around, camera tilts, walks) must go:
/// only Collection and the route. And the route is never followed when Collection didn't open: the
/// camera would look another way and the route would miss.
@MainActor
func nearFlargChecks(_ t: CheckRunner) {
    t.run("route ended without Flarg: look, then reset; Collection required") {
        let shipped = FlargRoute(steps: [RouteStep(key: .w, down: true, atMs: 0), RouteStep(key: .w, down: false, atMs: 8000)], durationMs: 8000)
        var cfg = FishSaleConfig.lists; cfg.route = nil
        var v = FishSaleTrip(config: cfg, builtIn: shipped)
        _ = v.next(.nothing, nowMs: 0); _ = v.next(.respawnPrompt(CGPoint(x: 0.4, y: 0.4)), nowMs: 500); _ = v.next(.nothing, nowMs: 800)
        _ = v.next(.nothing, nowMs: 4000); v.cameraSet(true); _ = v.next(.nothing, nowMs: 5000)   // Collection, route
        var cmds: [SaleCommand] = []
        for i in 0..<40 {
            let c = v.next(.nothing, nowMs: 9_000 + i * 700)
            cmds.append(c)
            if c == .reset { break }
        }
        t.check("no Talk: a few looks, then a reset", cmds.last == .reset && cmds.dropLast().allSatisfy { if case .wait = $0 { true } else { false } } && cmds.count <= 8, "\(cmds)")
        var w = FishSaleTrip(config: cfg, builtIn: shipped)
        _ = w.next(.nothing, nowMs: 0); _ = w.next(.respawnPrompt(CGPoint(x: 0.4, y: 0.4)), nowMs: 500); _ = w.next(.nothing, nowMs: 800)
        _ = w.next(.nothing, nowMs: 4000); w.cameraSet(true); _ = w.next(.nothing, nowMs: 5000)
        _ = w.next(.nothing, nowMs: 9_000)
        t.check("Talk while looking: E", w.next(.talk, nowMs: 9_500) == .press(.e))

        var c = FishSaleTrip(config: cfg, builtIn: shipped)
        _ = c.next(.nothing, nowMs: 0); _ = c.next(.respawnPrompt(CGPoint(x: 0.4, y: 0.4)), nowMs: 500); _ = c.next(.nothing, nowMs: 800)
        t.check("Collection", c.next(.nothing, nowMs: 4000) == .alignCamera)
        c.cameraSet(false)
        t.check("Collection didn't open: never the route, reset again", c.next(.nothing, nowMs: 4500) == .reset)
        var last: SaleCommand = .reset
        var now = 5_000
        for _ in 0..<60 {
            last = c.next(.nothing, nowMs: now); now += 600
            if last == .alignCamera { c.cameraSet(false) }
            if case .giveUp = last { break }
        }
        t.check("Collection never opens: selling stops after 5 tries (fishing stops, the rest keeps going)",
                { if case .giveUp = last { true } else { false } }(), "\(last)")
        var d = FishSaleTrip(config: cfg, builtIn: shipped)
        var routes = 0, aligns = 0
        now = 0
        for _ in 0..<200 {
            let cmd = d.next(.nothing, nowMs: now); now += 600
            if cmd == .alignCamera { aligns += 1; d.cameraSet(aligns % 3 != 0) }   // fails every third time
            if cmd == .followRoute { routes += 1 }
            if case .giveUp = cmd { routes = -1; break }
        }
        t.check("Collection failing now and then: keeps going", routes > 5, "\(routes)")
    }
}

/// Owner 2026-12-04 00:30: after a missed walk to Captain Flarg, a player's profile card was on screen
/// with a stray "selo" read nearby. "selo" passed for "Sell All", so the profile was taken for the
/// shop, nothing was sold, and fishing stopped.
@MainActor
func profileNotShopChecks(_ t: CheckRunner) {
    t.run("a profile card is not the fish shop") {
        func b(_ s: String, _ x: Double, _ y: Double, _ w: Double = 0.05) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: y, width: w, height: 0.015)) }
        let profile = [b("Roblox", 0.01, 0.01), b("Ployer Prettypumpkin", 0.808, 0.055, 0.077), b("Rolls", 0.945, 0.055, 0.026),
                       b("1.81M", 0.94, 0.08), b("Ado si", 0.1, 0.3), b("TAKEOVER", 0.3, 0.2), b("selo", 0.62, 0.468, 0.04),
                       b("v5.108", 0.01, 0.95), b("DAYTIME (17 : 55)", 0.4, 0.02)]
        let seen = SaleScreenReader.read(profile)
        t.check("not read as the shop", { if case .shop = seen { return false }; return true }(), "\(seen)")
        t.check("\"selo\" is not Sell All", !SaleScreenReader.isSellAll("selo"))
        t.check("\"Sell All\" still is", SaleScreenReader.isSellAll("Sell All"))
        t.check("\"SellAll\" still is", SaleScreenReader.isSellAll("SellAll"))
    }
}
