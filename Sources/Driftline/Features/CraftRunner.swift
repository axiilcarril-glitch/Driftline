import CoreGraphics
import Foundation
import DriftlineCore

/// Goes to Jake and to the potion cauldron, reads the chosen crafts and sends what changed (owner 2026-12-15).
@MainActor
final class CraftRunner {
    private let merchants: MerchantRunner
    init(merchants: MerchantRunner) { self.merchants = merchants }

    /// Over the middle of the window: on neither panel, and away from the chat.
    private static let restPoint = CGPoint(x: 0.5, y: 0.2)
    private static let whole = CGRect(x: 0, y: 0, width: 1, height: 1)

    private func look(_ station: CraftStation) async throws -> (CraftObservation, CGImage, [TextBox]) {
        let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
        let (obs, boxes) = try await Task.detached(priority: .userInitiated) {
            let boxes = try TextReader.read(image)
            return (CraftReader.observe(boxes, image: RGBAImage(cgImage: image), at: station), boxes)
        }.value
        return (obs, image, boxes)
    }

    private func savePicture(_ image: CGImage, _ name: String) {
        let stamp = { let f = DateFormatter(); f.dateFormat = "HH-mm-ss"; return f.string(from: Date()) }()
        let file = "\(name)-\(stamp).png"
        try? CaptureSession.writePNG(image, to: RunLog.directory.appendingPathComponent(file))
        RunLog.log("craft: saved \(file)")
    }

    /// One check of every chosen craft. Failing never stops the run: it is said, and tried again next time.
    func check(model: AppModel) async throws {
        for station in model.config.crafting.reachable {
            guard model.running else { return }
            try await check(station, model: model)
        }
    }

    private func check(_ station: CraftStation, model: AppModel) async throws {
        let cfg = model.config.crafting
        let targets = cfg.targets(at: station)
        model.phase = "Checking the crafts at \(station.menu)"
        func tell(_ name: String, _ text: String) {
            RunLog.log("craft: \(name): \(text.replacingOccurrences(of: "\n", with: " | "))")
            model.biomeAlerts.notify(.craft(name: name, text: text), model: model)
        }
        guard let route = cfg.effectiveRoute(to: station) else { return }
        guard try await go(to: station, route, model: model) else {
            if model.running { tell("\(station.menu) not checked", "Couldn't reach \(station.name) this time. Trying again at the next check.") }
            return
        }
        guard model.running else { return }

        var visit = CraftVisit(targets: targets, turnAutoOn: cfg.turnAutoOn && targets.first == cfg.targets.first, craftWhenReady: cfg.craftWhenReady)
        let t0 = Date(), limit = 120.0 + 60 * Double(targets.count)
        var told = 0
        var failure: String? = "It took too long"
        visiting: while model.running, Date().timeIntervalSince(t0) < limit {
            try Task.checkCancellation()
            try await UserActivity.yield(to: model)
            let (obs, image, boxes) = try await look(station)
            let cmd = visit.next(obs)
            if case .wait = cmd {} else { RunLog.log("craft: \(cmd)") }
            while told < visit.results.count {
                let r = visit.results[told]; told += 1
                report(r, model: model, tell: tell)
                if r.problem != nil || r.partial || r.craft == .unconfirmed {
                    RunLog.log("craft: text: \(boxes.map(\.text).filter { $0.count > 2 }.prefix(60).joined(separator: " | "))")
                    savePicture(image, "craft-unread")
                }
            }
            switch cmd {
            case .press(let k): try await InputPoster.shared.press(k, holdMs: 80); try await Task.sleep(for: .milliseconds(1000))
            case .click(let p): try await click(p); try await Task.sleep(for: .milliseconds(700))
            case .search(let p, let word):
                try await click(p)
                try await Task.sleep(for: .milliseconds(250))
                for _ in 0..<25 { try await InputPoster.shared.press(.delete, holdMs: 25) }
                try await InputPoster.shared.typeText(word)
                try await Task.sleep(for: .milliseconds(800))
            case .scroll(let p, let lines):
                try await InputPoster.shared.scroll(atNormalized: p, lines: lines)
                try? InputPoster.shared.hover(atNormalized: Self.restPoint)
                try await Task.sleep(for: .milliseconds(600))
            case .craft(let p):
                try await click(p)
                try await Task.sleep(for: .milliseconds(1200))
                // What the game answers, to look at if it isn't confirmed.
                let (_, after, texts) = try await look(station)
                RunLog.log("craft: after Craft: \(texts.map(\.text).filter { $0.count > 2 }.prefix(60).joined(separator: " | "))")
                savePicture(after, "craft-pressed")
            case .wait(let ms): try await Task.sleep(for: .milliseconds(ms))
            case .finished: failure = nil; break visiting
            case .giveUp(let why):
                failure = why
                RunLog.log("craft: text: \(boxes.map(\.text).filter { $0.count > 2 }.prefix(60).joined(separator: " | "))")
                savePicture(image, "craft-stuck")
                break visiting
            }
        }
        if let failure, model.running, told < targets.count { tell("\(station.menu) not checked", "\(failure). Trying again at the next check.") }
        try await merchants.clearLeftovers()
    }

