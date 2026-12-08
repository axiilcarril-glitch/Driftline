import CoreGraphics
import Foundation
import DriftlineCore

/// Owner 2026-12-02: Discord captures, aura auto-lock, auto-rejoin
/// (docs/superpowers/specs/2026-12-02-discord-captures-aura-lock-rejoin-design.md).
@MainActor
func extrasConfigChecks(_ t: CheckRunner) {
    t.run("extras settings") {
        let d = ExtrasConfig()
        t.check("everything off by default", d.captureMinutes == 0 && d.auraLockFrom == 0 && !d.rejoinEnabled && d.rejoinLink.isEmpty)
        t.check("rejoin at 00:02 UTC by default", d.rejoinMinuteUTC == 2)
        let old = try? JSONDecoder().decode(AppConfig.self, from: #"{"fishingEnabled":true}"#.data(using: .utf8)!)
        t.check("older settings still load", old?.extras == ExtrasConfig())
        var c = AppConfig(); c.extras.captureMinutes = 60; c.extras.auraLockFrom = 1_000_000
        let back = try? JSONDecoder().decode(AppConfig.self, from: JSONEncoder().encode(c))
        t.check("saved and read back", back?.extras == c.extras)
        let hook = try? JSONDecoder().decode(WebhookConfig.self, from: #"{"name":"a","url":"u"}"#.data(using: .utf8)!)
        t.check("old webhooks: screenshots off", hook?.screenshots == false)

        var timer = IntervalTimer()
        t.check("interval off: never", !timer.due(nowS: 10_000, everyMinutes: 0))
        t.check("first time: due", timer.due(nowS: 100, everyMinutes: 30))
        timer.done(nowS: 100)
        t.check("29 min later: no", !timer.due(nowS: 100 + 29 * 60, everyMinutes: 30))
        t.check("30 min later: yes", timer.due(nowS: 100 + 30 * 60, everyMinutes: 30))
    }
}

@MainActor
func discordImageChecks(_ t: CheckRunner) {
    t.run("Discord: images as attachments, only to Screenshots webhooks") {
        let body = DiscordPayload.multipart(content: "Inventory and auras", files: [("inventory.png", Data([1, 2])), ("auras.png", Data([3]))], boundary: "B")
        let s = String(decoding: body, as: UTF8.self)
        t.check("message text in payload_json", s.contains("name=\"payload_json\"") && s.contains("Inventory and auras"))
        t.check("each image a file part", s.contains("name=\"files[0]\"; filename=\"inventory.png\"") && s.contains("name=\"files[1]\"; filename=\"auras.png\""))
        t.check("closed", s.hasSuffix("--B--\r\n"))

        let fake = FakeTransport([])
        let sender = WebhookSender(transport: fake, sleep: { _ in })
        var on = WebhookConfig(name: "captures", url: "https://discord.com/api/webhooks/1/x"); on.screenshots = true
        let off = WebhookConfig(name: "biomes", url: "https://discord.com/api/webhooks/2/y")
        let hooks = [on, off]
        let results = sem { await sender.sendImages(content: "x", files: [("a.png", Data([1]))], to: hooks) }
        t.check("sent to the Screenshots one only", results == [.sent("captures"), .skipped("biomes")], "\(results)")
    }
}

/// Runs an async closure to completion from the synchronous checks.
func sem<T: Sendable>(_ f: @escaping @Sendable () async -> T) -> T {
    let s = DispatchSemaphore(value: 0)
    nonisolated(unsafe) var out: T?
    Task.detached { out = await f(); s.signal() }
    s.wait()
    return out!
}

@MainActor
func auraStorageChecks(_ t: CheckRunner) {
    t.run("Aura Storage: rarity, Lock/Unlock, tiles (owner's screenshot)") {
        // Text as on the owner's capture (2000×1162 window), normalized.
        func box(_ s: String, _ x: Double, _ y: Double, _ w: Double = 60) -> TextBox {
            TextBox(text: s, rect: CGRect(x: (x - w / 2) / 2000, y: (y - 12) / 1162, width: w / 2000, height: 24 / 1162))
        }
        let base = [box("Aura Storage", 1000, 348, 250), box("X", 1471, 346, 30), box("Regular [ 95 / 101 ]", 975, 387, 160),
                    box("Special", 1324, 387), box("1 in 570,000,000", 650, 437, 95),
                    box("Rolled at: 352,721 Rolls", 590, 545, 150), box("Equip", 650, 697), box("Remove", 650, 738)]
        let locked = AuraStorageReader.read(base + [box("Unlock", 650, 779)], aspect: 2000.0 / 1162)
        t.check("open", locked.isOpen)
        t.check("rarity 1 in 570,000,000", locked.rarity == 570_000_000, "\(String(describing: locked.rarity))")
        t.check("already locked: no Lock button", locked.lock == nil && locked.isLocked)
        t.check("its id is its roll number", locked.rolledAt == 352_721)
        let unlocked = AuraStorageReader.read(base + [box("Lock", 650, 779)], aspect: 2000.0 / 1162)
        t.check("not locked: Lock button found", unlocked.lock.map { abs($0.x - 0.325) < 0.01 } ?? false && !unlocked.isLocked)
        let tiles = locked.tiles
        t.check("40 tiles (8 × 5)", tiles.count == 40, "\(tiles.count)")
        if let first = tiles.first, let last = tiles.last {
            t.check("first tile where Soulgra sits", abs(first.x - 855.0 / 2000) < 0.012 && abs(first.y - 490.0 / 1162) < 0.02, "\(first)")
            t.check("last tile where Lullaby sits", abs(last.x - 1443.0 / 2000) < 0.012 && abs(last.y - 836.0 / 1162) < 0.02, "\(last)")
        }
        t.check("closed: nothing", !AuraStorageReader.read([box("Roll", 1000, 1060)], aspect: 1.72).isOpen)
        t.check("'1 in 9,999' read", AuraStorageReader.rarity(in: "1 in 9,999") == 9_999)
        t.check("'1 ln …' and '1 h …' misreads tolerated", AuraStorageReader.rarity(in: "1 ln 2,500,000") == 2_500_000
                && AuraStorageReader.rarity(in: "1 h 270.000.000") == 270_000_000)
        t.check("not a rarity: 'Rolled at: 352,721 Rolls', 'Regular [ 95 / 101 ]'", AuraStorageReader.rarity(in: "Rolled at: 352,721 Rolls") == nil
                && AuraStorageReader.rarity(in: "Regular [ 95 / 101 ]") == nil && AuraStorageReader.rarity(in: "1 in") == nil)
    }
}

@MainActor
func auraLockerChecks(_ t: CheckRunner) {
    t.run("auto-lock: click each tile, Lock only the rare enough unlocked ones") {
        let close = CGPoint(x: 0.73, y: 0.3), lockB = CGPoint(x: 0.325, y: 0.67)
        let tiles = (0..<3).map { CGPoint(x: 0.4 + Double($0) * 0.04, y: 0.42) }
        func screen(rarity: Int?, rolledAt: Int?, lock: Bool) -> AuraLockObservation {
            .storage(AuraStorageScreen(isOpen: true, rarity: rarity, rolledAt: rolledAt, lock: lock ? lockB : nil,
                                       isLocked: !lock && rarity != nil, close: close, tiles: tiles))
        }
        var l = AuraLocker(threshold: 1_000_000)
        t.check("storage closed: open it", l.next(.closed) == .open)
        t.check("first tile", l.next(screen(rarity: nil, rolledAt: nil, lock: false)) == .click(tiles[0]))
        t.check("Lock seen once: look again before clicking", l.next(screen(rarity: 5_000_000, rolledAt: 11, lock: true)) == .wait(400))
        t.check("Lock seen twice: Lock", l.next(screen(rarity: 5_000_000, rolledAt: 11, lock: true)) == .click(lockB))
        t.check("then let the game redraw", l.next(screen(rarity: 5_000_000, rolledAt: 11, lock: true)) == .wait(1_500))
        t.check("now locked: next tile", l.next(screen(rarity: 5_000_000, rolledAt: 11, lock: false)) == .click(tiles[1]))
        t.check("already locked: next tile", l.next(screen(rarity: 9_000_000, rolledAt: 12, lock: false)) == .click(tiles[2]))
        // Owner 2026-12-02: the storage is sorted rarest first, so the first aura below the chosen rarity
        // ends the pass.
        t.check("1 in 2,000 (below the chosen rarity): stop, back to the top first", l.next(screen(rarity: 2_000, rolledAt: 13, lock: true)) == .toTop)
        t.check("then close the storage", l.next(screen(rarity: 2_000, rolledAt: 13, lock: true)) == .close)
        t.check("closed: finished", { if case .finished = l.next(.closed) { true } else { false } }())
        t.check("locked 1", l.lockedCount == 1)
        var full = AuraLocker(threshold: 1_000_000)
        _ = full.next(screen(rarity: nil, rolledAt: nil, lock: false))
        _ = full.next(screen(rarity: 9_000_000, rolledAt: 31, lock: false))
        _ = full.next(screen(rarity: 9_000_000, rolledAt: 32, lock: false))
        t.check("all rare enough on the page: scroll for more", full.next(screen(rarity: 9_000_000, rolledAt: 33, lock: false)) == .scroll)
        t.check("rarity not read: never taken as too common", { () -> Bool in
            var u = AuraLocker(threshold: 1_000_000)
            _ = u.next(screen(rarity: nil, rolledAt: nil, lock: false))
            _ = u.next(screen(rarity: nil, rolledAt: 41, lock: true))
            return u.next(screen(rarity: nil, rolledAt: 41, lock: true)) != .close
        }())

        var slow = AuraLocker(threshold: 1_000_000)
        _ = slow.next(screen(rarity: nil, rolledAt: nil, lock: false))
        _ = slow.next(screen(rarity: 5_000_000, rolledAt: 21, lock: true))
        _ = slow.next(screen(rarity: 5_000_000, rolledAt: 21, lock: true))       // Lock
        _ = slow.next(screen(rarity: 5_000_000, rolledAt: 21, lock: true))       // wait 1.5 s
        t.check("still reads Lock after the click: never a second click (it could be Unlock by now)",
                slow.next(screen(rarity: 5_000_000, rolledAt: 21, lock: true)) == .click(tiles[1]) && slow.lockedCount == 0)

        let split = [TextBox(text: "Aura Storage", rect: CGRect(x: 0.45, y: 0.29, width: 0.12, height: 0.02)),
                     TextBox(text: "Un", rect: CGRect(x: 0.30, y: 0.66, width: 0.02, height: 0.02)),
                     TextBox(text: "lock", rect: CGRect(x: 0.322, y: 0.66, width: 0.03, height: 0.02))]
        let sp = AuraStorageReader.read(split, aspect: 1.72)
        t.check("'Un' + 'lock' read apart is Unlock: no Lock button", sp.lock == nil && sp.isLocked)

        var off = AuraLocker(threshold: 0)
        t.check("threshold off: nothing", off.next(.closed) == .finished("Aura lock is off"))
    }
}

@MainActor
func rejoinChecks(_ t: CheckRunner) {
    t.run("auto-rejoin: link, time, screens") {
        let share = "https://www.roblox.com/share?code=abc123DEF&type=Server"
        t.check("share link → Roblox app link", RejoinLink.appURL(share)?.absoluteString == "roblox://navigation/share_links?code=abc123DEF&type=Server")
        let ps = "https://www.roblox.com/games/15532962292/Sols-RNG?privateServerLinkCode=987654"
        t.check("private server link → Roblox app link", RejoinLink.appURL(ps)?.absoluteString == "roblox://placeId=15532962292&linkCode=987654")
        t.check("not a Roblox link: refused", RejoinLink.appURL("https://example.com/share?code=x&type=Server") == nil)
        t.check("empty: refused", RejoinLink.appURL("") == nil)

        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        func utc(_ d: Int, _ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))! }
        var s = RejoinSchedule()
        t.check("before 00:02 UTC: no", !s.due(now: utc(3, 0, 1), minuteUTC: 2))
        t.check("00:02 UTC: yes", s.due(now: utc(3, 0, 2), minuteUTC: 2))
        s.done(now: utc(3, 0, 2))
        t.check("same day again: no", !s.due(now: utc(3, 0, 30), minuteUTC: 2))
        t.check("next day: yes", s.due(now: utc(4, 0, 5), minuteUTC: 2))
        var late = RejoinSchedule()
        t.check("more than an hour late (app started at 15:00): not today", !late.due(now: utc(3, 15, 0), minuteUTC: 2))
        t.check("local time shown for France in winter: 1:02", RejoinSchedule.localTime(minuteUTC: 2, zone: TimeZone(identifier: "Europe/Paris")!, on: utc(3, 0, 0)) == "01:02")

        func box(_ s: String, _ x: Double, _ y: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: y, width: 0.1, height: 0.03)) }
        t.check("flash warning: wait", RejoinScreen.read([box("FLASH WARNING", 0.45, 0.45)]) == .loading(skip: nil))
        let skip = box("Taking too long? Click here to skip.", 0.4, 0.71)
        t.check("loading: the skip link", RejoinScreen.read([box("Loading Assets : [ 2439 / 3431 ]", 0.42, 0.6), skip]) == .loading(skip: skip.center))
        let play = box("Play", 0.12, 0.86)
        t.check("menu: Play", RejoinScreen.read([box("Sol's RNG", 0.1, 0.2), box("Changelogs", 0.08, 0.8), play]) == .play(play.center))
        t.check("'Plav' too", RejoinScreen.read([box("Changelogs", 0.08, 0.8), box("Plav", 0.12, 0.86)]) != .unknown)
        t.check("in game", RejoinScreen.read([box("Auto roll : ON", 0.35, 0.85), box("Roll", 0.5, 0.85)]) == .inGame)
    }
}

