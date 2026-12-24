import CoreGraphics
import Foundation
import DriftlineCore

private func box(_ s: String, _ x: Double, _ y: Double, w: Double = 0.06) -> TextBox {
    TextBox(text: s, rect: CGRect(x: x - w / 2, y: y - 0.01, width: w, height: 0.02))
}

/// Crafting at Jake's (owner 2026-12-15): follow a craft's recipe, keep Auto on, report every hour.
@MainActor
func craftingChecks(_ t: CheckRunner) {
    t.run("crafting: Jake's Workshop, the owner's screenshot") {
        let image = try Fixtures.cgImage("jake-auto-on", folder: "crafting")
        let boxes = try TextReader.read(image)
        guard let s = CraftReader.read(boxes, image: RGBAImage(cgImage: image)) else {
            t.check("the workshop is recognised", false, "\(boxes.map(\.text))"); return
        }
        let want = [("Diaboli", 152, 152), ("Precious", 152, 152), ("Magnetic", 75, 75), ("Sidereum", 31, 31),
                    ("Nautilus", 5, 5), ("Exotic", 1, 5), ("Bounded", 2, 3)].map { CraftIngredient(name: $0.0, have: $0.1, need: $0.2) }
        t.check("the 7 ingredients and their counts", s.recipe == want, "\(s.recipe)")
        t.check("Auto is on", s.autoOn == true, "\(String(describing: s.autoOn))")
        t.check("the Auto button", s.auto.map { abs($0.x - 0.225) < 0.02 && abs($0.y - 0.77) < 0.015 } == true, "\(String(describing: s.auto))")
        t.check("the three tabs", Set(s.tabs.keys) == [.gear, .aura, .item] && s.station == .jake, "\(s.tabs)")
        t.check("the close cross", s.close.map { abs($0.x - 0.9635) < 0.012 && abs($0.y - 0.198) < 0.012 } == true, "\(String(describing: s.close))")
        t.check("the search bar", s.search.map { $0.x > 0.73 && abs($0.y - 0.273) < 0.015 } == true, "\(String(describing: s.search))")
        for n in ["Gravitational Device", "Darkshader", "Ragnaröker", "Hologrammer"] {
            t.check("\(n) in the list", s.entry(n) != nil)
        }
        t.check("an item not in view", s.entry("Exo Gauntlet") == nil)
        t.check("no workshop, nothing read", CraftReader.read([box("Talk", 0.5, 0.5)], image: nil) == nil)
    }

    t.run("crafting: Jake's prompt, dialog, tabs and recipe window (owner's screenshots 2026-12-16)") {
        func see(_ n: String) throws -> CraftObservation {
            let image = try Fixtures.cgImage(n, folder: "crafting")
            return CraftReader.observe(try TextReader.read(image), image: RGBAImage(cgImage: image))
        }
        func shop(_ n: String) throws -> CraftScreen? { if case .workshop(let s) = try see(n) { s } else { nil } }
        t.check("his sign says Jake's Workshop too: still only Talk", try see("jake-talk") == .talk)
        if case .dialog(let p) = try see("jake-dialog") { t.check("his dialog: Open", abs(p.x - 0.339) < 0.02 && abs(p.y - 0.88) < 0.015, "\(p)") }
        else { t.check("his dialog: Open", false) }
        let off = try shop("jake-auto-off")
        t.check("Auto off", off?.autoOn == false, "\(String(describing: off?.autoOn))")
        t.check("the chosen craft's name", off?.title.map { CraftNames.same($0, "Gravitational Device") } == true, "\(off?.title ?? "nil")")
        t.check("no window yet", off != nil && off?.window == nil)
        let open = try shop("jake-open-recipe")
        t.check("Open Recipe: its Craft button", open?.window.map { abs($0.craft.x - 0.5625) < 0.015 && abs($0.craft.y - 0.649) < 0.01 } == true, "\(String(describing: open?.window))")
        t.check("its Add Everything button", open?.window.map { abs($0.everything.x - 0.4375) < 0.015 && abs($0.everything.y - 0.649) < 0.01 } == true, "\(String(describing: open?.window))")
        t.check("and its own cross", open?.window.map { abs($0.close.x - 0.6185) < 0.012 && abs($0.close.y - 0.385) < 0.012 } == true, "\(String(describing: open?.window))")
        t.check("the recipe behind still reads 7 ingredients", open?.recipe.count == 7, "\(open?.recipe ?? [])")
        let auras = try shop("jake-auras")
        t.check("Eclipse: 3 ingredients", auras?.recipe == [CraftIngredient(name: "Lunar", have: 0, need: 1), CraftIngredient(name: "Solar", have: 0, need: 1),
                                                           CraftIngredient(name: "Divinus", have: 1, need: 1)], "\(auras?.recipe ?? [])")
        t.check("Eclipse is chosen, Auto off", auras?.title == "Eclipse" && auras?.autoOn == false, "\(auras?.title ?? "nil")")
        for n in ["Eclipse", "Masterhand"] { t.check("aura tab: \(n)", auras?.entry(n) != nil) }
        let items = try shop("jake-items")
        for n in CraftCatalog.items { t.check("item tab: \(n)", items?.entry(n) != nil, "\(items?.entries.map(\.text) ?? [])") }
        let left = LeftoverWindow.find(try TextReader.read(Fixtures.cgImage("jake-items", folder: "crafting")))
        if case .workshop(let x)? = left { t.check("left open: its cross", abs(x.x - 0.9635) < 0.012) } else { t.check("left open: its cross", false, "\(String(describing: left))") }
        t.check("a description isn't an entry", items?.entry("device") == nil)
    }

    t.run("crafting: the cauldron and Stella's Workshop (owner's screenshots 2026-12-16)") {
        func see(_ n: String, _ st: CraftStation) throws -> CraftObservation {
            let image = try Fixtures.cgImage(n, folder: "crafting")
            return CraftReader.observe(try TextReader.read(image), image: RGBAImage(cgImage: image), at: st)
        }
        func shop(_ n: String) throws -> CraftScreen? { if case .workshop(let s) = try see(n, .cauldron) { s } else { nil } }
        t.check("the cauldron's own button", try see("cauldron", .cauldron) == .cauldron)
        t.check("not Jake", try see("cauldron", .jake) == .nothing)
        let stella = [box("Stella", 0.4, 0.4), box("Talk", 0.4, 0.42)], cauldron = [box("Cauldron", 0.73, 0.554), box("Craft Potion", 0.75, 0.576)]
        t.check("Stella's Talk: nothing", CraftReader.observe(stella, image: nil, at: .cauldron) == .nothing)
        t.check("both on screen: the cauldron", CraftReader.observe(stella + cauldron, image: nil, at: .cauldron) == .cauldron)
        t.check("her dialog: nothing to click", CraftReader.observe([box("Open", 0.34, 0.88), box("Leave", 0.66, 0.88)], image: nil, at: .cauldron) == .nothing)
        t.check("Jake's menu isn't Stella's", try see("jake-items", .cauldron) == .nothing)

        let p = try shop("stella-potions")
        t.check("Stella's Workshop: Item and Lantern", p?.station == .cauldron && p.map { Set($0.tabs.keys) } == [.potion, .lantern], "\(String(describing: p?.tabs))")
        t.check("nothing chosen: no recipe", p?.recipe.isEmpty == true)
        for (n, y) in [("Fortune Potion I", 0.318), ("Fortune Potion II", 0.438), ("Fortune Potion III", 0.559), ("Haste Potion I", 0.681), ("Haste Potion II", 0.802)] {
            t.check("\(n): its own line", p?.entry(n).map { abs($0.y - y) < 0.01 } == true, "\(String(describing: p?.entry(n)))")
        }
        t.check("Haste Potion III isn't in view", p != nil && p?.entry("Haste Potion III") == nil)
        let l = try shop("stella-lanterns")
        for n in CraftCatalog.lanterns { t.check("lantern: \(n)", l?.entry(n) != nil) }
        let o = try shop("stella-open-recipe")
        let want = [("Lucky Potion", 250, 250), ("Celestial", 1, 2), ("Exotic", 1, 1), ("Powered", 2, 2), ("Quartz", 5, 5)].map { CraftIngredient(name: $0.0, have: $0.1, need: $0.2) }
        t.check("Heavenly Potion's recipe", o?.recipe == want, "\(o?.recipe ?? [])")
        t.check("its Craft button", o?.window.map { abs($0.craft.x - 0.5625) < 0.015 && abs($0.craft.y - 0.649) < 0.01 } == true)
        t.check("Godly Potion: the one with the Sky is Zeus", o?.entry("Godly Potion (Zeus)") != nil && o?.entry("Godly Potion (Hades)") == nil)
        for n in ["Potion of Bound", "Heavenly Potion", "Diver Potion"] { t.check("in the list: \(n)", o?.entry(n) != nil) }
        t.check("Auto off", o?.autoOn == false)
    }

    t.run("crafting: potions that differ only by their number or size") {
        t.check("I, II and III", !CraftNames.same("Fortune Potion I", "Fortune Potion II") && !CraftNames.same("Fortune Potion II", "Fortune Potion III") && CraftNames.same("Fortune Potion l", "Fortune Potion I"))
        t.check("Lucky Potion, L and XL", !CraftNames.same("Lucky Potion", "Lucky Potion L") && !CraftNames.same("Lucky Potion L", "Lucky Potion XL"))
        for (n, w) in [("Fortune Potion III", "fortune"), ("Potion of Bound", "bound"), ("Wind Fairy Lantern", "fairy"), ("Godly Potion (Zeus)", "godly")] {
            t.check("\(n): searched with \(w)", CraftNames.searchWord(n) == w, CraftNames.searchWord(n))
        }
    }

    t.run("crafting: one visit to the cauldron") {
        let x = CGPoint(x: 0.96, y: 0.2), tab = CGPoint(x: 0.79, y: 0.235), bar = CGPoint(x: 0.86, y: 0.273)
        let item = box("Heavenly Potion", 0.85, 0.65, w: 0.12)
        let mine = [CraftIngredient(name: "Lucky Potion", have: 1, need: 250), CraftIngredient(name: "Celestial", have: 1, need: 2)]
        let other = [CraftIngredient(name: "Diaboli", have: 1, need: 5), CraftIngredient(name: "Wind", have: 1, need: 2)]
        func screen(_ title: String?, _ r: [CraftIngredient]) -> CraftObservation {
            var s = CraftScreen(tabs: [.potion: tab], search: bar, close: x, entries: [item], title: title, recipe: r, auto: nil, autoOn: nil)
            s.station = .cauldron
            return .workshop(s)
        }
        func visit() -> CraftVisit { CraftVisit(targets: [CraftTarget(name: "Heavenly Potion", tab: .potion)], turnAutoOn: true, craftWhenReady: false) }
        var v = visit()
        t.check("Stella's Talk or dialog: never answered", v.next(.talk) == .wait(500) && v.next(.dialog(x)) == .wait(500))
        t.check("the cauldron: F", v.next(.cauldron) == .press(.f))

        // Chat messages cover the name (owner's screenshot): the recipe must have changed with the click.
        func run(before: [CraftIngredient], after: [CraftIngredient], title: String) -> CraftVisit {
            var v = visit(); var clicked = false
            _ = v.next(.cauldron)
            for _ in 0..<60 {
                let c = v.next(screen(title, clicked ? after : before))
                if c == .click(item.center) { clicked = true }
                if c == .click(x) { break }
            }
            return v
        }
        let chat = "[Rainy]: Strong wihastabdshowere eep"
        t.check("name covered, recipe changed: read", run(before: [], after: mine, title: chat).results.first?.recipe == mine)
        t.check("name covered, another recipe replaced: read", run(before: other, after: mine, title: chat).results.first?.recipe == mine)
        let same = run(before: other, after: other, title: chat).results.first
        t.check("name covered, same recipe as before: not trusted", same?.problem != nil && same?.recipe.isEmpty == true, "\(String(describing: same))")
        t.check("another craft's name: not trusted", run(before: [], after: mine, title: "Godlike Potion").results.first?.problem != nil)
    }

    t.run("routes: the up and down arrows walk too, so they are recorded") {
        var r = RouteRecorder()
        for (i, code) in [UInt16(126), 125, 123, 124].enumerated() {
            r.key(code: code, down: true, isRepeat: false, atMs: i * 100)
            r.key(code: code, down: false, isRepeat: false, atMs: i * 100 + 50)
        }
        let route = r.finish(atMs: 500)
        t.check("all four arrows", route.steps.filter(\.down).map(\.key.rawValue) == ["up", "down", "left", "right"], "\(route.steps)")
        let back = try JSONDecoder().decode(FlargRoute.self, from: JSONEncoder().encode(route))
        t.check("saved and read back", back == route)
    }

    t.run("routes: a key pressed as soon as Collection closes isn't lost") {
        // Owner 2026-12-16: the camera turn at the start of the cauldron route was missing. Driftline listens
        // from the click on [Exit], and is ready (where a replay starts) 1400 ms later.
        var early = RouteRecorder()
        early.key(code: 124, down: true, isRepeat: false, atMs: 600)
        early.key(code: 124, down: false, isRepeat: false, atMs: 1900)
        early.key(code: 13, down: true, isRepeat: false, atMs: 2500)
        early.key(code: 13, down: false, isRepeat: false, atMs: 3000)
        let a = early.finish(atMs: 3400, readyMs: 1400)
        t.check("a turn begun before ready is whole, and starts the route",
                a.steps == [RouteStep(key: .right, down: true, atMs: 0), RouteStep(key: .right, down: false, atMs: 1300),
                            RouteStep(key: .w, down: true, atMs: 1900), RouteStep(key: .w, down: false, atMs: 2400)] && a.durationMs == 2800, "\(a)")

        var later = RouteRecorder()
        later.key(code: 13, down: true, isRepeat: false, atMs: 2000)
        later.key(code: 13, down: false, isRepeat: false, atMs: 2500)
        let b = later.finish(atMs: 3000, readyMs: 1400)
        t.check("first key after ready: counted from ready, as before", b.steps.map(\.atMs) == [600, 1100] && b.durationMs == 1600, "\(b)")

        var heldRepeat = RouteRecorder()
        heldRepeat.key(code: 124, down: true, isRepeat: true, atMs: 40)
        heldRepeat.key(code: 124, down: true, isRepeat: true, atMs: 70)
        heldRepeat.key(code: 124, down: false, isRepeat: false, atMs: 900)
        let c = heldRepeat.finish(atMs: 2000, readyMs: 1400)
        t.check("already held when listening starts: held from the start",
                c.steps == [RouteStep(key: .right, down: true, atMs: 0), RouteStep(key: .right, down: false, atMs: 900)], "\(c)")

        var heldQuiet = RouteRecorder()
        heldQuiet.key(code: 13, down: true, isRepeat: false, atMs: 200)
        heldQuiet.key(code: 124, down: false, isRepeat: false, atMs: 700)
        let d = heldQuiet.finish(atMs: 2000, readyMs: 1400)
        t.check("the same when only its release is seen",
                d.steps.first == RouteStep(key: .right, down: true, atMs: 0) && d.steps.contains(RouteStep(key: .right, down: false, atMs: 700)), "\(d)")
        t.check("camera turns are counted", a.turns == 1 && b.turns == 0)
    }

    t.run("craft here: Add Everything and Craft, no walking (owner 2026-12-24)") {
        let w = CraftWindow(craft: CGPoint(x: 0.56, y: 0.65), close: CGPoint(x: 0.62, y: 0.385), everything: CGPoint(x: 0.44, y: 0.65))
        let openR = CGPoint(x: 0.11, y: 0.77)
        func menu(_ have: Int, window: Bool = true, names: [String] = ["Lucky Potion", "Quartz"], chosen: Bool = true) -> CraftScreen {
            var s = CraftScreen(tabs: [:], search: nil, close: nil, entries: [], title: nil,
                                recipe: chosen ? names.map { CraftIngredient(name: $0, have: have, need: 5) } : [], auto: nil, autoOn: nil)
            s.openRecipe = chosen ? openR : nil
            s.window = window ? w : nil
            return s
        }
        var c = CraftHere()
        t.check("the window is closed: Open Recipe", c.next(menu(1, window: false)) == .open(openR))
        t.check("Add Everything first", c.next(menu(1)) == .addEverything(w.everything))
        t.check("then Craft", c.next(menu(5)) == .craft(w.craft))
        t.check("the recipe started over: crafted, then the chosen wait", c.next(menu(0)) == .nextRound && c.crafted == 1, "\(c.crafted)")
        t.check("and Add Everything again", c.next(menu(0)) == .addEverything(w.everything))
        t.check("Craft again", c.next(menu(2)) == .craft(w.craft))
        t.check("ingredients still missing: not counted, the same wait", c.next(menu(2)) == .nextRound && c.crafted == 1)
        t.check("then start again", c.next(menu(2)) == .addEverything(w.everything))
        t.check("window not seen just after Add Everything: looked for again before Open Recipe",
                (0..<3).map { _ in c.next(menu(2, window: false)) } == [.wait(400), .wait(400), .open(openR)])

        func last(_ c: inout CraftHere, _ s: CraftScreen?) -> [CraftHere.Command] { (0..<30).map { _ in c.next(s) } }
        func stops(_ l: [CraftHere.Command]) -> Bool { if case .stop? = l.last { true } else { false } }
        func presses(_ l: [CraftHere.Command]) -> Bool { l.contains { switch $0 { case .open, .addEverything, .craft: true; default: false } } }
        var other = CraftHere()
        _ = other.next(menu(1))
        t.check("another recipe misread once: nothing pressed, goes on", { if case .wait = other.next(menu(1, names: ["Diaboli", "Wind"])) { true } else { false } }()
                && other.next(menu(1)) == .craft(w.craft))
        let changed = last(&other, menu(1, names: ["Diaboli", "Wind"]))
        t.check("another recipe chosen: stops without pressing", stops(changed) && !presses(changed), "\(changed)")
        var none = CraftHere(); let a = last(&none, nil)
        t.check("no menu on screen: stops without pressing", stops(a) && !presses(a))
        var unchosen = CraftHere(); let b = last(&unchosen, menu(0, window: false, chosen: false))
        t.check("no recipe chosen: stops without pressing", stops(b) && !presses(b))
        var stuck = CraftHere()
        t.check("Open Recipe never opens: stops", stops(last(&stuck, menu(1, window: false))))
    }

    t.run("craft here: \"You've crafted\" (owner's screenshot 2026-12-24)") {
        func shop(_ n: String) throws -> CraftScreen? {
            let image = try Fixtures.cgImage(n, folder: "crafting")
            return CraftReader.read(try TextReader.read(image), image: nil)
        }
        let s = try shop("stella-crafted")
        t.check("what was crafted", s?.crafted == "Fortune Potion I", "\(s?.crafted ?? "nil")")
        t.check("its recipe started over, the window still open", s?.recipe == [CraftIngredient(name: "Lucky Potion", have: 0, need: 10)] && s?.window != nil, "\(s?.recipe ?? [])")
        t.check("nothing crafted on the other screen", try shop("stella-open-recipe")?.crafted == nil)
        // "Add everything completed." only says the button was pressed (owner 2026-12-24).
        let added = try shop("stella-added")
        t.check("Add everything completed: not a craft", added != nil && added?.crafted == nil)
        t.check("nor the button", added?.window.map { abs($0.everything.y - 0.649) < 0.01 && abs($0.craft.y - 0.649) < 0.01 } == true, "\(String(describing: added?.window))")
        t.check("the message read first: still not the button", CraftReader.read([box("Stella's Workshop", 0.85, 0.198, w: 0.13), box("Item", 0.787, 0.235), box("Lantern", 0.912, 0.235),
            box("Add everything completed.", 0.499, 0.859, w: 0.11), box("Add Ingredients", 0.5, 0.386), box("Add Everything", 0.437, 0.649)], image: nil)?.window.map { abs($0.everything.y - 0.649) < 0.01 } == true)
        t.check("read with the font's o for a", CraftReader.craftedName([box("You've crofted Gravitotional Device.", 0.5, 0.86, w: 0.2)]) == "Gravitational Device")
        t.check("a name not in the lists is kept", CraftReader.craftedName([box("You've crafted New Thing.", 0.5, 0.86, w: 0.2)]) == "New Thing")
        t.check("the same words in the chat don't count", CraftReader.craftedName([box("You've crafted New Thing.", 0.12, 0.3, w: 0.2)]) == nil)

        guard let base = s, let w = base.window else { t.check("the window", false); return }
        func at(_ have: Int, _ said: String?) -> CraftScreen { var x = base; x.recipe = [CraftIngredient(name: "Lucky Potion", have: have, need: 10)]; x.crafted = said; return x }
        var c = CraftHere()
        _ = c.next(at(0, nil))
        t.check("Craft", c.next(at(4, nil)) == .craft(w.craft))
        t.check("the game says so: counted, even if the recipe wasn't seen full", c.next(at(0, "Fortune Potion I")) == .nextRound && c.crafted == 1 && c.lastName == "Fortune Potion I")
        _ = c.next(at(0, "Fortune Potion I"))
        _ = c.next(at(2, "Fortune Potion I"))
        t.check("the message of the craft before isn't counted twice", c.next(at(2, "Fortune Potion I")) == .nextRound && c.crafted == 1, "\(c.crafted)")
    }

    t.run("craft here: the user chooses the time between two presses of Craft (owner 2026-12-24)") {
        var c = CraftConfig()
        t.check("10 seconds by default", c.hereEverySeconds == 10)
        c.hereEverySeconds = 90
        t.check("saved with the settings", try JSONDecoder().decode(CraftConfig.self, from: JSONEncoder().encode(c)).hereEverySeconds == 90)
        func load(_ json: String) throws -> Int { try JSONDecoder().decode(CraftConfig.self, from: Data(json.utf8)).hereEverySeconds }
        t.check("older settings still load", try load(#"{"enabled": true}"#) == 10)
        t.check("never faster than one round takes", try load(#"{"hereEverySeconds": 0}"#) == 5 && CraftConfig.hereSeconds(-3) == 5)
        t.check("never so long that Roblox disconnects (20 minutes idle)", try load(#"{"hereEverySeconds": 99999}"#) == 900)
        t.check("the rest of the wait, counted from the round's start", CraftHere.waitLeft(every: 60, elapsed: 4) == 56 && CraftHere.waitLeft(every: 5, elapsed: 7) == 0)
    }

    t.run("craft here: it kept pressing Open Recipe (owner's log 2026-12-24 01:37)") {
        func shop(_ n: String) throws -> (CraftScreen?, [TextBox]) {
            let boxes = try TextReader.read(Fixtures.cgImage(n, folder: "crafting"))
            return (CraftReader.read(boxes, image: nil), boxes)
        }
        // The window's title wasn't read, its two buttons were.
        let (open, boxes) = try shop("stella-title-unread")
        func right(_ w: CraftWindow?) -> Bool { w.map { abs($0.craft.x - 0.5625) < 0.01 && abs($0.craft.y - 0.649) < 0.01 && abs($0.everything.x - 0.4375) < 0.01 && abs($0.everything.y - 0.649) < 0.01
            && abs($0.close.x - 0.6185) < 0.01 && abs($0.close.y - 0.385) < 0.01 } ?? false }
        func without(_ words: [String]) -> CraftWindow? { CraftReader.read(boxes.filter { b in !words.contains { b.text.contains($0) && b.rect.midX > 0.3 && b.rect.midX < 0.7 } }, image: nil)?.window }
        t.check("the window is seen", right(open?.window), "\(String(describing: open?.window))")
        t.check("without its title", right(without(["Ingredients"])))
        t.check("with only Add Everything", right(without(["Ingredients", "Craft", "Croft"])))
        t.check("with only Craft", right(without(["Ingredients", "Every"])))
        t.check("none of them: no window", without(["Ingredients", "Craft", "Croft", "Every"]) == nil)
        t.check("and no warning", open?.warning == false)

        // The game's own warning: only the user answers it, it can't be undone.
        let (ask, _) = try shop("stella-warning")
        t.check("the warning is seen, and isn't the window", ask?.warning == true && ask?.window == nil, "\(String(describing: ask?.window))")
        guard let o = open, let a = ask, let w = o.window else { t.check("both screens", false); return }
        var full = a; full.recipe = o.recipe
        var c = CraftHere()
        t.check("Add Everything", c.next(o) == .addEverything(w.everything))
        t.check("the warning: nothing pressed, however long", (0..<200).allSatisfy { _ in c.next(full) == .askUser })
        t.check("answered: Craft", c.next(o) == .craft(w.craft))
    }

    t.run("craft here: Discord isn't flooded") {
        var y = CraftTally()
        t.check("nothing crafted, nothing sent", y.due(at: 0) == nil && y.due(at: 0, ending: true) == nil)
        y.add("Fortune Potion I")
        t.check("the first at once", y.due(at: 5) == "Crafted 1.", "")
        y.add("Fortune Potion I"); y.add("Fortune Potion I")
        t.check("the next ones wait", y.due(at: 30) == nil)
        t.check("then together", y.due(at: 65) == "Crafted 2 more, 3 since the start.")
        t.check("told once", y.due(at: 200) == nil)
        y.add("Fortune Potion I")
        t.check("stopping tells the rest", y.due(at: 201, ending: true) == "Crafted 1 more, 4 since the start.")
    }

    t.run("crafting: two places, two routes") {
        var c = CraftConfig()
        let r = FlargRoute(steps: [], durationMs: 10)
        c.targets = [CraftTarget(name: "Heavenly Potion", tab: .potion), CraftTarget(name: "Exo Gauntlet", tab: .gear), CraftTarget(name: "Frozen Lantern", tab: .lantern)]
        t.check("grouped by place", c.targets(at: .cauldron).map(\.name) == ["Heavenly Potion", "Frozen Lantern"] && c.targets(at: .jake).map(\.name) == ["Exo Gauntlet"])
        c.cauldronRoute = r
        t.check("each its own route", c.effectiveRoute(to: .cauldron) == r && c.route == nil)
        let back = try JSONDecoder().decode(CraftConfig.self, from: JSONEncoder().encode(c))
        t.check("saved and read back", back == c)
    }

    t.run("crafting: names and search words") {
        t.check("game font", CraftNames.same("Grovitotional Device", "Gravitational Device") && CraftNames.same("BOUNDEO", "Bounded"))
        t.check("different crafts stay different", !CraftNames.same("Solar Device", "Lunar Device") && !CraftNames.same("Luck Glove", "Desire Glove"))
        t.check("a short name must be exact", !CraftNames.same("Wind", "Wand"))
        t.check("search word: plain letters only", CraftNames.searchWord("Ragnaröker") == "ragnar" && CraftNames.searchWord("Gravitational Device") == "gravitational")
        for (n, w) in [("Solar Device", "solar"), ("Exo Gauntlet", "exo"), ("Luck Glove", "luck"), ("Aqua Device", "ua"), ("Biome Randomizer", "randomizer")] {
            t.check("\(n): searched with \(w)", CraftNames.searchWord(n) == w, CraftNames.searchWord(n))
        }
        t.check("31 gears known", CraftCatalog.gears.count == 31 && Set(CraftCatalog.gears).count == 31)
    }

    t.run("crafting: the update sent to Discord") {
        func i(_ n: String, _ h: Int, _ k: Int) -> CraftIngredient { CraftIngredient(name: n, have: h, need: k) }
        let old = [i("Diaboli", 152, 152), i("Exotic", 0, 5), i("Boundeo", 2, 3)]
        let new = [i("Diaboli", 152, 152), i("Exotic", 1, 5), i("Bounded", 2, 3)]
        let r = CraftReport.text(new, before: old, auto: .alreadyOn)
        t.check("how many are done", r.contains("1 of 3 ingredients done"), r)
        t.check("what is missing, and what came in", r.contains("Exotic 1/5 (+1 since the last check)"), r)
        t.check("no change", r.contains("Bounded 2/3 (no change)"), r)
        t.check("done ones aren't listed", !r.contains("Diaboli"), r)
        let finished = CraftReport.text([i("Diaboli", 152, 152)], before: [i("Diaboli", 150, 152)], auto: .alreadyOn)
        t.check("one just finished is named", finished.contains("Just finished: Diaboli (+2)"), finished)
        t.check("all there: ready", finished.contains("ready to craft"), finished)
        let first = CraftReport.text(new, before: nil, auto: .turnedOn)
        t.check("first check: no comparison", !first.contains("since") && first.contains("Exotic 1/5"), first)
        t.check("Auto turned on is said", first.contains("turned Auto on"), first)
        // The recipe starts over after a craft: never "-151".
        t.check("crafted since: no negative number", !CraftReport.text([i("Exotic", 0, 5)], before: [i("Exotic", 5, 5)], auto: .alreadyOn).contains("-"))
    }

    t.run("crafting: one visit to Jake") {
        let p = CGPoint(x: 0.225, y: 0.77), x = CGPoint(x: 0.96, y: 0.2), tab = CGPoint(x: 0.77, y: 0.235), bar = CGPoint(x: 0.85, y: 0.273)
        let item = box("Gravitational Device", 0.85, 0.42, w: 0.12)
        func rows(_ n: Range<Int>) -> [CraftIngredient] { n.map { CraftIngredient(name: "Aura number \("abcdefghij".map(String.init)[$0])", have: 1, need: 2) } }
        func screen(title: String? = "Gravitational Device", _ r: [CraftIngredient], on: Bool?, entries: [TextBox]? = nil) -> CraftObservation {
            .workshop(CraftScreen(tabs: [.gear: tab], search: bar, close: x, entries: entries ?? [item], title: title, recipe: r, auto: p, autoOn: on))
        }
        let target = CraftTarget(name: "Gravitational Device", tab: .gear)

        @MainActor func start(pressAuto: Bool = true) -> CraftVisit {
            var v = CraftVisit(targets: [target], turnAutoOn: pressAuto, craftWhenReady: false)
            t.check("Talk: E", v.next(.talk) == .press(.e))
            t.check("then wait for the menu", v.next(.nothing) == .wait(500))
            t.check("menu open: the Gear tab", v.next(screen([], on: nil)) == .click(tab))
            t.check("then search it", v.next(screen([], on: nil)) == .search(bar, "gravitational"))
            t.check("then pick it", v.next(screen(title: "Darkshader", rows(0..<2), on: true)) == .click(item.center))
            t.check("another craft's recipe is never read", v.next(screen(title: "Darkshader", rows(0..<2), on: true)) == .wait(500))
            return v
        }
        var v = start()
        if case .scroll(_, let up) = v.next(screen(rows(0..<7), on: true)) { t.check("its recipe: first to the top", up < 0) } else { t.check("its recipe: first to the top", false) }
        if case .scroll(_, let down) = v.next(screen(rows(0..<7), on: true)) { t.check("then down, for the rest", down > 0) } else { t.check("then down, for the rest", false) }
        if case .scroll = v.next(screen(rows(3..<9), on: true)) { t.check("new rows: further down", true) } else { t.check("new rows: further down", false) }
        t.check("nothing new, Auto on: close, Auto untouched", v.next(screen(rows(3..<9), on: true)) == .click(x))
        t.check("menu gone: finished", v.next(.nothing) == .finished)
        t.check("9 ingredients, once each", v.results.count == 1 && v.results[0].recipe == rows(0..<9) && v.results[0].auto == .alreadyOn, "\(v.results)")

        func readAll(_ v: inout CraftVisit, on: Bool?) -> CraftCommand {
            _ = v.next(screen(rows(0..<2), on: on)); _ = v.next(screen(rows(0..<2), on: on))
            return v.next(screen(rows(0..<2), on: on))
        }
        var off = start()
        t.check("Auto off: press it", readAll(&off, on: false) == .click(p))
        t.check("now on: close", off.next(screen(rows(0..<2), on: true)) == .click(x) && off.results.first?.auto == .turnedOn)
        var stuck = start()
        _ = readAll(&stuck, on: false)
        t.check("still off after the click: look again", stuck.next(screen(rows(0..<2), on: false)) == .wait(500))
        t.check("still off: never clicked a second time", stuck.next(screen(rows(0..<2), on: false)) == .click(x) && stuck.results.first?.auto == .off)
        var keep = start(pressAuto: false)
        t.check("Auto off and not allowed to press it: close", readAll(&keep, on: false) == .click(x) && keep.results.first?.auto == .off)

        var n = 0
        // Craft uses up the ingredients: only when every one is there, and only if allowed.
        let full = [CraftIngredient(name: "Exotic", have: 5, need: 5)], half = [CraftIngredient(name: "Exotic", have: 4, need: 5)]
        let window = CraftWindow(craft: CGPoint(x: 0.56, y: 0.65), close: CGPoint(x: 0.62, y: 0.385), everything: CGPoint(x: 0.44, y: 0.65)), openR = CGPoint(x: 0.11, y: 0.77)
        func ready(_ r: [CraftIngredient], open w: CraftWindow? = nil, unread: Int = 0) -> CraftObservation {
            var s = CraftScreen(tabs: [.gear: tab], search: bar, close: x, entries: [item], title: "Gravitational Device", recipe: r, auto: p, autoOn: true)
            s.openRecipe = openR; s.window = w; s.unread = unread
            return .workshop(s)
        }
        func read(_ r: [CraftIngredient], craft: Bool, unread: Int = 0) -> (CraftVisit, CraftCommand) {
            var v = CraftVisit(targets: [target], turnAutoOn: true, craftWhenReady: craft)
            var c = CraftCommand.wait(0), n = 0
            while n < 30, c != .click(x), c != .click(openR) { c = v.next(ready(r, unread: unread)); n += 1 }
            return (v, c)
        }
        t.check("ready but not allowed: never crafted", read(full, craft: false).1 == .click(x))
        t.check("one missing: never crafted", read(half, craft: true).1 == .click(x))
        t.check("a line that can't be read: never crafted", read(full, craft: true, unread: 1).1 == .click(x))
        var (c, first) = read(full, craft: true)
        t.check("all there and allowed: Open Recipe", first == .click(openR))
        t.check("window: Craft", c.next(ready(full, open: window)) == .craft(window.craft))
        t.check("then its cross, never Craft again", c.next(ready(full, open: window)) == .click(window.close))
        t.check("the recipe starts over: crafted", c.next(ready(half)) == .click(x) && c.results.first?.craft == .done, "\(c.results)")
        var (d, _) = read(full, craft: true)
        _ = d.next(ready(full, open: window)); _ = d.next(ready(full, open: window))
        var e = CraftCommand.wait(0); n = 0
        while n < 20, e != .click(x) { e = d.next(ready(full)); n += 1; if case .craft = e { break } }
        t.check("nothing changed: says it isn't sure, no second Craft", e == .click(x) && d.results.first?.craft == .unconfirmed, "\(d.results)")

        // Auto follows one craft at a time: only the first on the list may take it.
        let second = CraftTarget(name: "Darkshader", tab: .gear)
        var two = CraftVisit(targets: [second, target], turnAutoOn: true, craftWhenReady: false)
        let both = [box("Darkshader", 0.85, 0.5), item]
        var clicksOnAuto = 0; n = 0
        while n < 60 {
            let chosen = two.results.isEmpty ? "Darkshader" : "Gravitational Device"
            let k = two.next(screen(title: chosen, rows(0..<2), on: two.results.isEmpty && clicksOnAuto > 0, entries: both)); n += 1
            if k == .click(p) { clicksOnAuto += 1 }
            if k == .click(x) { break }
        }
        t.check("two crafts: both read, Auto pressed for the first only", two.results.count == 2 && clicksOnAuto == 1, "\(two.results.count) \(clicksOnAuto)")

        // The search found nothing: empty it and go through the list.
        var far = CraftVisit(targets: [target], turnAutoOn: true, craftWhenReady: false)
        var cleared = false, scrolled = 0, found = false; n = 0
        while n < 60, !found {
            let k = far.next(screen(title: nil, [], on: nil, entries: scrolled < 5 ? [] : [item])); n += 1
            if k == .search(bar, "") { cleared = true }
            if case .scroll(let at, let down) = k { t.check("scrolls the list on the right", at.x > 0.7 && down > 0); scrolled += 1 }
            found = k == .click(item.center)
        }
        t.check("found further down the list", cleared && found && scrolled == 5, "\(cleared) \(scrolled)")

        var none = CraftVisit(targets: [CraftTarget(name: "Exo Gauntlet", tab: .gear)], turnAutoOn: true, craftWhenReady: false)
        var last = CraftCommand.wait(0)
        n = 0
        while n < 60, last != .click(x) { last = none.next(screen(title: nil, [], on: nil)); n += 1 }
        t.check("not in Jake's list: say so and close", last == .click(x) && none.results.first?.problem != nil, "\(none.results)")

        var lost = CraftVisit(targets: [target], turnAutoOn: true, craftWhenReady: false)
        n = 0
        while n < 200 { if case .giveUp = lost.next(.nothing) { break }; n += 1 }
        t.check("no menu: gives up", n < 60, "\(n)")
    }

    t.run("crafting: settings") {
        var c = AppConfig()
        t.check("off until a craft is chosen", !c.crafting.active)
        c.crafting.targets = [CraftTarget(name: "Exo Gauntlet", tab: .gear)]
        c.crafting.enabled = true
        c.crafting.last = [CraftProgress(name: "Exo Gauntlet", recipe: [CraftIngredient(name: "Exotic", have: 1, need: 5)])]
        let back = try JSONDecoder().decode(AppConfig.self, from: JSONEncoder().encode(c))
        t.check("saved and read back", back.crafting == c.crafting && back.crafting.active)
        t.check("older settings still open", try JSONDecoder().decode(AppConfig.self, from: Data("{}".utf8)).crafting == CraftConfig())
        t.check("every hour", c.crafting.everyMinutes == 60)
        let hook = try JSONDecoder().decode(WebhookConfig.self, from: Data(#"{"name":"a","url":"b"}"#.utf8))
        t.check("older webhooks: Crafting off", !hook.crafting)
        t.check("goes to the Crafting webhooks", AlertEvent.craft(name: "X", text: "y").category == .crafting)
    }

    t.run("crafting: in front of Jake") {
        let yes = [[box("Jake", 0.5, 0.4), box("Talk", 0.5, 0.44)], [box("Joke", 0.5, 0.4), box("Tolk", 0.5, 0.44)]]
        for b in yes { t.check("\(b.map(\.text)): Talk", CraftReader.observe(b, image: nil) == .talk) }
        t.check("Captain Flarg's Talk isn't Jake's", CraftReader.observe([box("Captain Flarg", 0.5, 0.4), box("Talk", 0.5, 0.44)], image: nil) == .nothing)
        let open = box("Open", 0.34, 0.88)
        t.check("his dialog: Open", CraftReader.observe([open, box("Leave", 0.66, 0.88)], image: nil) == .dialog(open.center))
    }
}
