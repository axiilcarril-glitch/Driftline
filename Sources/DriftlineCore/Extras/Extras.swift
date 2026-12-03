import CoreGraphics
import Foundation

/// Discord captures, aura auto-lock and auto-rejoin settings (owner, 2026-12-02).
public struct ExtrasConfig: Codable, Equatable, Sendable {
    /// Minutes between two Discord captures (inventory + aura storage); 0 = off.
    public var captureMinutes = 0
    /// Lock every aura at least this rare ("1 in N"); 0 = off.
    public var auraLockFrom = 0
    /// Auto-lock's own switch (owner 2026-12-03: it takes time, some players won't want it).
    public var auraLockEnabled = false
    /// The rarity actually used: 0 when the switch is off.
    public var effectiveAuraLockFrom: Int { auraLockEnabled ? auraLockFrom : 0 }
    public var rejoinEnabled = false
    /// The player's private server link (kept private, never logged).
    public var rejoinLink = ""
    /// Minutes after 00:00 UTC (the game's day change) to rejoin.
    public var rejoinMinuteUTC = 2
    /// The UTC day of the last rejoin, kept so an app restart doesn't rejoin twice (review 2026-12-02).
    public var rejoinLastDay: String?
    /// Pictures of the Aura Storage pages after the last lock pass, and the rarity it used: an unchanged page
    /// is skipped next time (owner, 2026-12-02).
    public var auraPages: [Data] = []
    public var auraPagesThreshold = 0
    /// Minutes between two looks at the chat's Server tab for new auras; 0 = off (owner, 2026-12-02: 5).
    public var auraFeedMinutes = 0

    public init() {}

    enum CodingKeys: String, CodingKey { case captureMinutes, auraLockFrom, auraLockEnabled, rejoinEnabled, rejoinLink, rejoinMinuteUTC, rejoinLastDay, auraPages, auraPagesThreshold, auraFeedMinutes }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ExtrasConfig()
        captureMinutes = c.lenient(.captureMinutes, d.captureMinutes)
        auraLockFrom = c.lenient(.auraLockFrom, d.auraLockFrom)
        // Settings from before the switch: on when a rarity was set.
        auraLockEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .auraLockEnabled)) ?? (auraLockFrom > 0)
        rejoinEnabled = c.lenient(.rejoinEnabled, d.rejoinEnabled)
        rejoinLink = c.lenient(.rejoinLink, d.rejoinLink)
        rejoinMinuteUTC = c.lenient(.rejoinMinuteUTC, d.rejoinMinuteUTC)
        rejoinLastDay = c.lenient(.rejoinLastDay, d.rejoinLastDay)
        auraPages = c.lenient(.auraPages, d.auraPages)
        auraPagesThreshold = c.lenient(.auraPagesThreshold, d.auraPagesThreshold)
        auraFeedMinutes = c.lenient(.auraFeedMinutes, d.auraFeedMinutes)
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
    /// The "Unequip" button: shows when the selected aura is the one equipped.
    public var unequip: CGPoint?
    /// The visible grid, row by row.
    public var tiles: [CGPoint]
    /// A small picture of the visible grid (AuraGridSignature), to recognise a page seen before.
    public var signature: [UInt8]?
    public init(isOpen: Bool, rarity: Int?, rolledAt: Int?, lock: CGPoint?, isLocked: Bool, close: CGPoint?, tiles: [CGPoint],
                signature: [UInt8]? = nil) {
        self.isOpen = isOpen; self.rarity = rarity; self.rolledAt = rolledAt; self.lock = lock
        self.isLocked = isLocked; self.close = close; self.tiles = tiles; self.signature = signature
    }
}

/// A 32×20 grey picture of the aura grid: a page with the same auras and padlocks looks the same, a new aura
/// or a new padlock changes several cells (owner 2026-12-02: "take a screenshot of the aura menu and compare").
public enum AuraGridSignature {
    public static let width = 32, height = 20

