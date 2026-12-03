import CoreGraphics

/// The "Aura Collections [Exit]" screen that the left menu's Collection icon opens (owner's screenshot
/// 2026-12-03). It hides the left menu, so it is closed with its [Exit], at the right end of the title.
public struct CollectionScreen: Equatable, Sendable {
    public var isOpen: Bool
    public var exit: CGPoint?

    static func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a").filter(\.isLetter) }

    public static func read(_ boxes: [TextBox]) -> CollectionScreen {
        // "Aura Collections" (the game font reads "Auro"), in one box with "[Exit]" or on its own.
        guard let title = boxes.first(where: { fold($0.text).contains("auracallectians") }) else {
            return CollectionScreen(isOpen: false, exit: nil)
        }
        let line = max(title.rect.height, 0.02)
        if let e = boxes.first(where: { fold($0.text) == "exit" && abs($0.rect.midY - title.rect.midY) < line }) {
            return CollectionScreen(isOpen: true, exit: CGPoint(x: e.rect.midX, y: e.rect.midY))
        }
        // [Exit] read as part of the title: its last 15 % or so.
        let inTitle = fold(title.text).hasSuffix("exit")
        let x = inTitle ? title.rect.maxX - title.rect.width * 0.09 : title.rect.maxX + line * 1.5
        return CollectionScreen(isOpen: true, exit: CGPoint(x: x, y: title.rect.midY))
    }
}
