import CoreGraphics
import Foundation

public enum Merchant: String, Codable, CaseIterable, Sendable {
    case mari = "Mari"
    case jester = "Jester"
    /// Announced only (owner, 2026-12-02): Driftline never visits her.
    case rin = "Rin"
}

/// Finds merchant arrivals in chat text: "[Merchant]: <Name> has arrived on the island."
public enum MerchantChat {
    public static func arrivals(in texts: [String]) -> [Merchant] {
        var found: [Merchant] = []
        for raw in texts {
            // The game font makes OCR read "a" as "o": compare with both letters folded together.
            let t = raw.lowercased().replacingOccurrences(of: "o", with: "a")
            guard t.contains("arrived") || t.contains("arrive") else { continue }
            guard t.contains("island") || t.contains("isl") else { continue }
            for m in Merchant.allCases {
                // "rin" is inside "bring", "during"…: a whole word for Rin only. Mari and Jester by
                // substring, OCR sometimes drops the space ("Marihas", review 2026-12-02).
                let name = m.rawValue.lowercased().replacingOccurrences(of: "o", with: "a")
                let hit = m == .rin ? t.range(of: "\\b\(name)\\b", options: .regularExpression) != nil : t.contains(name)
                if hit, !found.contains(m) { found.append(m) }
            }
        }
        return found
    }
}

extension MerchantChat {
    /// Seconds left from the "Leaves in 00m 55s" timer above a merchant (OCR may read "Leoves").
    public static func leavesIn(_ texts: [String]) -> Int? {
        for t in texts {
            let l = t.lowercased()
            guard l.contains("in"), l.contains("m"), l.contains("s"),
                  let r = l.range(of: #"([0-9]{1,2})\s*m\s*([0-9]{1,2})\s*s"#, options: .regularExpression) else { continue }
            let nums = l[r].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            if nums.count == 2 { return nums[0] * 60 + nums[1] }
        }
        return nil
    }
}

/// When to look for merchants and which announcements are new (owner notes, design §11):
/// - At Start the last chat message is the starting point; everything before it is old — unless that
///   last message is itself an announcement: the merchant is here now, so go.
/// - Check every 20 s until a merchant appears, then pause 15 min counted from when it leaves
///   (its "Leaves in" timer; without it, from when it was seen).
/// - After a visit, forget the lines seen so far: the same text comes back with the next merchant.
/// - Teleported but nobody there: no pause, and that line never sends us again.
public struct MerchantWatch: Sendable {
    private let suppressSeconds: Double
    private var pauseFrom: Double?
    /// The chat as read last time (letters only), to know where new messages begin.
    private var previous: [String] = []
    private var hasStart = false
    /// How many times each merchant was announced in the chat as read last time.
    private var previousCounts: [Merchant: Int] = [:]

    static func counts(_ lines: [String]) -> [Merchant: Int] {
        var c: [Merchant: Int] = [:]
        for l in lines { for m in MerchantChat.arrivals(in: [l]) { c[m, default: 0] += 1 } }
        return c
    }
    public init(suppressSeconds: Double = 900) { self.suppressSeconds = suppressSeconds }

    public func isCoolingDown(at t: Double) -> Bool { pauseFrom.map { t - $0 < suppressSeconds } ?? false }

    /// The merchant's own timer: the next one can't come before 15 min after this one leaves.
    public mutating func merchantLeaves(inSeconds s: Int, at t: Double) { pauseFrom = t + Double(s) }

    /// The tag before ":" ("[Merchant]") is misread now and then ("[Merchantj", "lerchant]", owner 12:29):
    /// compare what follows it, with "o" and "a" folded like the rest of the chat.
    static func key(_ line: String) -> String {
        let body = line.firstIndex(of: ":").map { String(line[line.index(after: $0)...]) } ?? line
        return body.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter }
    }
    static func isAnnouncement(_ line: String) -> Bool { !MerchantChat.arrivals(in: [line]).isEmpty }

    /// Where the new messages start in `keys`: right after the end of what was read last time.
    /// Announcements repeat word for word, so this goes by position, not by text (owner 13:28).
    static func newStart(_ keys: [String], previous: [String]) -> Int {
        guard let last = previous.last else { return 0 }
        var best: (index: Int, length: Int)?
        for i in keys.indices where keys[i] == last {
            // How many of the previous lines, read backwards, match backwards from here.
            var n = 0
            while n < previous.count, i - n >= 0, keys[i - n] == previous[previous.count - 1 - n] { n += 1 }
            if best == nil || n > best!.length { best = (i, n) }
        }
        if let best { return best.index + 1 }
        // The last line isn't there any more (scrolled away, or misread): lines after the last
        // line still known are new.
        let known = Set(previous)
        return (keys.lastIndex { known.contains($0) }).map { $0 + 1 } ?? 0
    }

