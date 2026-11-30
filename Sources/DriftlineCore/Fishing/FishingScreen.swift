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

        if has("Ready") || has("promising") { return .bite }
        if reel != nil && (has("Reel") || !has("Fishing")) { return .reeling }
        if let got = texts.first(where: { $0.text.range(of: "You've got", options: .caseInsensitive) != nil
                                        || $0.text.range(of: "You’ve got", options: .caseInsensitive) != nil }) {
            var item = got.text
            if let r = item.range(of: "got ", options: .caseInsensitive) { item = String(item[r.upperBound...]) }
            item = item.trimmingCharacters(in: CharacterSet(charactersIn: ".…! ").union(.whitespaces))
            return .result(item: item)
        }
        if has("Fishing") {
            if let fish = texts.first(where: { $0.text.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare("Fish") == .orderedSame }) {
                return .castPrompt(fishButton: fish.center)
            }
            if has("Exit") { return .waiting }
        }
        return .unknown
    }
}

extension FishingScreen {
    /// True when the fishing panel (in any state) is on screen, i.e. the character is at the spot.
    public var isAtFishingSpot: Bool { self != .unknown }
}
