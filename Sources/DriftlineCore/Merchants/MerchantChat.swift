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

/// One visit per appearance. Merchants come back at least 15 min after the previous one leaves
/// (wiki: 15, 30 or 45 min; each stays ~3 min), so after any merchant nothing is checked for 15 min.
public struct MerchantWatch: Sendable {
    private let suppressSeconds: Double
    private var lastAny: Double?
    private var last: [Merchant: Double] = [:]
    private var seenLines = Set<String>()
    private var hasBaseline = false
    public init(suppressSeconds: Double = 900) { self.suppressSeconds = suppressSeconds }

    public func isCoolingDown(at t: Double) -> Bool { lastAny.map { t - $0 < suppressSeconds } ?? false }

    /// The merchant's own timer: the next one can't come before 15 min after this one leaves.
    public mutating func merchantLeaves(inSeconds s: Int, at t: Double) { lastAny = t + Double(s) }

    /// Arrivals among chat lines Driftline hasn't seen before. The first read (at Start) only records
    /// what is already in the chat history, so an old announcement never triggers a visit.
    public mutating func newArrivals(in lines: [String], at t: Double) -> [Merchant] {
        let announcements = lines.filter { !MerchantChat.arrivals(in: [$0]).isEmpty }
        let keys = announcements.map { $0.lowercased().filter { $0.isLetter } }
        defer { seenLines.formUnion(keys); hasBaseline = true }
        guard hasBaseline else { return [] }
        let fresh = zip(announcements, keys).filter { !seenLines.contains($0.1) }.map(\.0)
        return MerchantChat.arrivals(in: fresh).filter { shouldHandle($0, at: t) }
    }

    public mutating func shouldHandle(_ m: Merchant, at t: Double) -> Bool {
        if isCoolingDown(at: t) { return false }
        last[m] = t
        lastAny = t
        return true
    }
}
