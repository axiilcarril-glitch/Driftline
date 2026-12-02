/// What Driftline says on the Mac's screen (macOS notifications) about the run itself
/// (owner 2026-12-02: "Driftline s'est arrêté", "Driftline s'est lancé", Roblox not detected).
public enum AppNotice: Equatable, Sendable {
    case started
    case stopped(reason: String)
    case robloxNotFound

    /// "Roblox closed" is the run stopping because Roblox went away: say that plainly.
    public static func forStop(reason: String) -> AppNotice {
        reason == "Roblox closed" ? .robloxNotFound : .stopped(reason: reason)
    }

    public var title: String {
        switch self {
        case .started: "Driftline started"
        case .stopped: "Driftline stopped"
        case .robloxNotFound: "Driftline can't find Roblox"
        }
    }

    public var body: String {
        switch self {
        case .started: "The macro is running. Don't touch the mouse or keyboard."
        case .stopped(let r): r == "Stopped" ? "You stopped it." : r
        case .robloxNotFound: "Open Roblox, then press Start."
        }
    }
}
