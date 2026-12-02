import AppKit
import CoreGraphics
import DriftlineCore

/// Records the owner's way from the spawn to Captain Flarg: reset + Respawn, then the movement keys
/// they press, until "Captain Flarg · Talk" shows (owner, 2026-12-01). Replayed by sale trips.
/// Which route is being recorded: to Captain Flarg (from the red portal) or to the fishing spot
/// (from the "MOST ROLLED" leaderboard, owner 2026-12-02 22:55).
enum RouteTarget { case flarg, fishingSpot }

@MainActor
final class RouteRecording {
    static let shared = RouteRecording()
    private var task: Task<Void, Never>?
    private var current: UUID?
    private var monitor: Any?
    private var recorder = RouteRecorder()
    private var started = Date()
    private var target = RouteTarget.flarg
    var isActive: Bool { task != nil }

    private func say(_ text: String, _ model: AppModel) {
        if target == .flarg { model.routeStatus = text } else { model.spotRouteStatus = text }
    }

    func start(model: AppModel, target: RouteTarget = .flarg) {
        guard task == nil else { return }
        self.target = target
        guard !model.running else { say("Stop fishing first, then record the route.", model); return }
        guard model.robloxRunning else { say("Open Roblox first.", model); return }
        model.routeRecording = true
        let id = UUID()
        current = id
        // Only this recording's own end clears the state (a cancelled one must not wipe a newer one).
        task = Task { await run(model: model); if current == id { task = nil; model.routeRecording = false } }
    }

    /// Stop button: discard what was recorded.
    func cancel(model: AppModel) {
        current = nil
        task?.cancel()
        task = nil
        model.routeRecording = false
        endMonitor()
        InputPoster.shared.disarm()
        say("Recording cancelled: nothing saved.", model)
    }

