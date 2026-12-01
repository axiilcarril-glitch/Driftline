import CoreGraphics
import Foundation

/// Discord captures, aura auto-lock and auto-rejoin settings (owner, 2026-12-02).
public struct ExtrasConfig: Codable, Equatable, Sendable {
    /// Minutes between two Discord captures (inventory + aura storage); 0 = off.
    public var captureMinutes = 0
    /// Lock every aura at least this rare ("1 in N"); 0 = off.
    public var auraLockFrom = 0
    public var rejoinEnabled = false
    /// The player's private server link (kept private, never logged).
    public var rejoinLink = ""
    /// Minutes after 00:00 UTC (the game's day change) to rejoin.
    public var rejoinMinuteUTC = 2

    public init() {}

    enum CodingKeys: String, CodingKey { case captureMinutes, auraLockFrom, rejoinEnabled, rejoinLink, rejoinMinuteUTC }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ExtrasConfig()
        captureMinutes = c.lenient(.captureMinutes, d.captureMinutes)
        auraLockFrom = c.lenient(.auraLockFrom, d.auraLockFrom)
        rejoinEnabled = c.lenient(.rejoinEnabled, d.rejoinEnabled)
        rejoinLink = c.lenient(.rejoinLink, d.rejoinLink)
        rejoinMinuteUTC = c.lenient(.rejoinMinuteUTC, d.rejoinMinuteUTC)
    }
}

/// "Every X minutes" for chores done at a calm moment.
public struct IntervalTimer: Sendable {
    private var last: Int?
    public init() {}
    public func due(nowS: Int, everyMinutes: Int) -> Bool {
        guard everyMinutes > 0 else { return false }
        return last.map { nowS - $0 >= everyMinutes * 60 } ?? true
    }
    public mutating func done(nowS: Int) { last = nowS }
}

func foldText(_ s: String) -> String { s.lowercased().filter { $0.isLetter } }

// MARK: - Aura Storage

/// The Aura Storage as read from a frame (owner's screenshot 2026-12-02). Points are normalized.
public struct AuraStorageScreen: Equatable, Sendable {
    public var isOpen: Bool
    /// The selected aura's "1 in N".
    public var rarity: Int?
    /// "Rolled at: N Rolls": tells two auras apart.
    public var rolledAt: Int?
    /// The "Lock" button (nil when the selected aura is already locked: it reads "Unlock").
    public var lock: CGPoint?
    public var isLocked: Bool
    public var close: CGPoint?
    /// The visible grid, row by row.
    public var tiles: [CGPoint]
    public init(isOpen: Bool, rarity: Int?, rolledAt: Int?, lock: CGPoint?, isLocked: Bool, close: CGPoint?, tiles: [CGPoint]) {
        self.isOpen = isOpen; self.rarity = rarity; self.rolledAt = rolledAt; self.lock = lock
        self.isLocked = isLocked; self.close = close; self.tiles = tiles
    }
}

