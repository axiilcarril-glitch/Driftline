import CoreGraphics
import Foundation

public enum FishingScreen: Equatable, Sendable {
    case castPrompt(fishButton: CGPoint)
    case waiting
    case bite
    case reeling
    case result(item: String)
    /// "Fishing Failed" window (the fish got away). Close it and fish again.
    case failed
    case unknown
}

/// Decides which fishing screen is showing from the text on screen and the reel-bar reading.
public enum FishingScreenClassifier {
    public static func classify(texts: [TextBox], reel: ReelReading?) -> FishingScreen {
        func has(_ s: String) -> Bool { texts.contains { $0.text.range(of: s, options: .caseInsensitive) != nil } }

        // The game's font makes OCR read "a" as "o" ("Reody!", "Locotion"), so match both.
        // "Ready!" on its own line; the HUD under Roll also says "x6 Luck Ready", which is not a bite.
        let readyAlone = texts.contains {
            let t = $0.text.trimmingCharacters(in: .whitespaces).lowercased()
            // Ignore the HUD at the very bottom of the window (under the Roll button).
            return ["ready!", "reody!", "ready", "reody", "ready!!"].contains(t) && $0.rect.midY < 0.88
        }
        if readyAlone || has("promising") || has("nromisin") { return .bite }
        if has("Touch Screen") || has("to Reel") { return .reeling }
        // A bar shape alone can be scenery (tiled walls and floors): the real minigame always shows
        // "Click / Touch Screen to Reel" under it, matched above (owner 13:31).
        if let got = texts.first(where: { $0.text.range(of: "You've got", options: .caseInsensitive) != nil
                                        || $0.text.range(of: "You’ve got", options: .caseInsensitive) != nil }) {
            var item = got.text
            if let r = item.range(of: "got ", options: .caseInsensitive) { item = String(item[r.upperBound...]) }
            item = item.trimmingCharacters(in: CharacterSet(charactersIn: ".…! ").union(.whitespaces))
            return .result(item: item)
        }
        if has("Fish Caught") || has("Fish Cought") { return .result(item: "") }
        // The panel title can be misread ("Fismng"): the exact "Fish" button plus the
        // "… Island" location line is enough to know it's the cast prompt.
        if (has("Island") || has("Islond")), let fish = texts.first(where: {
            $0.text.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare("Fish") == .orderedSame }) {
            return .castPrompt(fishButton: fish.center)
        }
        if has("Fishing Failed") || has("Fishing Foiled") || has("fish is gone") { return .failed }
        if has("Fishing") {
            if let fish = texts.first(where: { $0.text.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare("Fish") == .orderedSame }) {
                return .castPrompt(fishButton: fish.center)
            }
            if has("Exit") { return .waiting }
        }
        return .unknown
    }
}

extension FishingScreenClassifier {
    /// Where the result window's close cross is: its top-right corner, just right of and above the
    /// "Fish Caught...?" title (measured on the owner's recording).
    public static func closeButton(texts: [TextBox]) -> CGPoint? {
        let titles = ["Fish Caught", "Fish Cought", "Fishing Failed", "Fishing Foiled"]
        guard let t = texts.first(where: { box in titles.contains { box.text.range(of: $0, options: .caseInsensitive) != nil } })
        else { return nil }
        // The cross read on its own, on the title's row and just right of it: click it directly.
        if let x = texts.first(where: { b in ["x", "×", "✕"].contains(b.text.trimmingCharacters(in: .whitespaces).lowercased())
                                         && b.rect.minX >= t.rect.maxX - 0.005 && b.rect.minX - t.rect.maxX < t.rect.width * 0.5
                                         && abs(b.rect.midY - t.rect.midY) < t.rect.height * 1.5 }) {
            return x.center
        }
        // OCR may read the title together with its cross ("Fish Cought...? x"): the cross is then the
        // top-right corner of that box (owner's screenshot 2026-12-01 12:29).
        let raw = t.text.trimmingCharacters(in: .whitespaces).lowercased()
        if raw.hasSuffix("x") || raw.hasSuffix("×") {
            return CGPoint(x: t.rect.maxX - t.rect.height * 0.17, y: t.rect.minY + t.rect.height * 0.24)
        }
        // The cross sits at the window's top-right corner: ~0.6 title-widths right of the title's
        // centre, slightly above it (measured on both the "caught" and the "failed" windows).
        return CGPoint(x: t.rect.midX + t.rect.width * 0.6, y: t.rect.midY - t.rect.height * 0.55)
    }
}

extension FishingScreen {
    /// True when the fishing panel (in any state) is on screen, i.e. the character is at the spot.
    public var isAtFishingSpot: Bool { self != .unknown }
}

extension FishingScreenClassifier {
    /// The "Exit" button of the waiting panel. The Merchant Controller doesn't work while fishing
    /// (owner), so Driftline clicks it before teleporting. Only a short word counts ("Exit", or an
    /// OCR misread such as "Еxi"), never a chat line that merely contains "exit".
    public static func exitButton(texts: [TextBox]) -> CGPoint? {
        texts.first { box in
            let w = box.text.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "е", with: "e")
            return w.count <= 5 && (w.hasPrefix("exi") || w == "exit")
        }?.center
    }
}

extension FishingScreenClassifier {
    /// The game's warning when the fish inventory is full: "Cannot Fish — You do not have enough
    /// inventory space." (owner's screenshot 2026-12-01). Casting does nothing until fish are sold.
    public static func isInventoryFull(texts: [TextBox]) -> Bool {
        texts.contains { box in
            let f = box.text.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter }
            return f.contains("cannatfish") || f.contains("enaughinventary")
        }
    }
}

extension FishingScreen {
    /// Back at a fishing spot: the Fishing panel itself (Fish button, or waiting for a bite).
    /// Anything else (a "minigame" or result seen in scenery) doesn't prove it (owner 13:31).
    public var isFishingPanel: Bool {
        switch self {
        case .castPrompt, .waiting: true
        default: false
        }
    }
}
