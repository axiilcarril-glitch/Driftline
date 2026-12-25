public struct SupervisorInput: Sendable {
    public var robloxRunning: Bool
    public var robloxFrontmost: Bool
    public var secondsSinceUserInput: Double
    public var secondsSinceProgress: Double
    public init(robloxRunning: Bool, robloxFrontmost: Bool, secondsSinceUserInput: Double, secondsSinceProgress: Double) {
        self.robloxRunning = robloxRunning; self.robloxFrontmost = robloxFrontmost
        self.secondsSinceUserInput = secondsSinceUserInput; self.secondsSinceProgress = secondsSinceProgress
    }
}

public enum SupervisorAction: Equatable, Sendable {
    case proceed, refocusRoblox, pauseForUser, recover
    case stop(reason: String)
}

/// Decides what the running macro should do next. Order matters: the user always wins.
public struct SupervisorPolicy: Sendable {
    public var userInputPauseSeconds: Double
    public var watchdogSeconds: Double
    public init(userInputPauseSeconds: Double, watchdogSeconds: Double = 90) {
        self.userInputPauseSeconds = userInputPauseSeconds; self.watchdogSeconds = watchdogSeconds
    }

    /// The app's every-second check. Driftline closes Roblox itself to rejoin the private server: that must not
    /// end the run (owner 2026-12-25 04:54).
    public static func stopsForClosedRoblox(running: Bool, robloxRunning: Bool, rejoining: Bool) -> Bool {
        running && !robloxRunning && !rejoining
    }

    public func decide(_ i: SupervisorInput) -> SupervisorAction {
        if !i.robloxRunning { return .stop(reason: "Roblox closed") }
        if i.secondsSinceUserInput < userInputPauseSeconds { return .pauseForUser }
        if !i.robloxFrontmost { return .refocusRoblox }
        if i.secondsSinceProgress > watchdogSeconds { return .recover }
        return .proceed
    }
}