/// The owner's real captures (2026-12-02), read by OCR like in the app.
@MainActor
func extrasFixtureChecks(_ t: CheckRunner) {
    t.run("owner's captures: Aura Storage, loading, Play") {
        let aura = Fixtures.cgImage("aura-storage", folder: "extras")
        let boxes = (try? TextReader.read(aura)) ?? []
        let s = AuraStorageReader.read(boxes, aspect: Double(aura.width) / Double(aura.height))
        t.check("Aura Storage open", s.isOpen)
        t.check("Soulgra: 1 in hundreds of millions (OCR: '1 h 270.000.000')", (s.rarity ?? 0) >= 100_000_000, "\(String(describing: s.rarity))")
        t.check("rolled at 352,721", s.rolledAt == 352_721, "\(String(describing: s.rolledAt))")
        t.check("locked (Unlock shown): no Lock click", s.isLocked && s.lock == nil)
        if let l = s.tiles.last { t.check("last tile on Lullaby", abs(l.x - 0.7215) < 0.012 && abs(l.y - 0.7194) < 0.02, "\(l)") }
        if let f = s.tiles.first { t.check("first tile on Soulgra", abs(f.x - 0.4275) < 0.012 && abs(f.y - 0.4217) < 0.02, "\(f)") }

        let play = (try? TextReader.read(Fixtures.cgImage("rejoin-play", folder: "extras"))) ?? []
        let ps = RejoinScreen.read(play)
        if case .play(let p) = ps { t.check("Play found bottom-left", p.x < 0.25 && p.y > 0.85, "\(p)") } else { t.check("Play found", false, "\(ps) \(play.map(\.text))") }
        let loading = (try? TextReader.read(Fixtures.cgImage("rejoin-loading", folder: "extras"))) ?? []
        let ls = RejoinScreen.read(loading)
        if case .loading(let skip) = ls { t.check("loading, with its skip link", skip != nil, "\(loading.map(\.text))") } else { t.check("loading", false, "\(ls) \(loading.map(\.text))") }
    }
}


