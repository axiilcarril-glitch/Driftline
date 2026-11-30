import CoreGraphics

public enum FishingCommand: Equatable, Sendable {
    case click(CGPoint)
    case startReeling
    case wait(Int)
    case caught(String)
    case needNavigation
    case recover(String)
}

/// One fishing cycle at a time: cast → wait → bite → reel → result. Clicks only on screens it
/// recognises (never on "waiting" or unknown screens, never on Exit).
public struct FishingLoop: Sendable {
    private let waitTimeoutMs: Int, unknownTimeoutMs: Int, bitePoint: CGPoint
    private var lastFishClick = Int.min / 2
    private var waitingSince: Int?
    private var unknownSince: Int?
    private var lastResultCounted = false
    private var lastCloseClick = Int.min / 2

    public init(waitTimeoutMs: Int = 90_000, unknownTimeoutMs: Int = 20_000, bitePoint: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        self.waitTimeoutMs = waitTimeoutMs; self.unknownTimeoutMs = unknownTimeoutMs; self.bitePoint = bitePoint
    }

    /// - closeButton: where the result window's cross is, if it was found on screen.
    public mutating func next(_ s: FishingScreen, nowMs: Int, closeButton: CGPoint? = nil) -> FishingCommand {
        if case .unknown = s {} else { unknownSince = nil }
        if case .waiting = s {} else { waitingSince = nil }
        if case .result = s {} else { lastResultCounted = false }

        switch s {
        case .castPrompt(let p):
            guard nowMs - lastFishClick >= 2_000 else { return .wait(300) }
            lastFishClick = nowMs
            return .click(p)
        case .waiting:
            let since = waitingSince ?? nowMs
            waitingSince = since
            return nowMs - since > waitTimeoutMs ? .recover("No bite for \(waitTimeoutMs / 1000) s") : .wait(300)
        case .bite:
            return .click(bitePoint)
        case .reeling:
            return .startReeling
        case .result(let item):
            if !lastResultCounted {
                lastResultCounted = true
                return .caught(item)
            }
            // Counted already: close the window with its cross so fishing can start again.
            guard let close = closeButton, nowMs - lastCloseClick >= 1_500 else { return .wait(300) }
            lastCloseClick = nowMs
            return .click(close)
        case .failed:
            guard let close = closeButton, nowMs - lastCloseClick >= 1_500 else { return .wait(300) }
            lastCloseClick = nowMs
            return .click(close)
        case .unknown:
            let since = unknownSince ?? nowMs
            unknownSince = since
            return nowMs - since > unknownTimeoutMs ? .needNavigation : .wait(300)
        }
    }
}
