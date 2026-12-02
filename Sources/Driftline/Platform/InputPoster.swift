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

    /// Scroll `lines` wheel lines over a point of the Roblox window (shop grid, owner 18:45): down, or up
    /// when `lines` is negative (Aura Storage back to the top, owner 2026-12-02).
    func scroll(atNormalized p: CGPoint, lines: Int) async throws {
        try checkMayPress()
        let pt = try screenPoint(p)
        postMouse(.mouseMoved, at: pt)
        try await Task.sleep(for: .milliseconds(80))
        for _ in 0..<max(1, abs(lines)) {
            guard let ev = CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 1, wheel1: lines < 0 ? 1 : -1, wheel2: 0, wheel3: 0) else { return }
            ev.location = pt
            ev.flags = []
            SyntheticInputClock.shared.mark()
            ev.post(tap: .cghidEventTap)
            try await Task.sleep(for: .milliseconds(60))
        }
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

    /// Types a word in a text field. Each letter is sent on its QWERTY key AND carries the letter itself,
    /// so the field gets the right letter whatever the keyboard layout (owner's AZERTY Mac typed
    /// "heveqnly" and "zarp", 2026-12-01). The key codes stay the sanitized ones (never Q).
    func typeText(_ word: String) async throws {
        guard let keys = GameKey.letters(word) else { return }
        for (k, ch) in zip(keys, word.lowercased()) {
            guard gate.mayPress else { throw InputError.disarmed }
            try Task.checkCancellation()
            try post(KeySanitizer.event(k, down: true), text: String(ch))
            held.pressed(k)
            // The key-up always goes out, even when Stop cancels the sleep (review 2026-12-01).
            let slept: Void? = try? await Task.sleep(for: .milliseconds(40))
            try? post(KeySanitizer.event(k, down: false), requireFront: false, text: String(ch))
            held.released(k)
            if slept == nil { throw CancellationError() }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    private func post(_ spec: KeyEventSpec, requireFront: Bool = true, text: String? = nil) throws {
        guard KeySanitizer.validate(spec) else { throw InputError.rejectedBySanitizer(spec.keyCode) }
        if requireFront && spec.down && !RobloxWindow.isFrontmost() { throw InputError.robloxNotFrontmost }
        if spec.down && !KeySanitizer.mayPostKeyDown(physicalFlags: CGEventSource.flagsState(.hidSystemState).rawValue) {
            throw InputError.modifierHeld
        }
        guard let ev = CGEvent(keyboardEventSource: source, virtualKey: spec.keyCode, keyDown: spec.down) else { return }
        ev.flags = []
        if let text {
            let units = Array(text.utf16)
            ev.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        }
        SyntheticInputClock.shared.mark()
        ev.post(tap: .cghidEventTap)
    }
}
