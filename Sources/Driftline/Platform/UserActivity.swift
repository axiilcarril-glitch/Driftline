import CoreGraphics
import Foundation
import DriftlineCore

enum UserActivity {
    /// Seconds since the user last touched keyboard, modifiers, mouse or trackpad.
    /// Our own synthetic key presses are excluded; nothing else is.
    static func secondsSinceUserInput() -> Double {
        func since(_ t: CGEventType) -> Double { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: t) }
        let others: [CGEventType] = [.flagsChanged, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel,
                                     .leftMouseDragged, .otherMouseDown]
        return ActivityEstimate.secondsSinceUser(
            keyDown: since(.keyDown),
            others: others.map(since),
            sinceSyntheticKey: Date().timeIntervalSince(SyntheticInputClock.shared.lastEventAt))
    }
}
