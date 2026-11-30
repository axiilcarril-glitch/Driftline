/// Key-downs are only allowed while a run is armed; stopping disarms it immediately.
public struct InputGate: Sendable {
    private var armed = false
    public init() {}
    public var mayPress: Bool { armed }
    public mutating func arm() { armed = true }
    public mutating func disarm() { armed = false }
}

public enum ActivityEstimate {
    /// Seconds since the user last did anything. The keyboard term is ignored when it is our own
    /// synthetic key (within 50 ms of it); every other input kind always counts.
    public static func secondsSinceUser(keyDown: Double, others: [Double], sinceSyntheticKey: Double) -> Double {
        let keyTerm = abs(keyDown - sinceSyntheticKey) < 0.05 ? Double.infinity : keyDown
        return min(keyTerm, others.min() ?? .infinity)
    }
}
