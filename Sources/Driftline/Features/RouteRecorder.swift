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
    @ObservationIgnored private var rightDown = false
    @ObservationIgnored private var pendingMove = (dx: 0.0, dy: 0.0, atMs: 0)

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
        let mask: NSEvent.EventTypeMask = [.keyDown, .keyUp, .mouseMoved, .rightMouseDown, .rightMouseUp, .rightMouseDragged]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handler) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { handler($0); return $0 }) { monitors.append(l) }
        message = "Recording… walk to the fishing spot (keys and camera are recorded), then press F2 or click Stop."
    }

    private func now() -> Int { Int(Date().timeIntervalSince(started) * 1000) }

    private func flushMove() {
        guard pendingMove.dx != 0 || pendingMove.dy != 0 else { return }
        // Split fast flicks so no single step exceeds the safety limit.
        let n = Int((max(abs(pendingMove.dx), abs(pendingMove.dy)) / RouteStep.maxMoveStep).rounded(.up)).clamped(1, 50)
        for _ in 0..<n { steps.append(.mouseMove(dx: pendingMove.dx / Double(n), dy: pendingMove.dy / Double(n), atMs: pendingMove.atMs)) }
        pendingMove = (0, 0, now())
        stepCount = steps.count
    }

    private func handle(_ e: NSEvent) {
        guard recording else { return }
        switch e.type {
        case .mouseMoved, .rightMouseDragged:
            guard RobloxWindow.isFrontmost() else { return }
            // Coalesce into ~60 steps per second.
            if pendingMove.dx == 0 && pendingMove.dy == 0 { pendingMove.atMs = now() }
            pendingMove.dx += e.deltaX; pendingMove.dy += e.deltaY
            if now() - pendingMove.atMs >= 16 { flushMove() }
            return
        case .rightMouseDown, .rightMouseUp:
            guard RobloxWindow.isFrontmost() else { return }
            flushMove()
            let isDown = e.type == .rightMouseDown
            guard isDown != rightDown else { return }
            rightDown = isDown
            steps.append(.rightButton(down: isDown, atMs: now()))
            stepCount = steps.count
            return
        default:
            break
        }
        // Only keys typed into Roblox count (never ones typed into Driftline or another app).
        guard !e.isARepeat, RobloxWindow.isFrontmost(), let key = Self.recordable[e.keyCode] else { return }
        flushMove()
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
        flushMove()
        let endMs = now()
        for k in down { steps.append(RouteStep(key: k, down: false, atMs: endMs)) }   // close anything still held
        if rightDown { steps.append(.rightButton(down: false, atMs: endMs)) }
        down = []; rightDown = false
        let route = Route(name: Self.routeName, steps: steps, durationMs: endMs).trimmingTrailingMoves()
        guard route.isValid else { message = "Nothing recorded. Try again and walk with W/A/S/D."; return false }
        do {
            try RouteStore().save(route)
            message = "Saved route (\(route.steps.count) steps, \(route.durationMs / 1000) s)."
            return true
        } catch {
            message = "Couldn't save the route: \(error.localizedDescription)"
            return false
        }
    }
}

private extension Int {
    func clamped(_ lo: Int, _ hi: Int) -> Int { Swift.min(Swift.max(self, lo), hi) }
}
