import AppKit
import DriftlineCore

/// Records the owner's walk from spawn to the fishing spot as a Route.
/// Flow: arm → reset the character → record W/A/S/D/Space downs and ups → stop (button or F2).
@MainActor
@Observable
final class RouteRecorder {
    private(set) var recording = false
    private(set) var stepCount = 0
    private(set) var message: String?

    @ObservationIgnored private var steps: [RouteStep] = []
    @ObservationIgnored private var started = Date()
    @ObservationIgnored private var monitors: [Any] = []
    @ObservationIgnored private var down = Set<GameKey>()

    static let routeName = "fishing-spot"
    private static let recordable: [UInt16: GameKey] = [13: .w, 0: .a, 1: .s, 2: .d, 49: .space]

    func begin() async {
        guard !recording else { return }
        message = nil
        RobloxWindow.activate()
        try? await Task.sleep(for: .milliseconds(400))
        // Start from a known place: reset, then wait for the respawn.
        InputPoster.shared.arm()
        do { try await InputPoster.shared.runReset() } catch {
            InputPoster.shared.disarm()
            message = "Couldn't reset: \(error)"
            return
        }
        InputPoster.shared.disarm()
        try? await Task.sleep(for: .milliseconds(3500))

        steps = []; down = []; stepCount = 0
        started = Date(); recording = true
        let handler: (NSEvent) -> Void = { [weak self] e in
            MainActor.assumeIsolated { self?.handle(e) }
        }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .keyUp], handler: handler) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp], handler: { handler($0); return $0 }) { monitors.append(l) }
        message = "Recording… walk to the fishing spot, then press F2 or click Stop."
    }

    private func handle(_ e: NSEvent) {
        guard recording, !e.isARepeat, let key = Self.recordable[e.keyCode] else { return }
        let isDown = e.type == .keyDown
        if isDown == down.contains(key) { return }
        if isDown { down.insert(key) } else { down.remove(key) }
        steps.append(RouteStep(key: key, down: isDown, atMs: Int(Date().timeIntervalSince(started) * 1000)))
        stepCount = steps.count
    }

    /// Stops recording and saves the route. Returns false if nothing usable was recorded.
    @discardableResult
    func end() -> Bool {
        guard recording else { return false }
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        recording = false
        let endMs = Int(Date().timeIntervalSince(started) * 1000)
        for k in down { steps.append(RouteStep(key: k, down: false, atMs: endMs)) }   // close anything still held
        down = []
        let route = Route(name: Self.routeName, steps: steps, durationMs: endMs)
        guard route.isValid else { message = "Nothing recorded. Try again and walk with W/A/S/D."; return false }
        do {
            try RouteStore().save(route)
            message = "Saved route (\(steps.count) key presses, \(endMs / 1000) s)."
            return true
        } catch {
            message = "Couldn't save the route: \(error.localizedDescription)"
            return false
        }
    }
}
