import CoreGraphics
import Foundation
import DriftlineCore

/// Merchants during a fishing run: peek at the chat after each catch (every 20 s with fishing off), visit Mari, walk back to fishing.
@MainActor
final class MerchantRunner {
    /// The chat collapses; hovering it unfolds it (owner: hovering is fine). Every 20 s, idle only.
    static let peekEverySeconds = 20.0
    /// Where the chat sits (normalized to the Roblox window): top-left.
    static let chatHover = CGPoint(x: 0.12, y: 0.18)
    static let chatRegion = CGRect(x: 0.0, y: 0.05, width: 0.45, height: 0.32)
    /// The inventory button: 3rd icon of the left column (owner's recording).
    static let inventoryIcon = CGPoint(x: 0.017, y: 0.493)

    /// Clicks the inventory icon. The chat, unfolded by reading it (pointer over it), covers the icon and
    /// takes the click (owner 23:56: stuck after "Mari has arrived", pointer on the icon): move away so it
    /// folds, then hover the icon a moment before clicking.
    /// Collection: the book, second icon of the left menu, between Aura Storage and the inventory
    /// (owner 2026-12-03).
    static let collectionIcon = CGPoint(x: 0.019, y: 0.443)

    /// Opens Collection, then presses its [Exit]: the game turns the camera back the same way every time,
    /// so a route recorded after it always starts looking the same way (owner 2026-12-03). The screen hides
    /// the left menu, so [Exit] is the only way out (owner's screenshot). False if it didn't open.
    /// `onExit` runs after each click on [Exit]: the player can move from then on.
    func resetCameraWithCollection(onExit: (() -> Void)? = nil) async throws -> Bool {
        let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
        try await setChat(open: false)    // open, it covers [Exit] (owner 2026-12-03)
        // The Daily Rewards panel takes the click on the book (owner's picture, 2026-12-11 01:07).
        var claims = 0
        for _ in 0..<4 {
            guard let d = DailyRewards.read(try await readText(in: whole)), let p = d.click(afterClaims: claims) else { break }
            if p == d.claim { claims += 1 }
            RunLog.log("camera: Daily Rewards panel open, click \(p == d.claim ? "Claim" : "X")")
            try await InputPoster.shared.click(atNormalized: p)
            try await Task.sleep(for: .milliseconds(900))
        }
        try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)
        try await Task.sleep(for: .milliseconds(600))
        try InputPoster.shared.hover(atNormalized: Self.collectionIcon)
        try await Task.sleep(for: .milliseconds(150))
        try await InputPoster.shared.click(atNormalized: Self.collectionIcon)
        try await Task.sleep(for: .milliseconds(100))
        // Off the icon: its tooltip mustn't be read.
        try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)
        var opened = false
        for _ in 0..<6 {
            try await Task.sleep(for: .milliseconds(500))
            if CollectionScreen.read(try await readText(in: whole)).isOpen { opened = true; break }
        }
        guard opened else { RunLog.log("camera: Collection didn't open"); return false }
        for _ in 0..<4 {
            let screen = CollectionScreen.read(try await readText(in: whole))
            guard screen.isOpen, let exit = screen.exit else { break }
            try await InputPoster.shared.click(atNormalized: exit)
            onExit?()
            try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)
            try await Task.sleep(for: .milliseconds(900))
        }
        let closed = !CollectionScreen.read(try await readText(in: whole)).isOpen
        RunLog.log("camera: Collection opened, \(closed ? "closed with [Exit]" : "still open after [Exit]")")
        return closed
    }

    /// Collection failures in a row, for the rejoin below.
    private var collectionWatch = CollectionWatch()

    /// Sets the camera with Collection. Owner 2026-12-08: when the game stops opening Collection, rejoin
    /// the private server at the 3rd miss in a row (at most every 30 minutes), then try once more.
    func setCamera(model: AppModel) async throws -> Bool {
        if try await resetCameraWithCollection() { collectionWatch.opened(); return true }
        guard collectionWatch.missed(at: Date().timeIntervalSince1970) else { return false }
        guard RejoinLink.appURL(model.config.extras.rejoinLink) != nil else {
            RunLog.log("camera: Collection didn't open \(CollectionWatch.missesBeforeRejoin) times in a row; no rejoin, the private server link isn't set")
            return false
        }
        RunLog.log("camera: Collection didn't open \(CollectionWatch.missesBeforeRejoin) times in a row: rejoining")   // never the link
        let phase = model.phase
        model.phase = "Rejoining the private server (Collection wouldn't open)"
        guard try await ExtrasRunner(merchants: self).rejoin(model: model) else {
            model.stop(reason: "Couldn't rejoin the private server"); return false
        }
        model.biomeAlerts.notify(.merchant(name: "Rejoined the private server (Collection wouldn't open)"), model: model)
        model.phase = phase
        try await Task.sleep(for: .seconds(3))
        if try await resetCameraWithCollection() { collectionWatch.opened(); return true }
        return false
    }

    static func clickInventoryIcon() async throws {
        try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)
        try await Task.sleep(for: .milliseconds(700))
        try InputPoster.shared.hover(atNormalized: inventoryIcon)
        try await Task.sleep(for: .milliseconds(150))
        try await InputPoster.shared.click(atNormalized: inventoryIcon)
        // Leave the icon: with the pointer on it the inventory stayed half drawn until the owner moved the
        // mouse (owner 2026-12-02, 27 s without the search bar).
        try await Task.sleep(for: .milliseconds(100))
        try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)
    }

    private var watch = MerchantWatch()
    private var lastPeek = Date.distantPast
    private var auraBookmark = AuraBookmark()
    private let started = Date()

    func peekDue() -> Bool {
        Date().timeIntervalSince(lastPeek) >= Self.peekEverySeconds && !watch.isCoolingDown(at: Date().timeIntervalSince(started))
    }

    /// Fishing on: no 20 s timer, only the 15 min pause after a merchant.
    func peekAllowed() -> Bool { !watch.isCoolingDown(at: Date().timeIntervalSince(started)) }

    /// Unfolds the chat by hovering it, reads it, and returns a merchant that just arrived (once per visit).
    func peek() async throws -> Merchant? {
        lastPeek = Date()
        try InputPoster.shared.hover(atNormalized: Self.chatHover)
        try await Task.sleep(for: .milliseconds(450))
        let texts = MerchantChat.lines(try await readText(in: Self.chatRegion))
        try? InputPoster.shared.hover(atNormalized: CGPoint(x: 0.5, y: 0.45))
        let t = Date().timeIntervalSince(started)
        RunLog.log("chat: \(texts.count) lines, last: \(texts.last ?? "-")")
        let announcements = texts.filter { !MerchantChat.arrivals(in: [$0]).isEmpty }
        if !announcements.isEmpty { RunLog.log("chat: announcements in view: \(announcements.joined(separator: " | "))") }
        for m in watch.newArrivals(in: texts, at: t) {
            RunLog.log("merchant arrived: \(m.rawValue)")
            return m
        }
        return nil
    }

    // MARK: Chat

    /// The chat button in Roblox's top bar (owner 2026-12-03).
    static let chatIcon = CGPoint(x: 0.094, y: 0.075)

    /// Opens or closes the chat with its button, checking the result (two clicks at most).
    func setChat(open: Bool) async throws {
        for _ in 0..<3 {
            try InputPoster.shared.hover(atNormalized: Self.chatHover)
            try await Task.sleep(for: .milliseconds(450))
            if ChatWindow.isOpen(try await readText(in: Self.chatRegion)) == open { break }
            try await InputPoster.shared.click(atNormalized: Self.chatIcon)
            try await Task.sleep(for: .milliseconds(600))
        }
        try? InputPoster.shared.hover(atNormalized: CGPoint(x: 0.5, y: 0.45))
    }

    /// One chat opening for what is due: merchants (Here tab), then new auras (Server tab), then the
    /// chat is closed again (owner 2026-12-03).
    func chatCheck(_ check: ChatCheck) async throws -> (merchant: Merchant?, auras: [AuraFound]) {
        guard check.opensChat else { return (nil, []) }
        try await setChat(open: true)
        defer { RunLog.log("chat: checked \(check.steps), closing it") }
        var merchant: Merchant?, auras: [AuraFound] = []
        for step in check.steps {
            switch step {
            case .merchants: merchant = try await peek()
            case .auras: auras = try await readServerAuras()
            }
        }
        try await setChat(open: false)
        return (merchant, auras)
    }

    /// At Start: open the chat, select its Here tab, close it again.
    func prepareChat() async throws {
        try await setChat(open: true)
        try await selectHereTab()
        try await setChat(open: false)
    }

    /// The merchants and biomes are announced in the chat's Here tab: select it at Start, in case the
    /// chat was left on Server (owner, 2026-12-02).
    func selectHereTab() async throws {
        try InputPoster.shared.hover(atNormalized: Self.chatHover)
        try await Task.sleep(for: .milliseconds(450))
        defer { try? InputPoster.shared.hover(atNormalized: CGPoint(x: 0.5, y: 0.45)) }
        guard let here = ServerFeed.tab("here", in: try await readText(in: Self.chatRegion)) else {
            RunLog.log("chat: the Here tab wasn't found at start"); return
        }
        RunLog.log("chat: select the Here tab")
        try await InputPoster.shared.click(atNormalized: here)
        try await Task.sleep(for: .milliseconds(400))
    }

    /// Aura feed (owner, 2026-12-02): open the chat's Server tab, read the auras, go back to the Here tab
    /// (where the merchants are watched). Returns only the auras below the bookmark.
    func readServerAuras() async throws -> [AuraFound] {
        try InputPoster.shared.hover(atNormalized: Self.chatHover)
        try await Task.sleep(for: .milliseconds(450))
        defer { try? InputPoster.shared.hover(atNormalized: CGPoint(x: 0.5, y: 0.45)) }
        guard let server = ServerFeed.tab("server", in: try await readText(in: Self.chatRegion)) else {
            RunLog.log("aura feed: the chat's Server tab wasn't found"); return []
        }
        try await InputPoster.shared.click(atNormalized: server)
        try InputPoster.shared.hover(atNormalized: Self.chatHover)
        try await Task.sleep(for: .milliseconds(800))
        let boxes = try await readText(in: Self.chatRegion)
        let found = ServerFeed.auras(boxes)
        let new = auraBookmark.newer(found)
        RunLog.log("aura feed: \(found.count) in view, \(new.count) new\(new.isEmpty ? "" : ": " + new.map { "\($0.aura) 1/\($0.rarity)" }.joined(separator: ", "))")
        if let here = ServerFeed.tab("here", in: boxes) {
            try await InputPoster.shared.click(atNormalized: here)
            try await Task.sleep(for: .milliseconds(400))
        } else {
            RunLog.log("aura feed: the Here tab wasn't found, the chat stays on Server")
        }
        return new
    }

    // MARK: Visit

    enum VisitResult { case done(String), noMerchant }

    /// The Merchant Controller doesn't work while fishing (owner): click the panel's Exit first.
    /// Returns once the waiting panel is gone (or after two tries).
    func leaveFishing(observe: () async throws -> ScreenLook) async throws {
        for _ in 0..<2 {
            let look = try await observe()
            guard look.screen.isFishingPanel, let exit = FishingScreenClassifier.exitButton(texts: look.boxes) else { return }
            RunLog.log("merchant: leaving fishing (Exit)")
            try await InputPoster.shared.click(atNormalized: exit)
            try await Task.sleep(for: .milliseconds(1200))
        }
    }

    /// Teleports to the merchant, buys the wishlist and closes the shop.
    func visit(_ m: Merchant, model: AppModel) async throws -> VisitResult {
        let r = try await runVisit(m, model: model)
        if case .noMerchant = r { watch.noMerchant() } else { watch.visitDone() }
        return r
    }

    private func runVisit(_ m: Merchant, model: AppModel) async throws -> VisitResult {
        let cfg = model.config.merchants
        // Jester (owner 2026-12-03): his list, paid in Dark Points, after exchanging the ticked items.
        var v = m == .jester
            ? MerchantVisit(wishlist: cfg.jesterBuy, bought: model.sessionBought, minCoins: cfg.minDarkPoints, exchange: cfg.effectiveJesterExchange)
            : MerchantVisit(wishlist: cfg.mariWishlist, bought: model.sessionBought, minCoins: cfg.minCoins)
        let t0 = Date()
        var shopSent = false
        var lastShopLine = ""
        var loggedHUD: HUDReading?
        lastHUD = nil
        while model.running, Date().timeIntervalSince(t0) < 120 {
            try Task.checkCancellation()
            try await UserActivity.yield(to: model)
            let obs = try await observeVisit(teleported: v.teleported)
            // The coin counters show before the shop opens, not in it (owner 2026-12-06): remember them.
            if let hud = lastHUD {
                v.sawHUD(coins: hud.coins, darkPoints: hud.darkPoints)
                if hud != loggedHUD { loggedHUD = hud; RunLog.log("visit: HUD coins \(hud.coins.map(String.init) ?? "?") Dark Points \(hud.darkPoints.map(String.init) ?? "?")") }
            }
            // A picture of what the merchant sells, once per visit, to the Merchants webhooks (owner 2026-12-02).
            if case .shop = obs, cfg.shopScreenshots, !shopSent {
                shopSent = true
                try await Task.sleep(for: .milliseconds(400))   // let the shop finish drawing
                if let (image, _) = try? await ScreenGrabber.grabRobloxWindowWithFrame(), let d = ExtrasRunner.jpeg(image) {
                    let results = await model.webhookSender.sendImages(content: "Driftline: \(m.rawValue)'s shop", files: [("shop.jpg", d)],
                                                                       to: model.config.webhooks, kind: .merchants)
                    RunLog.log("visit: shop picture \(results)")
                }
            }
            // What the shop shows, once per change: to know why something wasn't bought (owner 2026-12-04).
            if case .shop(let shop, let coins) = obs {
                let line = "slots \(shop.slots.map(\.text)) selected \"\(shop.selected)\" price \(shop.unitPrice.map(String.init) ?? "?") stock \(shop.stockLeft.map(String.init) ?? "?") coins \(coins.map(String.init) ?? "?")"
                if line != lastShopLine { lastShopLine = line; RunLog.log("visit: shop shows \(line)\(shop.selected.isEmpty ? "  text: \(lastTexts.prefix(30).joined(separator: " | "))" : "")") }
            }
            let missed = v.missedPurchases
            let cmd = v.next(obs, nowMs: Int(Date().timeIntervalSince(t0) * 1000))
            // A picture of a purchase that didn't go through, to know why (owner 2026-12-25).
            if v.missedPurchases > missed, let (img, _) = try? await ScreenGrabber.grabRobloxWindowWithFrame() {
                let stamp = { let f = DateFormatter(); f.dateFormat = "HH-mm-ss"; return f.string(from: Date()) }()
                try? CaptureSession.writePNG(img, to: RunLog.directory.appendingPathComponent("purchase-missed-\(stamp).png"))
                RunLog.log("visit: the purchase didn't go through, saved purchase-missed-\(stamp).png")
            }
            if case .wait = cmd {} else { RunLog.log("visit: \(cmd)") }
            switch cmd {
            case .openInventory: try await Self.clickInventoryIcon(); try await Task.sleep(for: .milliseconds(700))
            case .click(let p): try await InputPoster.shared.click(atNormalized: p); try await Task.sleep(for: .milliseconds(500))
            case .type(let keys):
                // Empty the bar first: a word left by the potions would be typed in front of "mer".
                for _ in 0..<15 { try await InputPoster.shared.press(.delete, holdMs: 25) }
                try await InputPoster.shared.typeText(keys.map(\.rawValue).joined())
                try await Task.sleep(for: .milliseconds(600))
            case .press(let k): try await InputPoster.shared.press(k, holdMs: 80); try await Task.sleep(for: .milliseconds(1200))
            case .turnCamera(let k, let ms): try await InputPoster.shared.press(k, holdMs: ms); try await Task.sleep(for: .milliseconds(250))
            case .buy(let field, let qty, let purchase):
                try await InputPoster.shared.click(atNormalized: field)
                // Enough to clear a long "Set to Max" value like 123,456 (review 2026-12-03).
                for _ in 0..<12 { try await InputPoster.shared.press(.delete, holdMs: 30) }
                try await InputPoster.shared.typeText(String(qty))
                try await Task.sleep(for: .milliseconds(200))
                try await InputPoster.shared.click(atNormalized: purchase)
                try await Task.sleep(for: .milliseconds(800))
            case .wait(let ms): try await Task.sleep(for: .milliseconds(ms))
            case .finished(let s): model.sessionBought = v.bought; return .done(s)
            case .giveUp(let r): model.sessionBought = v.bought; return .done(r)
            case .noMerchant:
                model.sessionBought = v.bought
                // The inventory stays open behind the warning: close it before fishing again.
                try await closeInventory()
                return .noMerchant
            }
        }
        model.sessionBought = v.bought
        return .done("Visit took too long. " + v.summary)
    }

    /// Closes what a visit can leave in front of the game: a merchant's dialog (Leave) and the
    /// inventory (its X). Owner 2026-12-02 10:14: both stayed open and the Fish button did nothing.
    func clearLeftovers() async throws {
        var sweep = LeftoverSweep()
        var dailyClaims = 0
        while true {
            let boxes = try await readText(in: CGRect(x: 0, y: 0, width: 1, height: 1))
            let found = LeftoverWindow.find(boxes)
            switch sweep.next(clear: found == nil) {
            case .done: return
            case .gaveUp: RunLog.log("leftover: a window is still open after 8 tries"); return
            case .lookAgain: break
            case .close:
                switch found {
                case .merchantDialog(let leave)?:
                    RunLog.log(String(format: "leftover: merchant dialog, click Leave at (%.3f, %.3f)", leave.x, leave.y))
                    try await InputPoster.shared.click(atNormalized: leave)
                case .inventory(let x)?:
                    RunLog.log(String(format: "leftover: inventory open, click X at (%.3f, %.3f)", x.x, x.y))
                    try await InputPoster.shared.click(atNormalized: x)
                case .exchanger(let x)?:
                    RunLog.log(String(format: "leftover: Jester's Item Exchanger, click X at (%.3f, %.3f)", x.x, x.y))
                    try await InputPoster.shared.click(atNormalized: x)
                case .fishResult(let x)?:
                    RunLog.log(String(format: "leftover: fishing result window, click its cross at (%.3f, %.3f)", x.x, x.y))
                    try await InputPoster.shared.click(atNormalized: x)
                case .collection(let e)?:
                    RunLog.log(String(format: "leftover: Collection open, click [Exit] at (%.3f, %.3f)", e.x, e.y))
                    try await InputPoster.shared.click(atNormalized: e)
                case .workshop(let x)?:
                    RunLog.log(String(format: "leftover: Jake's Workshop, click X at (%.3f, %.3f)", x.x, x.y))
                    try await InputPoster.shared.click(atNormalized: x)
                case .dailyRewards(let d)?:
                    guard let p = d.click(afterClaims: dailyClaims) else { break }
                    if p == d.claim { dailyClaims += 1 }
                    RunLog.log(String(format: "leftover: Daily Rewards panel, click %@ at (%.3f, %.3f)", p == d.claim ? "Claim" : "X", p.x, p.y))
                    try await InputPoster.shared.click(atNormalized: p)
                case nil: break
                }
            }
            // Long enough for a merchant's dialog to come back after its shop closes.
            try await Task.sleep(for: .milliseconds(1200))
        }
    }

    /// Closes the inventory and checks it is gone: its X twice, then the inventory icon (it toggles).
    func closeInventory() async throws {
        for attempt in 1...3 {
            let boxes = try await readText(in: CGRect(x: 0, y: 0, width: 1, height: 1))
            guard InventoryReader.isOpen(boxes) else { RunLog.log("inventory closed"); return }
            if attempt < 3, let x = InventoryReader.closeButton(boxes) {
                RunLog.log(String(format: "inventory: click X at (%.3f, %.3f)", x.x, x.y))
                try await InputPoster.shared.click(atNormalized: x)
            } else {
                RunLog.log("inventory: click the inventory icon to close it")
                try await Self.clickInventoryIcon()
            }
            try await Task.sleep(for: .milliseconds(700))
        }
        RunLog.log("inventory: still open after 3 tries")
    }

    struct HUDReading: Equatable { var coins: Int?; var darkPoints: Int? }
    /// The counters on the last visit frame, when any showed.
    private var lastHUD: HUDReading?
    /// The last frame's text, logged when the shop's selected item can't be read.
    private var lastTexts: [String] = []

    private func observeVisit(teleported: Bool) async throws -> VisitObservation {
        let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
        let boxes = try await Task.detached(priority: .userInitiated) { try TextReader.read(image) }.value
        lastTexts = boxes.map(\.text).filter { $0.count > 2 }
        let hud = HUDReading(coins: HUD.coins(texts: boxes), darkPoints: HUD.darkPoints(texts: boxes))
        lastHUD = hud.coins == nil && hud.darkPoints == nil ? nil : hud
        let aspect = Double(image.width) / Double(image.height)
        if let left = MerchantChat.leavesIn(boxes.map(\.text)) {
            watch.merchantLeaves(inSeconds: left, at: Date().timeIntervalSince(started))
        }
        func box(_ f: (String) -> Bool) -> TextBox? { boxes.first { f($0.text.lowercased()) } }
        if MerchantChat.isNoMerchantWarning(boxes) { return .noMerchant }
        if let d = DailyRewards.read(boxes) { RunLog.log("visit: Daily Rewards panel open"); return .dailyRewards(d) }
        if let ex = ExchangeReader.read(boxes) { return .exchanger(ex) }
        if let shop = ShopReader.read(boxes) {
            return .shop(shop, coins: shop.merchant == .jester ? HUD.darkPoints(texts: boxes) : HUD.coins(texts: boxes))
        }
        if let open = DialogReader.openButton(boxes) {
            if let exch = DialogReader.exchangeButton(boxes) { return .jesterDialog(open: open, exchange: exch) }
            return .dialog(open: open)
        }
        // Before the teleport it's someone else's, and it would hide the open inventory.
        if teleported, box({ $0 == "talk" }) != nil { return .talkPrompt }
        if box({ $0.contains("inventory") }) != nil {
            let items = box { $0 == "items" }?.center
            let active = box { ["potion", "tool", "material"].contains($0) } != nil || box { $0.contains("teleporter") } != nil
            // A word left in the search bar hides "Search" (owner 16:31: "controller"): then the bar's place
            // from the tabs, as the potions find it.
            let search = box { $0.contains("search") || $0 == "mer" }?.center
                ?? PotionInventoryReader.layout(boxes, aspect: aspect).search
            let tele = box { $0.contains("teleporter") && !$0.contains("teleports") }?.center
            let use = box { $0.contains("teleports you") } != nil ? box({ $0 == "use" })?.center : nil
            return .inventory(itemsTab: items, searchField: search, teleporter: use == nil ? tele : nil, useButton: use, itemsActive: active)
        }
        return .nothing
    }

    func readText(in region: CGRect) async throws -> [TextBox] {
        let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
        return try await Task.detached(priority: .userInitiated) {
            let crop = image.cropping(to: CGRect(x: region.minX * Double(image.width), y: region.minY * Double(image.height),
                                                 width: region.width * Double(image.width), height: region.height * Double(image.height))) ?? image
            return try TextReader.read(crop).map { b in
                TextBox(text: b.text, rect: CGRect(x: region.minX + b.rect.minX * region.width, y: region.minY + b.rect.minY * region.height,
                                                   width: b.rect.width * region.width, height: b.rect.height * region.height))
            }
        }.value
    }

    // MARK: Respawn

    /// Reset (Esc, R), then click "Respawn" on the game's "Are you sure you want to respawn your
    /// character?" prompt (owner's recording 2026-12-01 12:10).
    func respawn() async throws {
        // Escape opens Roblox's menu and R asks to respawn. When the R is missed the menu stays open and
        // every key meant for the game presses its buttons (owner 13:48: Space on "Unmute All"): close it
        // and try again; never walk away with the menu open.
        // Only a menu found open is retried: with no prompt and no menu, the reset may have gone through.
        for attempt in 1...3 {
            try await InputPoster.shared.runReset()
            var menuClosed = false
            for _ in 0..<6 {
                try await Task.sleep(for: .milliseconds(500))
                let boxes = try await readText(in: CGRect(x: 0, y: 0, width: 1, height: 1))
                if case .respawnPrompt(let p) = SaleScreenReader.read(boxes) {
                    RunLog.log("respawn: click Respawn")
                    try await InputPoster.shared.click(atNormalized: p)
                    return
                }
                if RobloxMenu.isOpen(boxes) {
                    RunLog.log("respawn: the Roblox menu is open without the respawn question, close it (try \(attempt))")
                    try await InputPoster.shared.press(.escape, holdMs: 60)
                    try await Task.sleep(for: .milliseconds(800))
                    menuClosed = true
                    break
                }
            }
            if !menuClosed { break }
        }
        RunLog.log("respawn: no prompt seen")
        if RobloxMenu.isOpen(try await readText(in: CGRect(x: 0, y: 0, width: 1, height: 1))) {
            try await InputPoster.shared.press(.escape, holdMs: 60)
            RunLog.log("respawn: closed the Roblox menu")
        }
    }

    // MARK: Back to fishing

    /// Back to the spot: reset, Collection, the recorded route; again until the Fish panel shows. Owner
    /// 2026-12-08: no search walk or steps around, only Collection and the route.
    func returnToFishing(model: AppModel, isAtSpot: () async throws -> Bool) async throws -> Bool {
        var budget = ResetBudget(ResetBudgetConfig(maxResets: model.config.merchants.returnResets, windowSeconds: 3600))
        // The panel must still be there a moment later: the character can slide past the spot after
        // the key is released (owner 2026-12-02 11:27: found, then lost 2 s later and the run ended).
        func settled() async throws -> Bool {
            guard try await isAtSpot() else { return false }
            try await Task.sleep(for: .milliseconds(1200))
            if try await isAtSpot() { return true }
            RunLog.log("return: the Fishing panel showed, then went away: keep looking")
            return false
        }
        // The recorded route (owner 2026-12-02 22:55): camera set with Collection (owner 2026-12-03), replay, done when
        // the Fishing panel shows; reset and replay again if not.
        guard let route = model.config.merchants.effectiveSpotRoute() else {
            RunLog.log("return: no route to the fishing spot (record one)")
            return false
        }
        var boardMisses = 0
        for n in 0..<max(1, model.config.merchants.returnResets) {
            guard model.running, budget.request() else { break }
            model.phase = "Walking to the fishing spot (try \(n + 1))"
            RunLog.log("return: route try \(n + 1)")
            try await UserActivity.yield(to: model)
            // A window left open ("Fishing Failed", owner 2026-12-03) hides the Fish button: close it first.
            try await clearLeftovers()
            if try await settled() { RunLog.log("return: Fishing panel found after closing a window"); return true }
            try await respawn()
            try await Task.sleep(for: .milliseconds(3500))
            guard try await setCamera(model: model) else {
                guard model.running else { return false }
                RunLog.log("return: camera not set (Collection), resetting again")
                // A picture of what the camera saw, to know why (owner 2026-12-03: 5 misses in a row).
                if boardMisses < 2, let (img, _) = try? await ScreenGrabber.grabRobloxWindowWithFrame() {
                    boardMisses += 1
                    let stamp = { let f = DateFormatter(); f.dateFormat = "HH-mm-ss"; return f.string(from: Date()) }()
                    try? CaptureSession.writePNG(img, to: RunLog.directory.appendingPathComponent("camera-missed-\(stamp).png"))
                    RunLog.log("return: saved camera-missed-\(stamp).png")
                }
                continue
            }
            _ = try await RouteRecording.play(route, reader: self, region: FishingRunner.textRegion) { RouteRecording.atFishingSpot($0) }
            if try await settled() { RunLog.log("return: Fishing panel found after the route"); return true }
            try await clearLeftovers()
            if try await settled() { RunLog.log("return: Fishing panel found after closing a window"); return true }
        }
        return false
    }
}