/// Independent review 2026-12-02 (before v0.2.0).
@MainActor
func reviewFixChecks0202(_ t: CheckRunner) {
    t.run("review fixes 2026-12-02") {
        // Sell All's confirm (no fish named) outside Sell All: Cancel, never sell everything.
        var cfg = FishSaleConfig.lists; cfg.sellFish = ["Monk Fish"]
        let ok = CGPoint(x: 0.43, y: 0.58), cancel = CGPoint(x: 0.57, y: 0.58)
        let monk = TextBox(text: "Monk Fish", rect: CGRect(x: 0.40, y: 0.43, width: 0.06, height: 0.02))
        let shop = FishShopScreen(tiles: [monk], selected: nil, sellButton: CGPoint(x: 0.27, y: 0.75), close: nil)
        var v = FishSaleTrip(config: cfg, builtIn: nil)
        _ = v.next(.shop(shop), nowMs: 0)
        var sel = shop; sel.selected = "Monk Fish"
        _ = v.next(.shop(sel), nowMs: 800)
        t.check("confirm with no fish name: Cancel", v.next(.confirm(name: "", sell: ok, cancel: cancel), nowMs: 1_600) == .click(cancel))

        // Biome Randomizer: another item's text still showing is never the Randomizer.
        t.check("both biome items have a phrase of their own (owner 2026-12-08)", PotionCatalog.isStrongSignature("Biome Randomizer")
                && PotionCatalog.isStrongSignature("Strange Controller"))
        let search = CGPoint(x: 0.73, y: 0.37), tileP = CGPoint(x: 0.44, y: 0.46), use = CGPoint(x: 0.3, y: 0.7)
        let potionText = "Gives you luck in the Glitched biome"
        func inv(_ d: String, _ tiles: [PotionTile]) -> PotionObservation {
            .inventory(PotionScreen(isOpen: true, itemsActive: true, itemsTab: nil, search: search, tiles: tiles,
                                    description: d, use: use, quantity: nil, quantityIsOne: false))
        }
        let rnd = PotionTile(name: "Biome Randomizer", count: 1, center: tileP)
        var p = PotionPopper(plan: [("Biome Randomizer", 1)])
        _ = p.next(inv(potionText, []))
        _ = p.next(inv(potionText, [rnd]))
        t.check("another item's biome text still selected: never Use", p.next(inv(potionText, [rnd])) != .use(use))
        var q = PotionPopper(plan: [("Biome Randomizer", 1)])
        _ = q.next(inv(potionText, []))
        _ = q.next(inv(potionText, [rnd]))
        t.check("its own new text after the click: Use", q.next(inv("A Fully Functional Dimension-Manipulating device.", [rnd])) == .use(use))

        // Mari without a space ("Marihas"): still Mari. Rin stays a whole word.
        t.check("'Marihas arrived' is Mari", MerchantChat.arrivals(in: ["[Merchant]: Marihas arrived on the island..."]) == [.mari])
        // Rin doesn't pause the chat watch (Mari can still be seen right after).
        var w = MerchantWatch()
        _ = w.newArrivals(in: ["[Tip]: hello"], at: 0)
        _ = w.newArrivals(in: ["[Tip]: hello", "[Merchant]: Rin has arrived on the island!!"], at: 10)
        t.check("Rin, then Mari a minute later: Mari seen", w.newArrivals(in: ["[Tip]: hello", "[Merchant]: Rin has arrived on the island!!",
                                                                             "[Merchant]: Mari has arrived on the island..."], at: 70) == [.mari])

        // Discord: JPEG parts say so.
        let body = String(decoding: DiscordPayload.multipart(content: "x", files: [("a.jpg", Data([1]))], boundary: "B"), as: UTF8.self)
        t.check("JPEG attachment typed image/jpeg", body.contains("filename=\"a.jpg\"\r\nContent-Type: image/jpeg"))

        // Rejoin: remembered across app restarts; Play only for real spellings.
        var x = ExtrasConfig(); x.rejoinLastDay = "2026-12-3"
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let d3 = cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 0, minute: 10))!
        t.check("already rejoined today (saved): no", !RejoinSchedule(lastDay: x.rejoinLastDay).due(now: d3, minuteUTC: 2))
        t.check("day key", RejoinSchedule.day(d3) == "2026-12-3")
        func box(_ s: String) -> TextBox { TextBox(text: s, rect: CGRect(x: 0.1, y: 0.85, width: 0.1, height: 0.03)) }
        t.check("'Plus' in the corner isn't Play", RejoinScreen.read([box("Plus")]) == .unknown)
        t.check("'Plov' is Play", RejoinScreen.read([box("Plov")]) != .unknown)
    }
}