public enum AuraStorageReader {
    /// `aspect`: window width / height (the grid is laid out in pixels).
    public static func read(_ boxes: [TextBox], aspect: Double) -> AuraStorageScreen {
        guard let title = boxes.first(where: { foldText($0.text).replacingOccurrences(of: "o", with: "a").contains("aurastarage") }) else {
            return AuraStorageScreen(isOpen: false, rarity: nil, rolledAt: nil, lock: nil, isLocked: false, close: nil, tiles: [])
        }
        let close = boxes.first { ["x", "×"].contains($0.text.lowercased().trimmingCharacters(in: .whitespaces)) && $0.rect.midX > title.rect.maxX
            && abs($0.rect.midY - title.rect.midY) < title.rect.height * 1.5 }?.center
        let rarity = boxes.lazy.compactMap { rarity(in: $0.text) }.first
        let rolled = boxes.lazy.compactMap { b -> Int? in
            let t = b.text.lowercased()
            guard t.contains("rolled at") else { return nil }
            return number(in: t)
        }.first
        let lock = boxes.first { foldText($0.text).replacingOccurrences(of: "o", with: "a") == "lack" }?.center
        let unlock = boxes.contains { foldText($0.text).replacingOccurrences(of: "o", with: "a") == "unlack" }
        // Grid: measured on the owner's capture from the title (1000, 348) and its X (1471, 346). The X is
        // often missed by OCR: the Regular/Special tabs (975 and 1324, both read) give the same scale.
        var tiles: [CGPoint] = []
        let regular = boxes.first { foldText($0.text).replacingOccurrences(of: "o", with: "a").hasPrefix("regular") }
        let special = boxes.first { foldText($0.text).replacingOccurrences(of: "o", with: "a") == "spegial"
            || foldText($0.text).replacingOccurrences(of: "o", with: "a") == "special" }
        let dx: Double = if let r = regular, let s = special, s.rect.midX > r.rect.midX {
            (s.rect.midX - r.rect.midX) * 471.0 / 349.0
        } else {
            (close?.x ?? title.rect.midX + 0.2355) - title.rect.midX
        }
        for row in 0..<5 {
            for col in 0..<8 {
                tiles.append(CGPoint(x: title.rect.midX + dx * (-0.3079 + 0.1784 * Double(col)),
                                     y: title.rect.midY + dx * aspect * (0.3015 + 0.1837 * Double(row))))
            }
        }
        return AuraStorageScreen(isOpen: true, rarity: rarity, rolledAt: rolled, lock: unlock ? nil : lock,
                                 isLocked: unlock, close: close, tiles: tiles)
    }