    private func run(model: AppModel) async {
        let runner = MerchantRunner()
        RunLog.begin()
        let toSpot = target == .fishingSpot
        RunLog.log("route recording started (\(toSpot ? "fishing spot" : "Captain Flarg"))")
        defer { RunLog.log("route recording ended: \((toSpot ? model.spotRouteStatus : model.routeStatus) ?? "-")"); RunLog.end() }
        do {
            say("Resetting your character…", model)
            RobloxWindow.activate()
            try await Task.sleep(for: .milliseconds(800))
            InputPoster.shared.arm()
            try await runner.respawn()
            try await Task.sleep(for: .milliseconds(3500))
            say(toSpot ? "Turning the camera to the MOST ROLLED board…" : "Turning the camera to the red portal…", model)
            let aligned = toSpot ? try await Self.alignToLeaderboard() : try await Self.alignToPortal()
            InputPoster.shared.disarm()
            guard aligned else {
                say(toSpot ? "The MOST ROLLED board wasn't found from the spawn: nothing recorded. Try again."
                           : "The red portal wasn't found from the spawn: nothing recorded. Try again.", model)
                return
            }

            recorder = RouteRecorder()
            started = Date()
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .keyUp]) { e in
                MainActor.assumeIsolated {
                    let ms = Int(Date().timeIntervalSince(RouteRecording.shared.started) * 1000)
                    RouteRecording.shared.recorder.key(code: e.keyCode, down: e.type == .keyDown, isRepeat: e.isARepeat, atMs: ms)
                }
            }
            say(toSpot ? "Recording — walk to the fishing spot with W A S D, Space and the ← → arrows (mouse turns aren't recorded). It stops by itself when the Fishing panel appears."
                       : "Recording — walk to Captain Flarg with W A S D, Space and the ← → arrows (mouse turns aren't recorded). It stops by itself when “Talk” appears.", model)
            let place = toSpot ? "The fishing spot" : "Captain Flarg"
            while Date().timeIntervalSince(started) < 180 {
                try Task.checkCancellation()
                try await Task.sleep(for: .milliseconds(400))
                let arrived = toSpot
                    ? Self.atFishingSpot(try await runner.readText(in: FishingRunner.textRegion))
                    : { if case .talk = SaleScreenReader.read($0) { true } else { false } }(try await runner.readText(in: CGRect(x: 0, y: 0, width: 1, height: 1)))
                if arrived {
                    let route = recorder.finish(atMs: Int(Date().timeIntervalSince(started) * 1000))
                    endMonitor()
                    guard route.presses > 0 else {
                        say("\(place) reached, but no key was seen. Allow Driftline in System Settings → Privacy & Security → Input Monitoring, then record again.", model)
                        return
                    }
                    if toSpot { model.config.merchants.spotRoute = route } else { model.config.fishSale.route = route }
                    RunLog.log("route recorded: \(route.presses) presses, \(route.durationMs) ms")
                    say("Route saved: \(String(format: "%.1f", Double(route.durationMs) / 1000)) s, \(route.presses) key presses.", model)
                    return
                }
            }
            endMonitor()
            say("\(place) wasn't reached within 3 minutes: nothing saved.", model)
        } catch is CancellationError {
            endMonitor()
        } catch {
            endMonitor()
            InputPoster.shared.disarm()
            say("Recording failed: \(error)", model)
        }
    }

    private func endMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// Turns the camera with ← → until the red portal near the spawn is centred. Returns false if it
    /// never got centred (the route is then replayed as is).
    static func alignToPortal() async throws -> Bool {
        var aimer = CameraAimer()
        for _ in 0..<45 {
            try Task.checkCancellation()
            let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
            let x = await Task.detached(priority: .userInitiated) { PortalFinder.find(RGBAImage(cgImage: image)) }.value
            switch aimer.next(portalX: x) {
            case .done(let centred):
                RunLog.log("camera: \(centred ? "portal centred" : "portal not centred") at \(x.map { String(format: "%.3f", $0) } ?? "—")")
                return centred
            case .turn(let key, let ms):
                RunLog.log("camera: portal at \(x.map { String(format: "%.3f", $0) } ?? "not in view") → \(key) \(ms) ms")
                try await InputPoster.shared.press(key, holdMs: ms)
                try await Task.sleep(for: .milliseconds(350))     // let the camera settle before looking again
            }
        }
        RunLog.log("camera: portal not centred after 45 steps")
        return false
    }

    /// The Fishing panel (Fish button, or waiting for a bite), read from text alone.
    static func atFishingSpot(_ boxes: [TextBox]) -> Bool {
        FishingScreenClassifier.classify(texts: boxes, reel: nil).isFishingPanel
    }

    /// Turns the camera with ← → until the "MOST ROLLED" board's title is on its spot. Found by its
    /// text, so a biome's colours don't matter; the aimer gives up by itself if it's never read
    /// (about 30 looks), and the loop has a hard cap too, so this never gets stuck (owner 22:55).
    static func alignToLeaderboard() async throws -> Bool {
        var aimer = CameraAimer(target: LeaderboardFinder.target, tolerance: LeaderboardFinder.tolerance)
        let reader = MerchantRunner()
        for _ in 0..<45 {
            try Task.checkCancellation()
            let x = LeaderboardFinder.find(try await reader.readText(in: LeaderboardFinder.region))
            switch aimer.next(portalX: x) {
            case .done(let centred):
                RunLog.log("camera: \(centred ? "board on its spot" : "board not on its spot") at \(x.map { String(format: "%.3f", $0) } ?? "—")")
                return centred
            case .turn(let key, let ms):
                RunLog.log("camera: board at \(x.map { String(format: "%.3f", $0) } ?? "not in view") → \(key) \(ms) ms")
                try await InputPoster.shared.press(key, holdMs: ms)
                try await Task.sleep(for: .milliseconds(350))
            }
        }
        RunLog.log("camera: board not on its spot after 45 steps")
        return false
    }

    /// Replays a recorded route (sale trips). A watcher reads the screen meanwhile and the replay stops
    /// as soon as "Captain Flarg · Talk" shows (a faster walker arrives early). Every key is released
    /// at the end, whatever happens. Returns true if Talk was seen.
    static func play(_ route: FlargRoute, reader: MerchantRunner) async throws -> Bool {
        try await play(route, reader: reader, region: CGRect(x: 0, y: 0, width: 1, height: 1)) {
            if case .talk = SaleScreenReader.read($0) { true } else { false }
        }
    }

    /// The same for any destination: stops early as soon as `arrived` says so from the text in `region`.
    static func play(_ route: FlargRoute, reader: MerchantRunner, region: CGRect,
                     arrived: @escaping @MainActor ([TextBox]) -> Bool) async throws -> Bool {
        final class Flag { var talk = false }
        let flag = Flag()
        let watcher = Task { @MainActor in
            while !Task.isCancelled && !flag.talk {
                if let boxes = try? await reader.readText(in: region), arrived(boxes) { flag.talk = true }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        let t0 = Date()
        defer { watcher.cancel(); InputPoster.shared.releaseAll() }
        for step in route.steps {
            while true {
                if flag.talk { RunLog.log("route: arrived, stopping early"); return true }
                let wait = Double(step.atMs) / 1000 - Date().timeIntervalSince(t0)
                if wait <= 0 { break }
                try await Task.sleep(for: .milliseconds(Int(min(0.05, wait) * 1000) + 1))
            }
            try Task.checkCancellation()
            // The user took over: let go and stop the replay (its timing is lost); the trip carries on.
            if UserInputMonitor.shared.secondsSinceUser < 1 { RunLog.log("route: user input, replay stopped"); return false }
            guard RouteRecorder.allowed.contains(step.key) else { continue }   // review: only movement keys
            if step.down { try InputPoster.shared.down(step.key) } else { InputPoster.shared.up(step.key) }
        }
        return flag.talk
    }
}
