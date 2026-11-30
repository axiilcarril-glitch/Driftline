import CoreGraphics
import Foundation
import DriftlineCore

enum UserActivity {
    /// Seconds since the user last pressed a key, clicked, dragged or scrolled. Just moving the
    /// pointer (e.g. to watch) does not count.
    /// Our own synthetic key presses are excluded; nothing else is.
    static func secondsSinceUserInput() -> Double {
        func since(_ t: CGEventType) -> Double { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: t) }
        let others: [CGEventType] = [.flagsChanged, .leftMouseDown, .rightMouseDown, .scrollWheel,
                                     .leftMouseDragged, .otherMouseDown]
        let sinceSynthetic = Date().timeIntervalSince(SyntheticInputClock.shared.lastEventAt)
        return ActivityEstimate.secondsSinceUser(terms: ([.keyDown] + others).map(since), sinceSynthetic: sinceSynthetic)
    }
}
