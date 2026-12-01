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

/// One visit per appearance: after a merchant is handled, ignore it for `suppressSeconds`
/// (the arrival line stays in the chat while the merchant is there).
public struct MerchantWatch: Sendable {
    private let suppressSeconds: Double
    private var last: [Merchant: Double] = [:]
    private var seenLines = Set<String>()
    private var hasBaseline = false
    public init(suppressSeconds: Double = 180) { self.suppressSeconds = suppressSeconds }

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
        if let l = last[m], t - l < suppressSeconds { return false }
        last[m] = t
        return true
    }
}
