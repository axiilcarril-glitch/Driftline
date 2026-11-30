import AppKit
import CoreGraphics
import DriftlineCore

/// Time of the last synthetic event, readable from any thread (used to ignore our own input).
final class SyntheticInputClock: @unchecked Sendable {
    static let shared = SyntheticInputClock()
    private let lock = NSLock()
    private var last = Date.distantPast
    func mark() { lock.withLock { last = Date() } }
    var lastEventAt: Date { lock.withLock { last } }
}

enum InputError: Error, CustomStringConvertible {
    case robloxNotFrontmost, rejectedBySanitizer(UInt16), disarmed, modifierHeld
    var description: String {
        switch self {
        case .robloxNotFrontmost: "Roblox not frontmost"
        case .rejectedBySanitizer(let k): "Key \(k) rejected by safety filter"
        case .disarmed: "Macro is stopped"
        case .modifierHeld: "A modifier key is held down"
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
