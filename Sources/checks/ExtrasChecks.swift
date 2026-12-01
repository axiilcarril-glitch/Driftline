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
        t.check("1 in 5,000,000 not locked: Lock", l.next(screen(rarity: 5_000_000, rolledAt: 11, lock: true)) == .click(lockB))
        t.check("now locked: next tile", l.next(screen(rarity: 5_000_000, rolledAt: 11, lock: false)) == .click(tiles[1]))
        t.check("1 in 2,000 (too common): next tile", l.next(screen(rarity: 2_000, rolledAt: 12, lock: true)) == .click(tiles[2]))
        t.check("already locked: done with the view → scroll", l.next(screen(rarity: 9_000_000, rolledAt: 13, lock: false)) == .scroll)
        t.check("after the scroll only known auras: close", l.next(screen(rarity: 9_000_000, rolledAt: 13, lock: false)) != .click(lockB))
        t.check("locked 1", l.lockedCount == 1)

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