/// Owner 2026-12-02: every pass clicked every aura again. A picture of each page of the grid is kept;
/// a page that looks the same as last time is skipped.
@MainActor
func auraPageMemoryChecks(_ t: CheckRunner) {
    t.run("Aura Storage pages remembered by picture") {
        let img = RGBAImage(cgImage: Fixtures.cgImage("aura-storage", folder: "extras"))
        let boxes = (try? TextReader.read(Fixtures.cgImage("aura-storage", folder: "extras"))) ?? []
        let s = AuraStorageReader.read(boxes, aspect: Double(img.width) / Double(img.height))
        let a = AuraGridSignature.make(img, tiles: s.tiles)
        t.check("a picture of the grid", a.count == AuraGridSignature.width * AuraGridSignature.height)
        // Same page, a little shimmer (animated names): still the same.
        var px = img.pixels
        for i in stride(from: 0, to: px.count, by: 4 * 97) { px[i] = px[i] &+ 9 }
        let shimmer = AuraGridSignature.make(RGBAImage(width: img.width, height: img.height, pixels: px), tiles: s.tiles)
        t.check("shimmer: same page", AuraGridSignature.same(a, shimmer))
        // A new aura in a tile: different.
        var nx = img.pixels
        let t0 = s.tiles[9]
        for y in Int((t0.y - 0.03) * Double(img.height))..<Int((t0.y + 0.03) * Double(img.height)) {
            for x in Int((t0.x - 0.018) * Double(img.width))..<Int((t0.x + 0.018) * Double(img.width)) {
                let i = (y * img.width + x) * 4; nx[i] = 255; nx[i + 1] = 230; nx[i + 2] = 40
            }
        }
        let changed = AuraGridSignature.make(RGBAImage(width: img.width, height: img.height, pixels: nx), tiles: s.tiles)
        t.check("one tile changed: different page", !AuraGridSignature.same(a, changed))

        let close = CGPoint(x: 0.73, y: 0.3)
        let tiles = (0..<3).map { CGPoint(x: 0.4 + Double($0) * 0.04, y: 0.42) }
        func screen(_ sig: [UInt8]) -> AuraLockObservation {
            .storage(AuraStorageScreen(isOpen: true, rarity: nil, rolledAt: nil, lock: nil, isLocked: false, close: close,
                                       tiles: tiles, signature: sig))
        }
        var l = AuraLocker(threshold: 1_000_000, knownPages: [a, changed])
        t.check("page 1 as last time: skip it (scroll)", l.next(screen(a)) == .scroll)
        t.check("page 2 as last time: skip it (scroll)", l.next(screen(changed)) == .scroll)
        t.check("scrolling shows page 2 again: the end, back to the top", l.next(screen(changed)) == .toTop)
        t.check("then close", l.next(screen(changed)) == .close)
        t.check("pages kept for next time", l.pages.count == 2 && AuraGridSignature.same(l.pages[0], a))
        var n = AuraLocker(threshold: 1_000_000, knownPages: [a])
        t.check("a page that changed: its auras are checked", n.next(screen(changed)) == .click(tiles[0]))
    }
}

