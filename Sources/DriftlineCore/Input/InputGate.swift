/// Key-downs are only allowed while a run is armed; stopping disarms it immediately.
public struct InputGate: Sendable {
    private var armed = false
    public init() {}
    public var mayPress: Bool { armed }
    public mutating func arm() { armed = true }
    public mutating func disarm() { armed = false }
}

public enum ActivityEstimate {
    /// Seconds since the user last did anything. A term within 50 ms of our own last synthetic
    /// event (key or mouse) is ours and is ignored; every other term counts.
    /// Like below, but with the ages of every recent synthetic event: a term within 60 ms of any
    /// of them is ours (a click's mouse-down happens before its mouse-up).
    public static func secondsSinceUser(terms: [Double], syntheticAges: [Double]) -> Double {
        terms.filter { term in !syntheticAges.contains { abs($0 - term) < 0.06 } }.min() ?? .infinity
    }

    public static func secondsSinceUser(terms: [Double], sinceSynthetic: Double) -> Double {
        terms.filter { abs($0 - sinceSynthetic) >= 0.05 }.min() ?? .infinity
    }

    public static func secondsSinceUser(keyDown: Double, others: [Double], sinceSyntheticKey: Double) -> Double {
        let keyTerm = abs(keyDown - sinceSyntheticKey) < 0.05 ? Double.infinity : keyDown
        return min(keyTerm, others.min() ?? .infinity)
    }
}

/// Tells the user's input from Driftline's own by the process that posted each event (owner 2026-12-02:
/// timing-based guessing paused the macro ~0.4 s after nearly every one of its own clicks).
public enum ForeignInput {
    public static func isUsers(sourcePID: Int64, myPID: Int64, isKeyRepeat: Bool) -> Bool {
        !isKeyRepeat && sourcePID != myPID
    }
}
