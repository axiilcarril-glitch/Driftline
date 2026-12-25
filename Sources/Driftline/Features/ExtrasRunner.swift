import AppKit
import CoreGraphics
import Foundation
import DriftlineCore

/// Discord captures, aura auto-lock and auto-rejoin, done in the game (owner, 2026-12-02;
/// docs/superpowers/specs/2026-12-02-discord-captures-aura-lock-rejoin-design.md).
@MainActor
final class ExtrasRunner {
    private let merchants: MerchantRunner
    init(merchants: MerchantRunner) { self.merchants = merchants }

    /// The Aura Storage icon: first of the left menu (owner's screenshot), the second as a fallback.
    static let auraIcons = [CGPoint(x: 0.019, y: 0.394), CGPoint(x: 0.019, y: 0.443)]

    private func frame() async throws -> (CGImage, [TextBox], Double) {
        let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
        let boxes = try await Task.detached(priority: .userInitiated) { try TextReader.read(image) }.value
        return (image, boxes, Double(image.width) / Double(image.height))
    }

    private func click(_ p: CGPoint, wait ms: Int = 600) async throws {
        try InputPoster.shared.hover(atNormalized: p)
        try await Task.sleep(for: .milliseconds(120))
        try await InputPoster.shared.click(atNormalized: p)
        try await Task.sleep(for: .milliseconds(ms))
    }