    /// "1 in 570,000,000" → 570000000. The game's stylised font: OCR reads "1 in" as "1 ln" or "1 h", and
    /// may get a digit wrong ("1 h 270.000.000" for 570,000,000, owner's capture) — the size stays right.
    public static func rarity(in text: String) -> Int? {
        let t = text.lowercased()
        guard let r = t.range(of: #"^\s*1\s*[a-z|]{1,2}\s*[0-9][0-9,.]*"#, options: .regularExpression) else { return nil }
        let s = String(t[r]).drop { $0 == " " }.dropFirst()          // past the leading "1"
        guard let n = number(in: String(s.drop { !$0.isLetter && $0 != "|" })), n >= 2 else { return nil }
        return n
    }

    static func number(in s: String) -> Int? {
        guard let r = s.range(of: #"[0-9][0-9,.]*"#, options: .regularExpression) else { return nil }
        return Int(s[r].filter(\.isNumber))
    }
}

public enum AuraLockObservation: Equatable, Sendable {
    case closed
    case storage(AuraStorageScreen)
}

public enum AuraLockCommand: Equatable, Sendable {
    case open, click(CGPoint), scroll, wait(Int), close, finished(String)
}

/// Clicks each aura of the storage and presses Lock on the unlocked ones at least `threshold` rare
/// (owner, 2026-12-02). Never Remove, never Unlock: only a button reading exactly "Lock" is clicked.
public struct AuraLocker: Sendable {
    private let threshold: Int
    private var index = -1
    private var prev: Int?
    private var waits = 0
    private var locking = false
    private var lockTries = 0
    private var seen = Set<Int>()
    private var newOnPage = 0
    private var pages = 0
    private var opens = 0
    private var closing = false
    public private(set) var lockedCount = 0

    public init(threshold: Int) { self.threshold = threshold }

    private var summary: String { lockedCount == 0 ? "No aura to lock" : "Locked \(lockedCount) aura\(lockedCount == 1 ? "" : "s")" }

    public mutating func next(_ obs: AuraLockObservation) -> AuraLockCommand {
        guard threshold > 0 else { return .finished("Aura lock is off") }
        guard case .storage(let s) = obs, s.isOpen else {
            if closing { return .finished(summary) }
            opens += 1
            return opens > 3 ? .finished("Couldn't open the Aura Storage. " + summary) : .open
        }
        if closing { return .close }
        guard !s.tiles.isEmpty else { return .wait(400) }
        if index < 0 { index = 0; waits = 0; return .click(s.tiles[0]) }
        if locking {
            if s.isLocked || s.lock == nil { lockedCount += 1; locking = false; return advance(s) }
            if lockTries < 2, let b = s.lock { lockTries += 1; return .click(b) }
            locking = false
            return advance(s)
        }
        // The selection may not have changed yet (or the tile was already selected).
        if (s.rolledAt == nil || s.rolledAt == prev) && waits < 2 { waits += 1; return .wait(300) }
        if let id = s.rolledAt, seen.insert(id).inserted { newOnPage += 1 }
        if let b = s.lock, !s.isLocked, let r = s.rarity, r >= threshold {
            locking = true; lockTries = 1
            return .click(b)
        }
        return advance(s)
    }

    private mutating func advance(_ s: AuraStorageScreen) -> AuraLockCommand {
        prev = s.rolledAt; waits = 0
        index += 1
        if index < s.tiles.count { return .click(s.tiles[index]) }
        // End of the visible grid: scroll for more, until a page brings nothing new.
        if newOnPage == 0 || pages >= 4 { closing = true; return .close }
        pages += 1; newOnPage = 0; index = -1
        return .scroll
    }
}

// MARK: - Auto-rejoin

public enum RejoinLink {
    /// The player's link → a link the Roblox app opens directly. Only roblox.com links are accepted.
    public static func appURL(_ link: String) -> URL? {
        guard let c = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              c.scheme == "https", let host = c.host, ["www.roblox.com", "roblox.com", "web.roblox.com"].contains(host) else { return nil }
        func q(_ n: String) -> String? { c.queryItems?.first { $0.name == n }?.value }
        func safe(_ s: String) -> Bool { !s.isEmpty && s.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" } }
        if c.path == "/share", let code = q("code"), safe(code), (q("type") ?? "Server") == "Server" {
            return URL(string: "roblox://navigation/share_links?code=\(code)&type=Server")
        }
        let parts = c.path.split(separator: "/")
        if parts.count >= 2, parts[0] == "games", let place = Int(parts[1]), let code = q("privateServerLinkCode"), safe(code) {
            return URL(string: "roblox://placeId=\(place)&linkCode=\(code)")
        }
        return nil
    }
}

/// Once a day, right after the day change (00:00 UTC + a few minutes), within the following hour.
public struct RejoinSchedule: Sendable {
    private var lastDay: String?
    public init() {}

    static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    static func day(_ d: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }
    static func target(on d: Date, minuteUTC: Int) -> Date {
        utc.startOfDay(for: d).addingTimeInterval(Double(minuteUTC) * 60)
    }

    public func due(now: Date, minuteUTC: Int) -> Bool {
        let t = Self.target(on: now, minuteUTC: minuteUTC)
        return now >= t && now < t.addingTimeInterval(3_600) && lastDay != Self.day(now)
    }
    public mutating func done(now: Date) { lastDay = Self.day(now) }

    /// The rejoin time in the player's own time zone ("01:02" in France in winter).
    public static func localTime(minuteUTC: Int, zone: TimeZone = .current, on d: Date = Date()) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; f.timeZone = zone
        return f.string(from: target(on: d, minuteUTC: minuteUTC))
    }
}

/// What the Roblox window shows while rejoining (owner's recording 2026-12-02).
public enum RejoinScreen: Equatable, Sendable {
    case loading(skip: CGPoint?)
    case play(CGPoint)
    case inGame
    case unknown

    public static func read(_ boxes: [TextBox]) -> RejoinScreen {
        let f = boxes.map { (foldText($0.text), $0) }
        // "Play" in the game's font: "Plav", "Plov" (owner's recording)…
        if let play = f.first(where: { ($0.0.count == 4 && ($0.0.hasPrefix("pl") || $0.0.hasPrefix("pi"))) && $0.1.rect.midX < 0.4 && $0.1.rect.midY > 0.6 }) {
            return .play(play.1.center)
        }
        let skip = f.first { $0.0.contains("clickheretoskip") || $0.0.contains("takingtoolong") }?.1.center
        if skip != nil || f.contains(where: { $0.0.contains("loadingassets") || $0.0.contains("flashwarning") }) { return .loading(skip: skip) }
        if f.contains(where: { $0.0.hasPrefix("autoroll") || $0.0.hasPrefix("quickroll") }) { return .inGame }
        return .unknown
    }
}
