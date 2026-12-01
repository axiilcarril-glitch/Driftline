import AppKit
import CoreGraphics
import DriftlineCore

/// Records the owner's way from the spawn to Captain Flarg: reset + Respawn, then the movement keys
/// they press, until "Captain Flarg · Talk" shows (owner, 2026-12-01). Replayed by sale trips.
@MainActor
final class RouteRecording {
    static let shared = RouteRecording()
    private var task: Task<Void, Never>?
    private var current: UUID?
    private var monitor: Any?
    private var recorder = RouteRecorder()
    private var started = Date()
    var isActive: Bool { task != nil }

    func start(model: AppModel) {
        guard task == nil else { return }
        guard !model.running else { model.routeStatus = "Stop fishing first, then record the route."; return }
        guard model.robloxRunning else { model.routeStatus = "Open Roblox first."; return }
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
        model.routeStatus = "Recording cancelled: nothing saved."
    }

    private func run(model: AppModel) async {
        let runner = MerchantRunner()
        RunLog.begin()
        RunLog.log("route recording started")
        defer { RunLog.log("route recording ended: \(model.routeStatus ?? "-")"); RunLog.end() }
        do {
            model.routeStatus = "Resetting your character…"
            RobloxWindow.activate()
            try await Task.sleep(for: .milliseconds(800))
            InputPoster.shared.arm()
            try await runner.respawn()
            try await Task.sleep(for: .milliseconds(3500))
            model.routeStatus = "Turning the camera to the red portal…"
            let aligned = try await Self.alignToPortal()
            InputPoster.shared.disarm()
            guard aligned else {
                model.routeStatus = "The red portal wasn't found from the spawn: nothing recorded. Try again."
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
            model.routeStatus = "Recording — walk to Captain Flarg with W A S D, Space and the ← → arrows (mouse turns aren't recorded). It stops by itself when “Talk” appears."
            while Date().timeIntervalSince(started) < 180 {
                try Task.checkCancellation()
                try await Task.sleep(for: .milliseconds(400))
                if case .talk = SaleScreenReader.read(try await runner.readText(in: CGRect(x: 0, y: 0, width: 1, height: 1))) {
                    let route = recorder.finish(atMs: Int(Date().timeIntervalSince(started) * 1000))
                    endMonitor()
                    guard route.presses > 0 else {
                        model.routeStatus = "Captain Flarg reached, but no key was seen. Allow Driftline in System Settings → Privacy & Security → Input Monitoring, then record again."
                        return
                    }
                    model.config.fishSale.route = route
                    RunLog.log("route recorded: \(route.presses) presses, \(route.durationMs) ms")
                    model.routeStatus = "Route saved: \(String(format: "%.1f", Double(route.durationMs) / 1000)) s, \(route.presses) key presses."
                    return
                }
            }
            endMonitor()
            model.routeStatus = "Captain Flarg wasn't reached within 3 minutes: nothing saved."
        } catch is CancellationError {
            endMonitor()
        } catch {
            endMonitor()
            InputPoster.shared.disarm()
            model.routeStatus = "Recording failed: \(error)"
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

    /// Replays a recorded route (sale trips). A watcher reads the screen meanwhile and the replay stops
    /// as soon as "Captain Flarg · Talk" shows (a faster walker arrives early). Every key is released
    /// at the end, whatever happens. Returns true if Talk was seen.
    static func play(_ route: FlargRoute, reader: MerchantRunner) async throws -> Bool {
        final class Flag { var talk = false }
        let flag = Flag()
        let watcher = Task { @MainActor in
            while !Task.isCancelled && !flag.talk {
                if let boxes = try? await reader.readText(in: CGRect(x: 0, y: 0, width: 1, height: 1)),
                   case .talk = SaleScreenReader.read(boxes) { flag.talk = true }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        let t0 = Date()
        defer { watcher.cancel(); InputPoster.shared.releaseAll() }
        for step in route.steps {
            while true {
                if flag.talk { RunLog.log("route: Talk seen, stopping early"); return true }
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
