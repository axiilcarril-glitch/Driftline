import CoreGraphics
import Foundation

public enum Merchant: String, Codable, CaseIterable, Sendable {
    case mari = "Mari"
    case jester = "Jester"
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
                let name = m.rawValue.lowercased().replacingOccurrences(of: "o", with: "a")
                if t.contains(name), !found.contains(m) { found.append(m) }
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
    private var seenLines = Set<String>()
    private var hasStart = false
    public init(suppressSeconds: Double = 900) { self.suppressSeconds = suppressSeconds }

    public func isCoolingDown(at t: Double) -> Bool { pauseFrom.map { t - $0 < suppressSeconds } ?? false }

    /// The merchant's own timer: the next one can't come before 15 min after this one leaves.
    public mutating func merchantLeaves(inSeconds s: Int, at t: Double) { pauseFrom = t + Double(s) }

    static func key(_ line: String) -> String { line.lowercased().filter { $0.isLetter } }
    static func isAnnouncement(_ line: String) -> Bool { !MerchantChat.arrivals(in: [line]).isEmpty }

    /// Merchants that just arrived, from the chat lines in reading order (oldest first).
    public mutating func newArrivals(in lines: [String], at t: Double) -> [Merchant] {
        guard !isCoolingDown(at: t) else { return [] }
        let announcements = lines.filter(Self.isAnnouncement)
        let fresh: [String]
        if !hasStart {
            hasStart = true
            fresh = lines.last.map { Self.isAnnouncement($0) ? [$0] : [] } ?? []
        } else {
            fresh = announcements.filter { !seenLines.contains(Self.key($0)) }
        }
        seenLines.formUnion(announcements.map(Self.key))
        let found = MerchantChat.arrivals(in: fresh)
        if !found.isEmpty { pauseFrom = t }
        return found
    }

    /// The visit happened: drop the starting point and seen lines (same text will mean a new merchant).
    public mutating func visitDone() { seenLines = [] }

    /// Teleported but no merchant there: no pause; the lines already read stay ignored.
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
