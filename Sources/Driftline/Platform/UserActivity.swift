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
        guard secondsSinceUserInput() < 1 else { return }
        InputPoster.shared.releaseAll()
        let before = model.phase
        RunLog.log("user input: trip paused")
        let pause = model.config.userInputPauseSeconds
        while secondsSinceUserInput() < pause {
            model.phase = "Paused: you clicked or typed (resumes after \(Int(pause)) s without input)"
            try await Task.sleep(for: .milliseconds(500))
            try Task.checkCancellation()
        }
        RunLog.log("user input: trip resumed")
        model.phase = before
    }
}