/// Owner 2026-12-02: a toggle to send a picture of what the merchant sells.
@MainActor
func shopScreenshotChecks(_ t: CheckRunner) {
    t.run("merchant shop pictures") {
        let fake = FakeTransport([])
        let sender = WebhookSender(transport: fake, sleep: { _ in })
        var shots = WebhookConfig(name: "captures", url: "https://discord.com/api/webhooks/1/x", merchants: false); shots.screenshots = true
        let merch = WebhookConfig(name: "merchants", url: "https://discord.com/api/webhooks/2/y", biomes: false, errors: false)
        let hooks = [shots, merch]
        let results = sem { await sender.sendImages(content: "x", files: [("shop.jpg", Data([1]))], to: hooks, kind: .merchants) }
        t.check("the shop picture goes to the Merchants webhook", results == [.skipped("captures"), .sent("merchants")], "\(results)")
        t.check("off by default", MerchantConfig().shopScreenshots == false)
        let old = try JSONDecoder().decode(MerchantConfig.self, from: Data(#"{"alerts":true,"goToMerchants":true}"#.utf8))
        t.check("older settings still load, toggle off", old.goToMerchants && !old.shopScreenshots)
        var on = MerchantConfig(); on.shopScreenshots = true
        let back = try JSONDecoder().decode(MerchantConfig.self, from: try JSONEncoder().encode(on))
        t.check("the toggle is saved", back.shopScreenshots)
    }
}


/// Owner 2026-12-02: every 20 minutes; a storage with many auras is scrolled through to the end (not 5 pages),
/// and the list is always scrolled back up before it is closed.
@MainActor
func auraLockPagesChecks(_ t: CheckRunner) {
    t.run("auto-lock: every 20 minutes, every page, back to the top") {
        t.check("every 20 minutes", AuraLocker.everyMinutes == 20)
        let tiles = (0..<2).map { CGPoint(x: 0.4 + Double($0) * 0.04, y: 0.42) }
        func screen(_ id: Int) -> AuraLockObservation {
            .storage(AuraStorageScreen(isOpen: true, rarity: 9_000_000, rolledAt: id, lock: nil, isLocked: true, close: nil, tiles: tiles))
        }
        var l = AuraLocker(threshold: 1_000_000)
        var id = 0, scrolls = 0, last: AuraLockCommand = .wait(0)
        // 12 pages of rare, already-locked auras: every page is gone through.
        for _ in 0..<200 {
            let page = scrolls
            last = l.next(page < 12 ? screen(page * 10 + id) : screen(-1))
            if last == .scroll { scrolls += 1; id = 0 } else { id += 1 }
            if last == .toTop || last == .close { break }
        }
        t.check("12 pages scrolled through (was 4)", scrolls >= 11, "\(scrolls)")
        t.check("ends by going back to the top", last == .toTop)
    }
}

/// Owner 2026-12-02: a rare roll plays a cutscene and equips the aura. The macro then opens the Aura Storage,
/// clicks the tile that flashes white (the equipped one), locks it when rare enough (never unlocks) and
/// unequips it, so its effect doesn't get in the way of fishing.
@MainActor
func equippedAuraChecks(_ t: CheckRunner) {
    t.run("equipped aura: lock it, unequip it") {
        t.check("cutscene '1 in 2,500,000' with a 1,000,000 limit: rare roll",
                AuraRollWatch.rareRoll(["Fishing", "Sailor", "1 in 2,500,000"], threshold: 1_000_000) == 2_500_000)
        t.check("'1 in 16' (a common roll): nothing", AuraRollWatch.rareRoll(["1 in 16"], threshold: 1_000_000) == nil)
        t.check("a chat line about someone's roll: nothing",
                AuraRollWatch.rareRoll(["[Server]: X HAS FOUND Y, CHANCE OF 1 IN 5,000,000"], threshold: 1_000_000) == nil)
        t.check("lock off: nothing", AuraRollWatch.rareRoll(["1 in 2,500,000"], threshold: 0) == nil)

        // Brightness of 3 tiles over 4 frames: the middle one strobes.
        t.check("the strobing tile is found", FlashingTile.find([[40, 60, 50], [41, 200, 51], [40, 70, 49], [42, 210, 50]]) == 1)
        t.check("nothing strobes: none", FlashingTile.find([[40, 60, 50], [43, 63, 52], [40, 61, 49]]) == nil)

        let unequipBoxes = [TextBox(text: "Aura Storage", rect: CGRect(x: 0.45, y: 0.29, width: 0.12, height: 0.02)),
                            TextBox(text: "Unequip", rect: CGRect(x: 0.25, y: 0.66, width: 0.05, height: 0.02)),
                            TextBox(text: "Equip", rect: CGRect(x: 0.25, y: 0.70, width: 0.05, height: 0.02))]
        let ue = AuraStorageReader.read(unequipBoxes, aspect: 1.72)
        t.check("Unequip button read", ue.unequip.map { abs($0.y - 0.67) < 0.001 } ?? false)
        t.check("Equip alone is not Unequip", AuraStorageReader.read([unequipBoxes[0], unequipBoxes[2]], aspect: 1.72).unequip == nil)

        let tiles = (0..<3).map { CGPoint(x: 0.4 + Double($0) * 0.04, y: 0.42) }
        let lockB = CGPoint(x: 0.325, y: 0.67), unB = CGPoint(x: 0.25, y: 0.67)
        func screen(rarity: Int?, lock: Bool, locked: Bool, unequip: Bool, flashing: CGPoint? = nil) -> EquippedAuraObservation {
            var s = AuraStorageScreen(isOpen: true, rarity: rarity, rolledAt: 5, lock: lock ? lockB : nil, isLocked: locked,
                                      close: nil, tiles: tiles)
            s.unequip = unequip ? unB : nil
            return .storage(s, flashing: flashing)
        }
        var e = EquippedAuraLocker(threshold: 1_000_000)
        t.check("closed: open the storage", e.next(.closed) == .open)
        t.check("flashing tile: click it", e.next(screen(rarity: nil, lock: false, locked: false, unequip: false, flashing: tiles[2])) == .click(tiles[2]))
        t.check("Lock seen once: look again", e.next(screen(rarity: 2_500_000, lock: true, locked: false, unequip: true)) == .wait(400))
        t.check("Lock seen twice: Lock", e.next(screen(rarity: 2_500_000, lock: true, locked: false, unequip: true)) == .click(lockB))
        t.check("let the game redraw", e.next(screen(rarity: 2_500_000, lock: true, locked: false, unequip: true)) == .wait(1_500))
        t.check("locked: now Unequip", e.next(screen(rarity: 2_500_000, lock: false, locked: true, unequip: true)) == .click(unB))
        t.check("unequipped: back to the top", e.next(screen(rarity: 2_500_000, lock: false, locked: true, unequip: false)) == .toTop)
        t.check("then close", e.next(screen(rarity: 2_500_000, lock: false, locked: true, unequip: false)) == .close)
        t.check("finished, locked and unequipped", { if case .finished(let s) = e.next(.closed) { s.contains("locked") && s.contains("unequipped") } else { false } }())

        var common = EquippedAuraLocker(threshold: 1_000_000)
        _ = common.next(screen(rarity: nil, lock: false, locked: false, unequip: false, flashing: tiles[0]))
        t.check("under the limit: no Lock, just Unequip", common.next(screen(rarity: 50_000, lock: true, locked: false, unequip: true)) == .click(unB))

        var already = EquippedAuraLocker(threshold: 1_000_000)
        _ = already.next(screen(rarity: nil, lock: false, locked: false, unequip: false, flashing: tiles[0]))
        t.check("already locked (Unlock showing): never touched, just Unequip",
                already.next(screen(rarity: 9_000_000, lock: false, locked: true, unequip: true)) == .click(unB))

        var none = EquippedAuraLocker(threshold: 1_000_000)
        var cmds: [AuraLockCommand] = []
        for _ in 0..<12 { let c = none.next(screen(rarity: nil, lock: false, locked: false, unequip: false)); cmds.append(c); if c == .toTop { break } }
        t.check("no flashing tile: looks on the next pages, then gives up (back to the top)",
                cmds.contains(.scroll) && cmds.last == .toTop, "\(cmds)")
    }
}
