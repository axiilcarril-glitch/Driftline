public enum NavCommand: Equatable, Sendable {
    case reset
    case wait(Int)
    case playRoute
    case done
    case giveUp(String)
}

/// Gets the character to the fishing spot: reset → settle → walk the route → confirm the
/// fishing panel is on screen. Retries from a fresh reset; never keeps going blind.
public struct Navigator: Sendable {
    enum Phase { case start, settling, walking, verifying, arrived }

    private let maxAttempts: Int, settleMs: Int, verifyMs: Int
    private var phase = Phase.start
    private var attempts = 0

    public init(maxAttempts: Int = 3, settleMs: Int = 3500, verifyMs: Int = 6000) {
        self.maxAttempts = maxAttempts; self.settleMs = settleMs; self.verifyMs = verifyMs
    }

    /// - Parameters:
    ///   - observed: the latest classified screen (nil before any capture).
    ///   - elapsedMs: while verifying, milliseconds since the route finished playing.
    ///   - budgetOK: whether the reset budget allows another reset.
    public mutating func next(observed: FishingScreen?, elapsedMs: Int, budgetOK: Bool) -> NavCommand {
        switch phase {
        case .start:
            guard budgetOK else { return .giveUp("Too many resets in a short time") }
            phase = .settling
            return .reset
        case .settling:
            phase = .walking
            return .wait(settleMs)
        case .walking:
            phase = .verifying
            return .playRoute
        case .verifying:
            if case .castPrompt = observed { phase = .arrived; return .done }
            if case .waiting = observed { phase = .arrived; return .done }
            guard elapsedMs > verifyMs else { return .wait(300) }
            attempts += 1
            guard attempts < maxAttempts else { return .giveUp("Couldn't reach the fishing spot after \(maxAttempts) tries") }
            phase = .start
            return next(observed: observed, elapsedMs: 0, budgetOK: budgetOK)
        case .arrived:
            return .done
        }
    }
}