    public static func make(_ img: RGBAImage, tiles: [CGPoint]) -> [UInt8] {
        guard tiles.count > 1 else { return [] }
        let half = abs(tiles[1].x - tiles[0].x) / 2
        let x0 = (tiles.map(\.x).min()! - half) * Double(img.width), x1 = (tiles.map(\.x).max()! + half) * Double(img.width)
        let rows = Set(tiles.map { Int($0.y * 1000) }).sorted()
        let halfY = rows.count > 1 ? Double(rows[1] - rows[0]) / 2000 : half
        let y0 = (tiles.map(\.y).min()! - halfY) * Double(img.height), y1 = (tiles.map(\.y).max()! + halfY) * Double(img.height)
        var out = [UInt8](repeating: 0, count: width * height)
        for cy in 0..<height {
            for cx in 0..<width {
                var sum = 0, n = 0
                for sy in 0..<3 {
                    for sx in 0..<3 {
                        let x = Int(x0 + (x1 - x0) * (Double(cx) + (Double(sx) + 0.5) / 3) / Double(width))
                        let y = Int(y0 + (y1 - y0) * (Double(cy) + (Double(sy) + 0.5) / 3) / Double(height))
                        guard x >= 0, y >= 0, x < img.width, y < img.height else { continue }
                        let p = img[x, y]; sum += (p.r * 3 + p.g * 6 + p.b) / 10; n += 1
                    }
                }
                out[cy * width + cx] = UInt8(n == 0 ? 0 : sum / n)
            }
        }
        return out
    }

    /// Same page: fewer than 6 cells changed a lot (animated names shimmer a little).
    public static func same(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        guard a.count == b.count, !a.isEmpty else { return false }
        return zip(a, b).filter { abs(Int($0) - Int($1)) > 40 }.count < 6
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
        let f = { (b: TextBox) in foldText(b.text).replacingOccurrences(of: "o", with: "a") }
        let lockBox = boxes.first { f($0) == "lack" }
        // Unlock, also when OCR splits it ("Un" + "lock"): a box ending in "un" just left of "lock" on its
        // row means the button is Unlock — clicking it would unlock (review 2026-12-02).
        let unlock = boxes.contains { f($0).contains("unlack") } || lockBox.map { l in
            boxes.contains { $0 != l && f($0).hasSuffix("un") && abs($0.rect.midY - l.rect.midY) < l.rect.height
                && $0.rect.maxX <= l.rect.minX + 0.01 && l.rect.minX - $0.rect.maxX < 0.03 }
        } ?? false
        let lock = lockBox?.center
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
        var screen = AuraStorageScreen(isOpen: true, rarity: rarity, rolledAt: rolled, lock: unlock ? nil : lock,
                                       isLocked: unlock, close: close, tiles: tiles)
        screen.unequip = boxes.first { f($0).hasPrefix("unequ") }?.center
        return screen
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
    /// Scroll the list back to its first page (always before closing, owner 2026-12-02).
    case toTop
}

/// Clicks each aura of the storage and presses Lock on the unlocked ones at least `threshold` rare
/// (owner, 2026-12-02). Never Remove, never Unlock: only a button reading exactly "Lock" is clicked.
public struct AuraLocker: Sendable {
    private let threshold: Int
    private var index = -1
    private var prev: Int?
    private var waits = 0
    private var locking = 0          // 1: clicked, waiting for the redraw; 2: look at the result
    private var lockSeen: Int?       // the aura whose Lock was read once already
    private var seen = Set<Int>()
    private var newOnPage = 0
    private var pageNumber = 0
    private let knownPages: [[UInt8]]
    private var lastSig: [UInt8]?
    /// This pass's page pictures, to keep for the next pass.
    public private(set) var pages: [[UInt8]] = []
    private var opens = 0
    private var closing = false
    public private(set) var lockedCount = 0

