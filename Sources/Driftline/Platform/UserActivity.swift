import CoreGraphics
import Foundation

enum UserActivity {
    /// Seconds since the user last touched keyboard or mouse; our own synthetic events don't count.
    static func secondsSinceUserInput() -> Double {
        let types: [CGEventType] = [.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel]
        let last = types.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? .infinity
        let sinceSynthetic = Date().timeIntervalSince(SyntheticInputClock.shared.lastEventAt)
        if abs(last - sinceSynthetic) < 0.05 { return .infinity }
        return last
    }
}
