import AppKit
import CoreGraphics
import Foundation
import DriftlineCore

enum UserActivity {
    /// Seconds since the user last pressed a key, clicked, dragged or scrolled. Just moving the
    /// pointer (e.g. to watch) does not count.
    /// Our own synthetic key presses are excluded; nothing else is.
    /// - ignoringLeftClicks: during the reel minigame Driftline itself clicks ~30 times a second,
    ///   so only keys, modifiers, scrolling and right clicks count as the user taking over.
    static func secondsSinceUserInput(ignoringLeftClicks: Bool = false) -> Double {
        func since(_ t: CGEventType) -> Double { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: t) }
        let others: [CGEventType] = ignoringLeftClicks
            ? [.flagsChanged, .rightMouseDown, .scrollWheel, .otherMouseDown]
            : [.flagsChanged, .leftMouseDown, .rightMouseDown, .scrollWheel, .leftMouseDragged, .otherMouseDown]
        return ActivityEstimate.secondsSinceUser(terms: ([.keyDown] + others).map(since), syntheticAges: SyntheticInputClock.shared.recentAges)
    }

    /// Trips (merchant, sale, potions, walking back) honour the user too (review 2026-12-01): when they
    /// clicked or typed in the last second, let go of every key and wait until they've been idle for the
    /// usual pause. Stop still works meanwhile (the task is cancelled).
    @MainActor static func yield(to model: AppModel) async throws {
        UserInputMonitor.shared.start()
        guard UserInputMonitor.shared.secondsSinceUser < 1 else { return }
        InputPoster.shared.releaseAll()
        let before = model.phase
        RunLog.log("user input: trip paused")
        let pause = model.config.userInputPauseSeconds
        while UserInputMonitor.shared.secondsSinceUser < pause {
            model.phase = "Paused: you clicked or typed (resumes after \(Int(pause)) s without input)"
            try await Task.sleep(for: .milliseconds(500))
            try Task.checkCancellation()
        }
        RunLog.log("user input: trip resumed")
        model.phase = before
    }
}


/// The user's own clicks and keys, told apart from Driftline's by each event's source (owner 18:50: keys
/// Driftline held down auto-repeat, and those repeats looked like the user, stopping every route replay).
/// Ignored: events posted by this process, and key auto-repeats.
@MainActor
final class UserInputMonitor {
    static let shared = UserInputMonitor()
    private var monitor: Any?
    private var last = Date.distantPast

    var secondsSinceUser: Double { Date().timeIntervalSince(last) }

    func start() {
        guard monitor == nil else { return }
        let mask: NSEvent.EventTypeMask = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .leftMouseDragged]
        let me = Int64(getpid())
        monitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { e in
            if e.type == .keyDown && e.isARepeat { return }
            if let cg = e.cgEvent, cg.getIntegerValueField(.eventSourceUnixProcessID) == me { return }
            if let cg = e.cgEvent, e.type == .keyDown, cg.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return }
            MainActor.assumeIsolated { UserInputMonitor.shared.last = Date() }
        }
    }
}
