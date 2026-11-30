import Foundation

/// Allows at most `maxResets` character resets in any rolling window.
public struct ResetBudget: Sendable {
    private let config: ResetBudgetConfig
    private var stamps: [Date] = []
    public init(_ config: ResetBudgetConfig) { self.config = config }

    public mutating func request(at now: Date = Date()) -> Bool {
        stamps.removeAll { now.timeIntervalSince($0) >= config.windowSeconds }
        guard stamps.count < config.maxResets else { return false }
        stamps.append(now)
        return true
    }
}