    /// Craft here: only Add Everything and Craft, on the recipe already on screen, until stopped. Never moves
    /// the character (owner 2026-12-24). Returns why it stopped by itself.
    func craftHere(model: AppModel) async throws -> String {
        var here = CraftHere()
        var tally = CraftTally()
        var pictures = 0
        var roundStart = Date()
        var asking = false
        func say(_ more: String = "") {
            model.craftHereStatus = "Crafting here: \(here.crafted) crafted. \(more)Stop with the button or \(model.config.stopHotkey.name)."
        }
        func tell(ending: Bool = false) {
            guard let text = tally.due(at: Date().timeIntervalSince1970, ending: ending) else { return }
            RunLog.log("craft here: \(tally.name): \(text)")
            model.biomeAlerts.notify(.craft(name: tally.name, text: text), model: model)
        }
        defer { tell(ending: true) }
        while true {
            try Task.checkCancellation()
            try await UserActivity.yield(to: model)
            // The user went to another app during the wait and is idle again.
            if !RobloxWindow.isFrontmost() { RobloxWindow.activate(); try await Task.sleep(for: .milliseconds(700)) }
            let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
            let (screen, texts) = try await Task.detached(priority: .userInitiated) {
                let boxes = try TextReader.read(image)
                return (CraftReader.read(boxes, image: nil), boxes.map(\.text).filter { $0.count > 2 })
            }.value
            let before = here.crafted
            let cmd = here.next(screen)
            if here.crafted > before { tally.add(here.lastName ?? "Craft") }
            tell()
            if cmd != .askUser { asking = false; say() }
            if case .wait = cmd {} else if asking {} else { RunLog.log("craft here: \(cmd) · \(here.crafted) crafted") }
            /// What the game shows after a press, for the first two rounds.
            func after(_ what: String) async throws {
                guard pictures < 4 else { return }
                pictures += 1
                let (shown, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
                savePicture(shown, "craft-here-\(what)")
            }
            switch cmd {
            case .open(let p): try await click(p); try await Task.sleep(for: .milliseconds(800))
            case .addEverything(let p): roundStart = Date(); try await click(p); try await Task.sleep(for: .milliseconds(1000)); try await after("added")
            case .craft(let p): try await click(p); try await Task.sleep(for: .milliseconds(1200)); try await after("crafted")
            case .wait(let ms): try await Task.sleep(for: .milliseconds(ms))
            case .askUser:
                if !asking {
                    savePicture(image, "craft-here-warning")
                    model.biomeAlerts.notify(.craft(name: "answer the game", text: "Add Everything shows a warning, and Driftline won't accept it for you. Answer it in the game; tick \"Don't show this again for this item\" to be asked only once."), model: model)
                }
                asking = true
                model.craftHereStatus = "Waiting for you: answer the game's warning. Tick “Don't show this again for this item” so it only asks once. Driftline then goes on by itself."
                try await Task.sleep(for: .milliseconds(1000))
            case .nextRound:
                // Second by second: the setting can be changed meanwhile, and the last crafts told on time.
                while true {
                    let left = CraftHere.waitLeft(every: model.config.crafting.hereEverySeconds, elapsed: Date().timeIntervalSince(roundStart))
                    if left <= 0 { break }
                    if left > 2 { say("Next in \(Int(left.rounded(.up))) s. ") }
                    try await Task.sleep(for: .milliseconds(Int(min(1, left) * 1000) + 1))
                    tell()
                }
            case .stop(let why):
                RunLog.log("craft here: text: \(texts.prefix(60).joined(separator: " | "))")
                savePicture(image, "craft-here-stopped")
                return "\(why). \(here.crafted) crafted."
            }
        }
    }

    private func report(_ r: CraftResult, model: AppModel, tell: (String, String) -> Void) {
        if let p = r.problem { tell(r.target.name, p); return }
        let before = model.config.crafting.last.first { $0.name == r.target.name }?.recipe
        tell(r.target.name, CraftReport.text(r.recipe, before: before, auto: r.auto, craft: r.craft, partial: r.partial))
        // After a craft the recipe starts over: nothing to compare the next check with.
        model.config.crafting.last.removeAll { $0.name == r.target.name }
        if r.craft != .done { model.config.crafting.last.append(CraftProgress(name: r.target.name, recipe: r.recipe)) }
    }

    private func click(_ p: CGPoint) async throws {
        try InputPoster.shared.hover(atNormalized: p)
        try await Task.sleep(for: .milliseconds(120))
        try await InputPoster.shared.click(atNormalized: p)
        try? InputPoster.shared.hover(atNormalized: Self.restPoint)
    }

    enum Walk { case arrived, noCamera, interrupted, missed }

    /// Reset, Collection (camera), then the recorded route, once. Presses nothing on arrival.
    /// `camera` is how the camera is set (during a run it may rejoin the server when Collection won't open).
    func walk(to station: CraftStation, _ route: FlargRoute, camera: (() async throws -> Bool)? = nil) async throws -> Walk {
        func arrived(_ boxes: [TextBox]) -> Bool { CraftReader.observe(boxes, image: nil, at: station) == (station == .jake ? .talk : .cauldron) }
        try await merchants.clearLeftovers()
        try await merchants.respawn()
        try await Task.sleep(for: .milliseconds(3500))
        let ready = if let camera { try await camera() } else { try await merchants.resetCameraWithCollection() }
        guard ready else { return .noCamera }
        if try await RouteRecording.play(route, reader: merchants, region: Self.whole, arrived: arrived) { return .arrived }
        let interrupted = UserInputMonitor.shared.secondsSinceUser < 1.5
        for _ in 0..<6 {
            if arrived(try await merchants.readText(in: Self.whole)) { return .arrived }
            try await Task.sleep(for: .milliseconds(500))
        }
        RunLog.log("craft: \(station.name) isn't at the end of the route")
        if !interrupted, let (img, _) = try? await ScreenGrabber.grabRobloxWindowWithFrame() { savePicture(img, "\(station.rawValue)-missed") }
        return interrupted ? .interrupted : .missed
    }

    /// Three tries.
    private func go(to station: CraftStation, _ route: FlargRoute, model: AppModel) async throws -> Bool {
        for n in 1...3 {
            guard model.running else { return false }
            try await UserActivity.yield(to: model)
            model.phase = "Going to \(station.name) (try \(n))"
            RunLog.log("craft: going to \(station.name), try \(n)")
            if case .arrived = try await walk(to: station, route, camera: { [merchants] in try await merchants.setCamera(model: model) }) { return true }
        }
        return false
    }
}