    /// Merchants that just arrived, from the chat lines in reading order (oldest first).
    public mutating func newArrivals(in lines: [String], at t: Double) -> [Merchant] {
        guard !isCoolingDown(at: t) else { return [] }
        let keys = lines.map(Self.key)
        let fresh: [String]
        if !hasStart {
            // Start (and again after a visit): the last message is the starting point; if it is an
            // announcement, the merchant is here now.
            hasStart = true
            fresh = lines.last.map { Self.isAnnouncement($0) ? [$0] : [] } ?? []
        } else {
            let start = Self.newStart(keys, previous: previous)
            var f = Array(lines[start...]).filter(Self.isAnnouncement)
            if start == 0, !previous.isEmpty {
                // Nothing from last time recognised (misread, or the chat moved a lot): a merchant is new
                // only if it's announced more times than last time (owner 12:29: an old Mari line, re-read).
                let now = Self.counts(lines)
                f = f.filter { line in MerchantChat.arrivals(in: [line]).contains { (now[$0] ?? 0) > (previousCounts[$0] ?? 0) } }
            }
            fresh = f
        }
        previous = keys
        previousCounts = Self.counts(lines)
        let found = MerchantChat.arrivals(in: fresh)
        // Mari and Jester share the merchant timer; Rin (announced only) doesn't pause the watch.
        if found.contains(where: { $0 != .rin }) { pauseFrom = t }
        return found
    }

    /// The visit happened: after the pause, take a fresh starting point (same text will mean a new merchant).
    public mutating func visitDone() { hasStart = false; previous = []; previousCounts = [:] }

    /// Teleported but no merchant there: no pause; the lines already read stay behind the starting point.
    public mutating func noMerchant() { pauseFrom = nil }
}

extension MerchantChat {
    /// Chat text in reading order: top to bottom (the newest message is the last one).
    public static func lines(_ boxes: [TextBox]) -> [String] {
        boxes.sorted { abs($0.rect.midY - $1.rect.midY) > 0.004 ? $0.rect.midY < $1.rect.midY : $0.rect.minX < $1.rect.minX }.map(\.text)
    }
}

extension MerchantChat {
    /// The game's warning after using the Merchant Teleporter with nobody around (owner's screenshot):
    /// "There's no merchant spawned. (Event merchant is not counted)". OCR reads "a" as "o" and
    /// mangles "spawned" ("soowned"), so look for "no merchant" with letters only, o and a folded.
    public static func isNoMerchantWarning(_ boxes: [TextBox]) -> Bool {
        boxes.contains { $0.text.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter }.contains("namerchant") }
    }
}

public enum InventoryReader {
    /// The inventory's close cross. OCR often misses the lone "X", so it is placed from the
    /// "Inventory" title: same row, ~3 title-widths to the right (measured on the owner's screenshot).
    public static func isOpen(_ boxes: [TextBox]) -> Bool { title(boxes) != nil }

    /// The "Inventory" title, also when the game font makes OCR read "Inventary", or reads it
    /// together with the X ("Inventory X").
    static func title(_ boxes: [TextBox]) -> TextBox? {
        boxes.first { box in
            let f = box.text.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter }
            return f == "inventary" || f == "inventaryx"
        }
    }

    public static func closeButton(_ boxes: [TextBox]) -> CGPoint? {
        guard let title = title(boxes) else { return nil }
        // Most precise: from the Gears / Items tabs (always read, they move with the window). The X
        // sits 0.42 tab-spacings right of "Items", on the title's row (owner's screenshots 2026-12-01).
        func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter } }
        if let gears = boxes.first(where: { fold($0.text) == "gears" && $0.rect.minY > title.rect.maxY }),
           let items = boxes.first(where: { fold($0.text) == "items" && abs($0.rect.midY - gears.rect.midY) < gears.rect.height }) {
            let d = items.rect.midX - gears.rect.midX
            return CGPoint(x: items.rect.midX + d * 0.42, y: title.rect.midY)
        }
        if title.text.lowercased().filter({ $0.isLetter }).hasSuffix("x") {
            return CGPoint(x: title.rect.maxX - title.rect.height * 0.5, y: title.rect.midY)
        }
        if let x = boxes.first(where: { $0.text.trimmingCharacters(in: .whitespaces).lowercased() == "x"
                                        && abs($0.rect.midY - title.rect.midY) < title.rect.height && $0.rect.midX > title.rect.maxX }) {
            return x.center
        }
        return CGPoint(x: title.rect.midX + title.rect.width * 3.04, y: title.rect.midY)
    }
}

/// When to read the chat for merchants during fishing (owner 2026-12-02 13:05): once each time the Fish
/// button comes back, i.e. between two minigames, instead of every 20 s while waiting for a bite.
public struct CatchPeekGate: Sendable {
    private var wasAtFishButton = false
    public init() {}
    public mutating func shouldPeek(atFishButton: Bool) -> Bool {
        defer { wasAtFishButton = atFishButton }
        return atFishButton && !wasAtFishButton
    }
}
