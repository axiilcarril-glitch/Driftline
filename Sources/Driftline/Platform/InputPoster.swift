import AppKit
import CoreGraphics
import DriftlineCore

/// Time of the last synthetic event, readable from any thread (used to ignore our own input).
final class SyntheticInputClock: @unchecked Sendable {
    static let shared = SyntheticInputClock()
    private let lock = NSLock()
    private var last = Date.distantPast
    private var recent: [Date] = []
    func mark() {
        lock.withLock {
            last = Date()
            recent.append(last)
            if recent.count > 64 { recent.removeFirst(recent.count - 64) }
        }
    }
    var lastEventAt: Date { lock.withLock { last } }
    /// Seconds since each of the last synthetic events.
    var recentAges: [Double] { lock.withLock { recent.map { Date().timeIntervalSince($0) } } }
}

enum InputError: Error, CustomStringConvertible {
    case robloxNotFrontmost, rejectedBySanitizer(UInt16), disarmed, modifierHeld, outsideWindow
    var description: String {
        switch self {
        case .robloxNotFrontmost: "Roblox not frontmost"
        case .rejectedBySanitizer(let k): "Key \(k) rejected by safety filter"
        case .disarmed: "Macro is stopped"
        case .modifierHeld: "A modifier key is held down"
        case .outsideWindow: "Click point outside the Roblox window"
        }
    }
}

/// Every synthetic key goes through here: sanitized, flag-free, only into a frontmost Roblox.
@MainActor
final class InputPoster {
    static let shared = InputPoster()
    private var held = HeldKeys()
    private var gate = InputGate()

    /// Only an armed poster may press keys. Disarming takes effect before the next key-down.
    func arm() { gate.arm() }
    func disarm() { gate.disarm() }
    private let source = CGEventSource(stateID: .hidSystemState)
    private var signalSources: [DispatchSourceSignal] = []

    private init() {
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { InputPoster.shared.releaseAll() }
        }
        for sig in [SIGINT, SIGTERM] {
            signal(sig, SIG_IGN)
            let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            s.setEventHandler {
                MainActor.assumeIsolated { InputPoster.shared.releaseAll() }
                exit(0)
            }
            s.resume()
            signalSources.append(s)
        }
    }

    func down(_ k: GameKey) throws {
        guard gate.mayPress else { throw InputError.disarmed }
        try Task.checkCancellation()
        try post(KeySanitizer.event(k, down: true))
        held.pressed(k)
    }

    func up(_ k: GameKey) {
        try? post(KeySanitizer.event(k, down: false), requireFront: false)
        held.released(k)
    }

    func press(_ k: GameKey, holdMs: Int) async throws {
        try down(k)
        defer { up(k) }
        try await Task.sleep(for: .milliseconds(holdMs))
    }

    /// Releases every held key. Key-ups are always allowed, even if Roblox lost focus.
    func releaseAll() {
        for spec in held.releaseAll() { try? post(spec, requireFront: false) }
        mouseUp()
        cameraRightUp()
    }

    // MARK: Camera (right button + relative mouse movement), used only by route playback

    private var rightHeld = false

    private func cursor() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }

    func cameraRightDown() throws {
        try checkMayPress()
        // Start from the middle of the Roblox window so the drag happens inside it.
        let pt = try screenPoint(CGPoint(x: 0.5, y: 0.5))
        postMouse(.mouseMoved, at: pt)
        postCamera(.rightMouseDown, at: pt, dx: 0, dy: 0)
        rightHeld = true
    }

    func cameraRightUp() {
        guard rightHeld else { return }
        postCamera(.rightMouseUp, at: cursor(), dx: 0, dy: 0)
        rightHeld = false
    }

    func cameraMove(dx: Double, dy: Double) throws {
        try checkMayPress()
        guard abs(dx) <= RouteStep.maxMoveStep, abs(dy) <= RouteStep.maxMoveStep else { return }
        var pt = cursor()
        if let f = RobloxWindow.frame() {   // keep the pointer inside the window
            pt.x = min(max(pt.x + dx, f.minX + 4), f.maxX - 4)
            pt.y = min(max(pt.y + dy, f.minY + 4), f.maxY - 4)
        }
        postCamera(rightHeld ? .rightMouseDragged : .mouseMoved, at: pt, dx: dx, dy: dy)
    }

    private func postCamera(_ type: CGEventType, at pt: CGPoint, dx: Double, dy: Double) {
        guard let ev = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: pt, mouseButton: .right) else { return }
        ev.flags = []
        ev.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx.rounded()))
        ev.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy.rounded()))
        SyntheticInputClock.shared.mark()
        ev.post(tap: .cghidEventTap)
    }

    // MARK: Mouse (left button only, only inside the Roblox window)

    private var mouseHeldAt: CGPoint?

    private func screenPoint(_ p: CGPoint) throws -> CGPoint {
        guard let frame = RobloxWindow.frame(), let pt = ClickTarget.screenPoint(normalized: p, inWindow: frame) else {
            throw InputError.outsideWindow
        }
        return pt
    }

    private func checkMayPress() throws {
        guard gate.mayPress else { throw InputError.disarmed }
        try Task.checkCancellation()
        guard RobloxWindow.isFrontmost() else { throw InputError.robloxNotFrontmost }
        guard KeySanitizer.mayPostKeyDown(physicalFlags: CGEventSource.flagsState(.hidSystemState).rawValue) else {
            throw InputError.modifierHeld
        }
    }

    private func postMouse(_ type: CGEventType, at pt: CGPoint) {
        guard let ev = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: pt, mouseButton: .left) else { return }
        ev.flags = []
        SyntheticInputClock.shared.mark()
        ev.post(tap: .cghidEventTap)
    }

    func mouseDown(atNormalized p: CGPoint) throws {
        try checkMayPress()
        let pt = try screenPoint(p)
        postMouse(.mouseMoved, at: pt)
        postMouse(.leftMouseDown, at: pt)
        mouseHeldAt = pt
    }

    func mouseUp() {
        guard let pt = mouseHeldAt else { return }
        postMouse(.leftMouseUp, at: pt)
        mouseHeldAt = nil
    }

    /// Move the pointer over a point of the Roblox window (e.g. to unfold the chat). No click.
    func hover(atNormalized p: CGPoint) throws {
        try checkMayPress()
        postMouse(.mouseMoved, at: try screenPoint(p))
    }

    func click(atNormalized p: CGPoint, holdMs: Int = 40) async throws {
        try mouseDown(atNormalized: p)
        defer { mouseUp() }
        try await Task.sleep(for: .milliseconds(holdMs))
    }

    func runReset() async throws {
        for step in ResetSequence.steps {
            try await press(step.key, holdMs: step.holdMs)
            try await Task.sleep(for: .milliseconds(step.gapMs))
        }
    }

    private func post(_ spec: KeyEventSpec, requireFront: Bool = true) throws {
        guard KeySanitizer.validate(spec) else { throw InputError.rejectedBySanitizer(spec.keyCode) }
        if requireFront && spec.down && !RobloxWindow.isFrontmost() { throw InputError.robloxNotFrontmost }
        if spec.down && !KeySanitizer.mayPostKeyDown(physicalFlags: CGEventSource.flagsState(.hidSystemState).rawValue) {
            throw InputError.modifierHeld
        }
        guard let ev = CGEvent(keyboardEventSource: source, virtualKey: spec.keyCode, keyDown: spec.down) else { return }
        ev.flags = []
        SyntheticInputClock.shared.mark()
        ev.post(tap: .cghidEventTap)
    }
}
