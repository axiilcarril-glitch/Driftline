import CoreGraphics
import Foundation

/// An aura announced in the chat's Server tab: "Name(@user) HAS FOUND Comet, CHANCE OF 1 IN 120,000!"
/// (owner's screenshot 2026-12-02).
public struct AuraFound: Equatable, Sendable {
    public var player: String
    public var aura: String
    public var rarity: Int
    public init(player: String, aura: String, rarity: Int) { self.player = player; self.aura = aura; self.rarity = rarity }
    /// Same message despite OCR slips (o/a, spaces, punctuation).
    var key: String {
        func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter } }
        return fold(player) + "|" + fold(aura) + "|" + String(rarity)
    }
}

/// Reads the chat's Server tab.
public enum ServerFeed {
    /// A chat tab ("here", "global", "friends", "server") from the tab row.
    public static func tab(_ name: String, in boxes: [TextBox]) -> CGPoint? {
        boxes.first { box in
            let f = box.text.lowercased().filter { $0.isLetter }
            return box.rect.minX < 0.4 && (name == "server" ? f.hasPrefix("server") : f == name)
        }?.center
    }

    private static let pattern = try! NSRegularExpression(
        pattern: #"(?:([A-Za-z0-9_]+)\s*\(\s*@[^)]*\)\s*)?h[a4]s\s*f[o0a]und\s+(.+?)\s*,?\s*chance\s*[o0a]f\s*[1il|]\s*[il|1]n\s*([0-9][0-9,. ]*[0-9])"#,
        options: [.caseInsensitive])

    /// The auras in view, oldest (top) first. Only the chat's column is read; a message cut off at the
    /// top (no "HAS FOUND" line) is left out.
    public static func auras(_ boxes: [TextBox]) -> [AuraFound] {
        let chat = boxes.filter { $0.rect.minX < 0.3 }
        let text = MerchantChat.lines(chat).joined(separator: " ")
        let ns = text as NSString
        return pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            func group(_ i: Int) -> String { m.range(at: i).location == NSNotFound ? "" : ns.substring(with: m.range(at: i)) }
            guard let rarity = Int(group(3).filter(\.isNumber)), rarity > 0 else { return nil }
            let aura = group(2).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            guard !aura.isEmpty else { return nil }
            return AuraFound(player: group(1), aura: aura, rarity: rarity)
        }
    }
}

/// The last messages already handled. Each look sends only what is below them, then they move down
/// (owner 2026-12-02). The first look only sets the bookmark, so old auras aren't sent again.
public struct AuraBookmark: Sendable {
    private var tail: [String]?
    public init() {}

    public mutating func newer(_ list: [AuraFound]) -> [AuraFound] {
        guard !list.isEmpty else { return [] }   // unreadable chat: keep the bookmark
        let keys = list.map(\.key)
        defer { tail = Array(keys.suffix(3)) }
        guard let tail, !tail.isEmpty else { return [] }
        // The lowest place where the bookmark's last messages show up again.
        for i in stride(from: keys.count - 1, through: 0, by: -1) {
            let k = min(tail.count, i + 1)
            if Array(keys[(i - k + 1)...i]) == Array(tail.suffix(k)) { return Array(list[(i + 1)...]) }
        }
        return list   // the bookmark scrolled away: everything in view is new
    }
}