    /// At most 1600 px wide, JPEG: two Retina PNGs went over Discord's 10 MB per message (review 2026-12-02).
    static func jpeg(_ image: CGImage) -> Data? {
        let scale = min(1, 1600 / Double(image.width))
        let w = Int(Double(image.width) * scale), h = Int(Double(image.height) * scale)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let small = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: small).representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }

    // MARK: Aura Storage

    /// Opens the Aura Storage; true once its title is read.
    func openAuraStorage() async throws -> Bool {
        for icon in Self.auraIcons {
            try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)   // the chat folds away
            try await Task.sleep(for: .milliseconds(600))
            try await click(icon, wait: 300)
            // Off the icon: its tooltip mustn't be read as the panel's title (review 2026-12-02).
            try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)
            try await Task.sleep(for: .milliseconds(700))
            let (_, boxes, aspect) = try await frame()
            if AuraStorageReader.read(boxes, aspect: aspect).isOpen {
                RunLog.log("aura storage: open")
                try await scrollAurasToTop()   // the game may keep the list where it was left
                return true
            }
            // Something else opened: close it again with the same icon.
            if boxes.contains(where: { foldTitle($0.text) }) { try await click(icon, wait: 700) }
        }
        RunLog.log("aura storage: not found in the left menu")
        return false
    }

    private func foldTitle(_ t: String) -> Bool {
        let f = t.lowercased().filter(\.isLetter)
        return f == "inventory" || f == "collection" || f == "achievements" || f == "settings" || f == "quests"
    }

    /// Scrolls the aura list up until it stops moving (owner 2026-12-02: always back to the top).
    func scrollAurasToTop() async throws {
        var last: [UInt8]?
        for _ in 0..<15 {
            let (image, boxes, aspect) = try await frame()
            let s = AuraStorageReader.read(boxes, aspect: aspect)
            guard s.isOpen, let mid = s.tiles.dropFirst(s.tiles.count / 2).first else { return }
            let sig = AuraGridSignature.make(RGBAImage(cgImage: image), tiles: s.tiles)
            if let last, AuraGridSignature.same(sig, last) { RunLog.log("aura storage: at the top"); return }
            last = sig
            try await InputPoster.shared.scroll(atNormalized: mid, lines: -10)
            try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)
            try await Task.sleep(for: .milliseconds(600))
        }
    }

    func closeAuraStorage() async throws {
        try? await scrollAurasToTop()
        for _ in 0..<3 {
            let (_, boxes, aspect) = try await frame()
            let s = AuraStorageReader.read(boxes, aspect: aspect)
            guard s.isOpen else { return }
            try await click(s.close ?? Self.auraIcons[0], wait: 700)
        }
    }

    // MARK: Discord captures

    /// Inventory (Items tab) and Aura Storage, sent to the webhooks with Screenshots on.
    func capture(model: AppModel) async throws -> String {
        var files: [(name: String, data: Data)] = []
        try await MerchantRunner.clickInventoryIcon()
        try await Task.sleep(for: .milliseconds(900))
        let (img, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
        let inv = try await Task.detached(priority: .userInitiated) { try PotionInventoryReader.read(img) }.value
        if inv.isOpen, !inv.itemsActive, let tab = inv.itemsTab { try await click(tab, wait: 900) }
        // Empty the search bar first: a word left by the potions ("controller") hid everything else
        // (owner 2026-12-02).
        if inv.isOpen, let search = inv.search {
            try await click(search, wait: 250)
            for _ in 0..<25 { try await InputPoster.shared.press(.delete, holdMs: 25) }
            try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)
            try await Task.sleep(for: .milliseconds(900))
        }
        if inv.isOpen, let (image, _) = try? await ScreenGrabber.grabRobloxWindowWithFrame(), let d = Self.jpeg(image) {
            files.append(("inventory.jpg", d))
        }
        try await merchants.closeInventory()
        if try await openAuraStorage(), let (image, _) = try? await ScreenGrabber.grabRobloxWindowWithFrame(), let d = Self.jpeg(image) {
            files.append(("auras.jpg", d))
        }
        try await closeAuraStorage()
        guard !files.isEmpty else { return "Capture: nothing could be opened" }
        let results = await model.webhookSender.sendImages(content: "Driftline: inventory and auras", files: files, to: model.config.webhooks)
        model.lastAlertResults = results
        let sent = results.filter { if case .sent = $0 { true } else { false } }.count
        return "Capture sent to \(sent) webhook\(sent == 1 ? "" : "s")"
    }

    // MARK: Aura auto-lock

    /// The Aura Storage read for the lock pass: the full frame, plus the selected aura's name and rarity read
    /// again on a 3× enlargement (the stylised "1 in N" was mostly missed full-size, owner 2026-12-02), plus a
    /// small picture of the grid.
    private func storageFrame() async throws -> AuraStorageScreen {
        let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
        return try await Task.detached(priority: .userInitiated) {
            let aspect = Double(image.width) / Double(image.height)
            var boxes = try TextReader.read(image)
            var s = AuraStorageReader.read(boxes, aspect: aspect)
            guard s.isOpen, let title = boxes.first(where: { $0.text.lowercased().filter(\.isLetter).replacingOccurrences(of: "o", with: "a").contains("aurastarage") }) else { return s }
            let r = CGRect(x: title.rect.midX - 0.27, y: title.rect.midY + 0.02, width: 0.18, height: 0.11)
            if let crop = image.cropping(to: CGRect(x: r.minX * Double(image.width), y: r.minY * Double(image.height),
                                                    width: r.width * Double(image.width), height: r.height * Double(image.height))),
               let big = Self.enlarge(crop, 3) {
                let zoomed = try TextReader.read(big).map { b in
                    TextBox(text: b.text, rect: CGRect(x: r.minX + b.rect.minX * r.width, y: r.minY + b.rect.minY * r.height,
                                                       width: b.rect.width * r.width, height: b.rect.height * r.height))
                }
                boxes = zoomed + boxes
                s = AuraStorageReader.read(boxes, aspect: aspect)
            }
            s.signature = AuraGridSignature.make(RGBAImage(cgImage: image), tiles: s.tiles)
            return s
        }.value
    }

    nonisolated static func enlarge(_ img: CGImage, _ k: Int) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: img.width * k, height: img.height * k, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width * k, height: img.height * k))
        return ctx.makeImage()
    }

    func lockAuras(model: AppModel) async throws -> String {
        let x = model.config.extras
        // Pages pictured after the last pass, if it used the same rarity: unchanged pages are skipped.
        let known = x.auraPagesThreshold == x.effectiveAuraLockFrom ? x.auraPages.map { [UInt8]($0) } : []
        var locker = AuraLocker(threshold: x.effectiveAuraLockFrom, knownPages: known)
        let t0 = Date()
        defer {
            if !locker.pages.isEmpty {
                model.config.extras.auraPages = locker.pages.map { Data($0) }
                model.config.extras.auraPagesThreshold = x.effectiveAuraLockFrom
            }
        }
        // ~2 s per aura checked: a 100-aura storage needs a few minutes the first time (review 2026-12-02).
        while model.running, Date().timeIntervalSince(t0) < 480 {
            try Task.checkCancellation()
            try await UserActivity.yield(to: model)
            let s = try await storageFrame()
            let cmd = locker.next(s.isOpen ? .storage(s) : .closed)
            RunLog.log("aura lock: \(cmd)  rarity: \(s.rarity.map(String.init) ?? "—")  locked: \(s.isLocked)")
            switch cmd {
            case .open: _ = try await openAuraStorage()
            case .click(let p): try await click(p, wait: 500)
            case .scroll:
                if let mid = s.tiles.dropFirst(s.tiles.count / 2).first {
                    try await InputPoster.shared.scroll(atNormalized: mid, lines: 5)
                    try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)
                    try await Task.sleep(for: .milliseconds(700))
                }
            case .wait(let ms): try await Task.sleep(for: .milliseconds(ms))
            case .toTop: try await scrollAurasToTop()
            case .close: try await closeAuraStorage()
            case .finished(let summary): return summary
            }
        }
        try? await closeAuraStorage()
        return "Aura lock took too long (\(locker.lockedCount) locked)"
    }

    // MARK: Equipped aura (after a rare roll's cutscene)

    /// Mean brightness around each tile, on `frames` captures ~250 ms apart: the equipped tile strobes white.
    private func flashingTile(_ tiles: [CGPoint], frames: Int = 4) async throws -> CGPoint? {
        guard tiles.count > 1 else { return nil }
        let half = abs(tiles[1].x - tiles[0].x) * 0.3
        var samples: [[Double]] = []
        for k in 0..<frames {
            if k > 0 { try await Task.sleep(for: .milliseconds(250)) }
            let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
            let row = try await Task.detached(priority: .userInitiated) { () -> [Double] in
                let img = RGBAImage(cgImage: image)
                let aspect = Double(img.width) / Double(img.height)
                return tiles.map { t in
                    var sum = 0, n = 0
                    for sy in -4...4 {
                        for sx in -4...4 {
                            let x = Int((t.x + half * Double(sx) / 4) * Double(img.width))
                            let y = Int((t.y + half * aspect * Double(sy) / 4) * Double(img.height))
                            guard x >= 0, y >= 0, x < img.width, y < img.height else { continue }
                            let p = img[x, y]; sum += (p.r * 3 + p.g * 6 + p.b) / 10; n += 1
                        }
                    }
                    return n == 0 ? 0 : Double(sum) / Double(n)
                }
            }.value
            samples.append(row)
        }
        return FlashingTile.find(samples).map { tiles[$0] }
    }

    /// Finds the equipped aura, locks it when rare enough, unequips it (owner 2026-12-02).
    func handleEquippedAura(model: AppModel) async throws -> String {
        var handler = EquippedAuraLocker(threshold: model.config.extras.effectiveAuraLockFrom)
        let t0 = Date()
        while model.running, Date().timeIntervalSince(t0) < 90 {
            try Task.checkCancellation()
            try await UserActivity.yield(to: model)
            let s = try await storageFrame()
            let flashing = s.isOpen ? try await flashingTile(s.tiles) : nil
            let cmd = handler.next(s.isOpen ? .storage(s, flashing: flashing) : .closed)
            RunLog.log("equipped aura: \(cmd)  rarity: \(s.rarity.map(String.init) ?? "—")  locked: \(s.isLocked)  unequip: \(s.unequip != nil)")
            switch cmd {
            case .open: _ = try await openAuraStorage()
            case .click(let p): try await click(p, wait: 500)
            case .scroll:
                if let mid = s.tiles.dropFirst(s.tiles.count / 2).first {
                    try await InputPoster.shared.scroll(atNormalized: mid, lines: 5)
                    try InputPoster.shared.hover(atNormalized: SaleRunner.restPoint)
                    try await Task.sleep(for: .milliseconds(700))
                }
            case .wait(let ms): try await Task.sleep(for: .milliseconds(ms))
            case .toTop: try await scrollAurasToTop()
            case .close: try await closeAuraStorage()
            case .finished(let summary): return summary
            }
        }
        try? await closeAuraStorage()
        return "Equipped aura: took too long"
    }

    // MARK: Auto-rejoin

    /// Quits Roblox, opens the private server, waits for Play and clicks it. True once in the game.
    func rejoin(model: AppModel) async throws -> Bool {
        guard let url = RejoinLink.appURL(model.config.extras.rejoinLink) else {
            RunLog.log("rejoin: the private server link isn't a Roblox server link"); return false
        }
        model.rejoining = true
        defer { model.rejoining = false }
        RunLog.log("rejoin: quitting Roblox")        // never the link itself
        InputPoster.shared.releaseAll()
        if let app = RobloxWindow.runningApp() {
            app.terminate()
            for _ in 0..<20 where !app.isTerminated { try await Task.sleep(for: .milliseconds(500)) }
            if !app.isTerminated { app.forceTerminate(); try await Task.sleep(for: .seconds(2)) }
        }
        try await Task.sleep(for: .seconds(2))
        RunLog.log("rejoin: opening the private server")
        NSWorkspace.shared.open(url)
        let t0 = Date()
        var lastSkip = Date.distantPast
        while model.running, Date().timeIntervalSince(t0) < 240 {
            try Task.checkCancellation()
            try await Task.sleep(for: .seconds(2))
            guard RobloxWindow.runningApp() != nil else { continue }
            if !RobloxWindow.isFrontmost() { RobloxWindow.activate(); try await Task.sleep(for: .milliseconds(700)) }
            guard let (_, boxes, _) = try? await frame() else { continue }
            let screen = RejoinScreen.read(boxes)
            switch screen {
            case .loading(let skip):
                model.phase = "Rejoining: loading"
                if let skip, Date().timeIntervalSince(lastSkip) > 5 { lastSkip = Date(); try await click(skip, wait: 500) }
            case .play(let p):
                RunLog.log("rejoin: Play")
                model.phase = "Rejoining: Play"
                try await click(p, wait: 3_000)
            case .inGame:
                RunLog.log("rejoin: in the game")
                return true
            case .unknown:
                model.phase = "Rejoining: waiting for Roblox"
            }
        }
        RunLog.log("rejoin: the game didn't come back within 4 minutes")
        return false
    }
}