    /// Minutes between two passes (owner 2026-12-02: every 20 minutes).
    public static let everyMinutes = 20
    /// Pages scrolled at most in one pass; the pass also ends when scrolling no longer moves the list.
    static let maxPages = 40

    public init(threshold: Int, knownPages: [[UInt8]] = []) { self.threshold = threshold; self.knownPages = knownPages }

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
        if index < 0 {
            if let sig = s.signature, !sig.isEmpty {
                // Scrolled but the grid didn't move: the last page is done.
                if let last = lastSig, pageNumber > 0, AuraGridSignature.same(sig, last) { return finish() }
                // The same page as after the last pass: nothing new to lock there.
                if pageNumber < knownPages.count, AuraGridSignature.same(sig, knownPages[pageNumber]) {
                    pages.append(sig); lastSig = sig; pageNumber += 1
                    if pageNumber >= Self.maxPages { return finish() }
                    return .scroll
                }
                // Kept as seen before any click: later the pointer and the selection sit on the grid.
                pages.append(sig); lastSig = sig
            }
            index = 0; waits = 0; return .click(s.tiles[0])
        }
        // After a Lock click: give the game 1.5 s, then look once. Never a second click: by then the button
        // may read Unlock (review 2026-12-02).
        if locking == 1 { locking = 2; return .wait(1_500) }
        if locking == 2 {
            locking = 0
            if s.isLocked { lockedCount += 1 }
            return advance(s)
        }
        // The selection may not have changed yet (or the tile was already selected).
        if (s.rolledAt == nil || s.rolledAt == prev) && waits < 2 { waits += 1; return .wait(300) }
        if let id = s.rolledAt, seen.insert(id).inserted { newOnPage += 1 }
        // The storage lists the rarest first: the first aura below the chosen rarity ends the pass (owner,
        // 2026-12-02). A rarity not read is never taken as too common.
        if let r = s.rarity, r < threshold { lockSeen = nil; return finish() }
        if let b = s.lock, !s.isLocked, let r = s.rarity, r >= threshold, let id = s.rolledAt {
            // "Lock" (no Unlock) on two frames in a row for the same aura before clicking.
            if lockSeen != id { lockSeen = id; return .wait(400) }
            lockSeen = nil; locking = 1
            return .click(b)
        }
        lockSeen = nil
        return advance(s)
    }

    /// The pass is over: back to the top of the list, then close.
    private mutating func finish() -> AuraLockCommand { closing = true; return .toTop }

    private mutating func advance(_ s: AuraStorageScreen) -> AuraLockCommand {
        prev = s.rolledAt; waits = 0
        index += 1
        if index < s.tiles.count { return .click(s.tiles[index]) }
        // End of the visible grid: scroll for more, until a page brings nothing new.
        if newOnPage == 0 || pageNumber >= Self.maxPages { return finish() }
        pageNumber += 1; newOnPage = 0; index = -1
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
    public init(lastDay: String? = nil) { self.lastDay = lastDay }
    public var lastDayDone: String? { lastDay }

    static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    public static func day(_ d: Date) -> String {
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
        // "Play" in the game's font: "Plav", "Plov" (owner's recording)… only known spellings.
        if let play = f.first(where: { ["play", "plav", "plov", "ploy", "piay", "plaw"].contains($0.0) && $0.1.rect.midX < 0.4 && $0.1.rect.midY > 0.6 }) {
            return .play(play.1.center)
        }
        let skip = f.first { $0.0.contains("clickheretoskip") || $0.0.contains("takingtoolong") }?.1.center
        if skip != nil || f.contains(where: { $0.0.contains("loadingassets") || $0.0.contains("flashwarning") }) { return .loading(skip: skip) }
        if f.contains(where: { $0.0.hasPrefix("autoroll") || $0.0.hasPrefix("quickroll") }) { return .inGame }
        return .unknown
    }
}
