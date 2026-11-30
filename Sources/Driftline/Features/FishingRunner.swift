import CoreGraphics
import Foundation
import DriftlineCore

/// What one look at the Roblox window found.
struct ScreenLook: Sendable {
    var screen: FishingScreen
    var reel: ReelReading?
    var texts: [String]
}

/// Runs the macro: supervisor first, then navigation to the spot, then the fishing loop.
@MainActor
final class FishingRunner {
    static let shared = FishingRunner()

    /// Part of the Roblox window where the fishing panel appears (normalized to the window).
    static let panelRegion = CGRect(x: 0.2, y: 0.45, width: 0.6, height: 0.5)
    /// Where to click for "Ready!" and while reeling: middle of the panel area.
    static let reelClickPoint = CGPoint(x: 0.5, y: 0.6)

    private enum Mode { case navigating, fishing }

    func run(model: AppModel) async {
        RunLog.begin()
        defer { RunLog.log("run ended: \(model.statusMessage)"); RunLog.end() }
        guard let route = RouteStore().load(RouteRecorder.routeName) else {
            model.stop(reason: "Record the route to the fishing spot first")
            return
        }
        let policy = SupervisorPolicy(userInputPauseSeconds: model.config.userInputPauseSeconds, watchdogSeconds: 150)
        var budget = ResetBudget(model.config.resetBudget)
        var nav = Navigator()
        var fishing = FishingLoop(bitePoint: Self.reelClickPoint)
        var mode = Mode.navigating
        var routeEnded = Date()
        var lastProgress = Date()
        var lastScreen: FishingScreen?
        let started = Date()

        do {
            while model.running {
                try Task.checkCancellation()

                // 1. The supervisor always decides first.
                let decision = policy.decide(SupervisorInput(
                    robloxRunning: RobloxWindow.runningApp() != nil,
                    robloxFrontmost: RobloxWindow.isFrontmost(),
                    secondsSinceUserInput: UserActivity.secondsSinceUserInput(),
                    secondsSinceProgress: Date().timeIntervalSince(lastProgress)))
                if decision != .proceed { RunLog.log("supervisor: \(decision)") }
                switch decision {
                case .stop(let reason):
                    model.stop(reason: reason); return
                case .pauseForUser:
                    InputPoster.shared.releaseAll()
                    model.phase = "Paused: you're using the Mac (stays paused until you stop for \(Int(policy.userInputPauseSeconds)) s)"
                    try await Task.sleep(for: .seconds(1)); continue
                case .refocusRoblox:
                    model.phase = "Bringing Roblox back to the front"
                    RobloxWindow.activate()
                    try await Task.sleep(for: .milliseconds(700)); continue
                case .recover:
                    mode = .navigating; nav = Navigator(); lastProgress = Date(); continue
                case .proceed:
                    break
                }

                // 2. Look.
                let obs = try await observe(withText: true)
                if obs.screen != lastScreen {
                    lastScreen = obs.screen; lastProgress = Date()
                    RunLog.log("screen: \(obs.screen)  reel: \(obs.reel.map { String(format: "marker %.2f zone %.2f-%.2f", $0.marker, $0.zoneStart, $0.zoneEnd) } ?? "none")  text: \(obs.texts.prefix(8).joined(separator: " | "))")
                }
                model.lastScreen = describe(obs.screen)

                // 3. Act.
                switch mode {
                case .navigating:
                    var probe = budget
                    let elapsed = Int(Date().timeIntervalSince(routeEnded) * 1000)
                    let navCmd = nav.next(observed: obs.screen, elapsedMs: elapsed, budgetOK: probe.request())
                    if navCmd != .wait(300) { RunLog.log("nav: \(navCmd)") }
                    switch navCmd {
                    case .reset:
                        model.phase = "Resetting to spawn"
                        _ = budget.request()
                        try await InputPoster.shared.runReset()
                    case .wait(let ms):
                        try await Task.sleep(for: .milliseconds(ms))
                    case .playRoute:
                        model.phase = "Walking to the fishing spot"
                        try await play(route)
                        routeEnded = Date()
                        model.phase = "Checking we arrived"
                    case .done:
                        model.phase = "At the fishing spot"
                        mode = .fishing; fishing = FishingLoop(bitePoint: Self.reelClickPoint); lastProgress = Date()
                    case .giveUp(let reason):
                        model.stop(reason: reason); return
                    }

                case .fishing:
                    let now = Int(Date().timeIntervalSince(started) * 1000)
                    let fishCmd = fishing.next(obs.screen, nowMs: now)
                    if fishCmd != .wait(300) { RunLog.log("fishing: \(fishCmd)") }
                    switch fishCmd {
                    case .click(let p):
                        model.phase = "Casting / hooking"
                        try await InputPoster.shared.click(atNormalized: p)
                        try await Task.sleep(for: .milliseconds(300))
                    case .startReeling:
                        model.phase = "Reeling"
                        try await reel(model: model)
                        lastProgress = Date()
                    case .wait(let ms):
                        if case .waiting = obs.screen { model.phase = "Waiting for a bite" }
                        try await Task.sleep(for: .milliseconds(ms))
                    case .caught(let item):
                        model.catches += 1
                        model.lastCatch = item
                        model.phase = "Caught \(item)"
                        lastProgress = Date()
                        try await Task.sleep(for: .milliseconds(800))
                    case .needNavigation:
                        model.phase = "Lost the fishing panel: going back"
                        mode = .navigating; nav = Navigator()
                    case .recover(let why):
                        model.phase = "\(why): starting over"
                        mode = .navigating; nav = Navigator()
                    }
                }
            }
        } catch {
            InputPoster.shared.releaseAll()
            RunLog.log("error: \(error)")
            if model.running, !(error is CancellationError) { model.stop(reason: "Stopped: \(error)") }
        }
    }

