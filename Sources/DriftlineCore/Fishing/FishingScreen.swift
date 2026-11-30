import CoreGraphics
import Foundation

public enum FishingScreen: Equatable, Sendable {
    case castPrompt(fishButton: CGPoint)
    case waiting
    case bite
    case reeling
    case result(item: String)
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
            return ["ready!", "reody!", "ready", "reody", "ready!!"].contains(t)
        }
        if readyAlone || has("promising") || has("nromisin") { return .bite }
        if has("Touch Screen") || has("to Reel") { return .reeling }
        if reel != nil && !has("Fishing") { return .reeling }
        if let got = texts.first(where: { $0.text.range(of: "You've got", options: .caseInsensitive) != nil
                                        || $0.text.range(of: "You’ve got", options: .caseInsensitive) != nil }) {
            var item = got.text
            if let r = item.range(of: "got ", options: .caseInsensitive) { item = String(item[r.upperBound...]) }
            item = item.trimmingCharacters(in: CharacterSet(charactersIn: ".…! ").union(.whitespaces))
            return .result(item: item)
        }
        if has("Fish Caught") || has("Fish Cought") { return .result(item: "") }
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
        guard let t = texts.first(where: { $0.text.range(of: "Fish Caught", options: .caseInsensitive) != nil
                                           || $0.text.range(of: "Fish Cought", options: .caseInsensitive) != nil }) else { return nil }
        return CGPoint(x: t.rect.maxX + t.rect.width * 0.08, y: t.rect.midY - t.rect.height * 0.75)
    }
}

extension FishingScreen {
    /// True when the fishing panel (in any state) is on screen, i.e. the character is at the spot.
    public var isAtFishingSpot: Bool { self != .unknown }
}
