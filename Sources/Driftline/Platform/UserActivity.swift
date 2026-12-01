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
}
