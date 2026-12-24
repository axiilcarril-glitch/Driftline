import AppKit
import CoreGraphics
import DriftlineCore

/// Records the owner's way from the spawn to Captain Flarg: reset + Respawn, then the movement keys
/// they press, until "Captain Flarg · Talk" shows (owner, 2026-12-01). Replayed by sale trips.
/// Which route is being recorded: to Captain Flarg or to the fishing spot,
/// each started after Collection sets the camera (owner 2026-12-03).
enum RouteTarget {
    case flarg, fishingSpot
    /// Jake's Workshop (owner 2026-12-15).
    case jake
    /// The potion cauldron beside Stella (owner 2026-12-16).
    case cauldron
    var place: String { switch self { case .flarg: "Captain Flarg"; case .fishingSpot: "The fishing spot"; case .jake: "Jake"; case .cauldron: "The potion cauldron" } }
    var ends: String { switch self { case .flarg: "“Talk” appears"; case .fishingSpot: "the Fishing panel appears"; case .jake: "Jake's “Talk” appears"; case .cauldron: "the cauldron's “Craft Potion” appears (Stella's “Talk” doesn't count)" } }
}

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
        switch target {
        case .flarg: model.routeStatus = text
        case .fishingSpot: model.spotRouteStatus = text
        case .jake: model.jakeRouteStatus = text
        case .cauldron: model.cauldronRouteStatus = text
        }
    }

    func start(model: AppModel, target: RouteTarget = .flarg) {
        guard task == nil else { return }
        self.target = target
        guard !model.running, !model.potionTest, !model.craftingHere else { say("Stop the macro first, then record the route.", model); return }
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
        InputPoster.shared.releaseAll()
        say(model.routeTesting ? "Test stopped." : "Recording cancelled: nothing saved.", model)
        model.routeTesting = false
    }

    /// Test route button (owner 2026-12-16): replay the way once, right now, and say whether it arrives.
    /// Nothing is pressed there.
    func test(_ station: CraftStation, model: AppModel) {
        guard task == nil else { return }
        target = station == .jake ? .jake : .cauldron
        guard !model.running, !model.potionTest, !model.craftingHere else { say("Stop the macro first, then test the route.", model); return }
        guard model.robloxRunning else { say("Open Roblox first.", model); return }
        guard let route = model.config.crafting.effectiveRoute(to: station) else { return }
        model.routeRecording = true
        model.routeTesting = true
        let id = UUID()
        current = id
        task = Task {
            RunLog.begin()
            RunLog.log("route test started (\(station.name))")
            say("Testing the route: don't touch the keyboard or mouse.", model)
            var result = "Test stopped."
            do {
                RobloxWindow.activate()
                try await Task.sleep(for: .milliseconds(800))
                UserInputMonitor.shared.start()
                InputPoster.shared.arm()
                result = switch try await CraftRunner(merchants: MerchantRunner()).walk(to: station, route) {
                case .arrived: "It works: the route reached \(station.name)."
                case .noCamera: "Collection didn't open, so the route wasn't played. Try again."
                case .interrupted: "Stopped: you clicked or typed during the test. Try again without touching anything."
                case .missed: "The route was played, but \(station.name) wasn't there at the end. Test again, or record it again."
                }
            } catch is CancellationError {} catch { result = "The test failed: \(error)" }
            RunLog.log("route test ended: \(result)")
            RunLog.end()
            // A test stopped with the button already said so, and a newer task may be running.
            guard current == id else { return }
            InputPoster.shared.disarm()
            InputPoster.shared.releaseAll()
            say(result, model)
            task = nil
            model.routeRecording = false
            model.routeTesting = false
        }
    }

    private func run(model: AppModel) async {
        let runner = MerchantRunner()
        RunLog.begin()
        let target = target
        RunLog.log("route recording started (\(target.place))")
        defer {
            let status = switch target { case .flarg: model.routeStatus; case .fishingSpot: model.spotRouteStatus; case .jake: model.jakeRouteStatus; case .cauldron: model.cauldronRouteStatus }
            RunLog.log("route recording ended: \(status ?? "-")"); RunLog.end()
        }
        do {
            say("Resetting your character…", model)
            RobloxWindow.activate()
            try await Task.sleep(for: .milliseconds(800))
            InputPoster.shared.arm()
            try await runner.respawn()
            try await Task.sleep(for: .milliseconds(3500))
            // Collection opened and closed: the camera always ends up the same way (owner 2026-12-03).
            say("Setting the camera (Collection)…", model)
            // Listening starts with the click on [Exit]: the next second, spent checking that Collection
            // closed, used to lose the first camera turn (owner 2026-12-16).
            let aligned = try await runner.resetCameraWithCollection { self.listen() }
            InputPoster.shared.disarm()
            guard aligned else {
                endMonitor()
                say("Collection didn't open: nothing recorded. Try again.", model)
                return
            }

            if monitor == nil { listen() }
            let readyMs = Int(Date().timeIntervalSince(started) * 1000)
            let place = target.place
            say("Recording — walk to \(target == .fishingSpot ? "the fishing spot" : target == .cauldron ? "the potion cauldron" : place) with W A S D (Z Q S D on a French keyboard) or ↑ ↓, Space, and ← → to turn (mouse turns aren't recorded). It stops by itself when \(target.ends).", model)
            let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
            while Date().timeIntervalSince(started) < 180 {
                try Task.checkCancellation()
                try await Task.sleep(for: .milliseconds(400))
                let boxes = try await runner.readText(in: target == .fishingSpot ? FishingRunner.textRegion : whole)
                let arrived = switch target {
                case .fishingSpot: Self.atFishingSpot(boxes)
                case .flarg: SaleScreenReader.read(boxes) == .talk
                case .jake: CraftReader.observe(boxes, image: nil) == .talk
                case .cauldron: CraftReader.observe(boxes, image: nil, at: .cauldron) == .cauldron
                }
                if arrived {
                    let route = recorder.finish(atMs: Int(Date().timeIntervalSince(started) * 1000), readyMs: readyMs)
                    endMonitor()
                    guard route.presses > 0 else {
                        say("\(place) reached, but no key was seen. Allow Driftline in System Settings → Privacy & Security → Input Monitoring, then record again.", model)
                        return
                    }
                    switch target {
                    case .flarg: model.config.fishSale.route = route
                    case .fishingSpot: model.config.merchants.spotRoute = route
                    case .jake: model.config.crafting.route = route
                    case .cauldron: model.config.crafting.cauldronRoute = route
                    }
                    RunLog.log("route recorded: \(route.presses) presses, \(route.turns) camera turns, \(route.durationMs) ms (ready after \(readyMs) ms)")
                    say("Route saved: \(String(format: "%.1f", Double(route.durationMs) / 1000)) s, \(route.presses) key presses, \(route.turns) of them camera turns (← →).", model)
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

    /// Starts (or restarts) the recording from now.
    private func listen() {
        endMonitor()
        recorder = RouteRecorder()
        started = Date()
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .keyUp]) { e in
            MainActor.assumeIsolated {
                let ms = Int(Date().timeIntervalSince(RouteRecording.shared.started) * 1000)
                RouteRecording.shared.recorder.key(code: e.keyCode, down: e.type == .keyDown, isRepeat: e.isARepeat, atMs: ms)
            }
        }
    }

    private func endMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// The Fishing panel (Fish button, or waiting for a bite), read from text alone.
    static func atFishingSpot(_ boxes: [TextBox]) -> Bool {
        FishingScreenClassifier.classify(texts: boxes, reel: nil).isFishingPanel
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