    // MARK: Looking

    func observe(withText: Bool) async throws -> ScreenLook {
        let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
        let region = Self.panelRegion
        return try await Task.detached(priority: .userInitiated) {
            let crop = image.cropping(to: CGRect(x: region.minX * Double(image.width), y: region.minY * Double(image.height),
                                                 width: region.width * Double(image.width), height: region.height * Double(image.height))) ?? image
            let reel = ReelBarDetector.read(RGBAImage(cgImage: crop))
            var boxes: [TextBox] = []
            if withText {
                boxes = try TextReader.read(crop).map { b in
                    // Back to window coordinates so clicks land in the right place.
                    TextBox(text: b.text, rect: CGRect(x: region.minX + b.rect.minX * region.width,
                                                       y: region.minY + b.rect.minY * region.height,
                                                       width: b.rect.width * region.width, height: b.rect.height * region.height))
                }
            }
            return ScreenLook(screen: FishingScreenClassifier.classify(texts: boxes, reel: reel), reel: reel, texts: boxes.map(\.text))
        }.value
    }

    private func describe(_ s: FishingScreen) -> String {
        switch s {
        case .castPrompt: "Fishing panel (Fish button)"
        case .waiting: "Waiting for a bite"
        case .bite: "Bite! (Ready)"
        case .reeling: "Reel minigame"
        case .result(let item): "Result: \(item)"
        case .unknown: "Not a fishing screen"
        }
    }

    // MARK: Acting

    private func play(_ route: Route) async throws {
        let t0 = Date()
        defer { InputPoster.shared.releaseAll() }
        for step in route.steps {
            let wait = Double(step.atMs) / 1000 - Date().timeIntervalSince(t0)
            if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
            switch step.kind {
            case .key:
                guard let k = step.key else { continue }
                if step.down { try InputPoster.shared.down(k) } else { InputPoster.shared.up(k) }
            case .rightButton:
                if step.down { try InputPoster.shared.cameraRightDown() } else { InputPoster.shared.cameraRightUp() }
            case .mouseMove:
                try InputPoster.shared.cameraMove(dx: step.dx, dy: step.dy)
            }
        }
    }

    /// Fast loop while the reel bar is visible: bar reading only (no text), act every frame.
    private func reel(model: AppModel) async throws {
        var controller = ReelController(model.config.reelTuning)
        var lastSeen = Date()
        let t0 = Date()
        var frames = 0, inZone = 0
        defer {
            InputPoster.shared.mouseUp()
            RunLog.log(String(format: "reel finished: %d frames, %.0f%% in zone, %.0f fps", frames, Double(inZone) * 100 / Double(max(frames, 1)), Double(frames) / max(Date().timeIntervalSince(t0), 0.001)))
        }
        while model.running {
            try Task.checkCancellation()
            let obs = try await observe(withText: false)
            frames += 1
            let t = Date().timeIntervalSince(t0)
            guard let r = obs.reel else {
                if Date().timeIntervalSince(lastSeen) > 1.0 { break }
                continue
            }
            lastSeen = Date()
            if r.markerInZone { inZone += 1 }
            model.debugLine = String(format: "marker %.2f · zone %.2f–%.2f · %@ · %.0f fps",
                                     r.marker, r.zoneStart, r.zoneEnd, r.markerInZone ? "IN" : "out", Double(frames) / max(t, 0.001))
            switch controller.decide(r, at: t) {
            case .press: try InputPoster.shared.mouseDown(atNormalized: Self.reelClickPoint)
            case .release: InputPoster.shared.mouseUp()
            case .none: break
            }
        }
    }
}
