import CoreGraphics
import Foundation

/// A window left open in front of the game (owner 2026-12-02 10:14: after a Mari visit the inventory
/// and Mari's dialog stayed open; the Fish button did nothing for 20 minutes and the run ended).
public enum LeftoverWindow: Equatable {
    /// A merchant's talk dialog (Open / Who are you? / Leave): click Leave.
    case merchantDialog(leave: CGPoint)
    /// The inventory: click its X.
    case inventory(close: CGPoint)

    public static func find(_ boxes: [TextBox]) -> LeftoverWindow? {
        func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter } }
        // Leave only counts next to the dialog's other buttons or its "Click to skip." line.
        let dialog = boxes.contains { ["open", "whaareyau", "clicktaskip"].contains(fold($0.text)) }
        if dialog, let leave = boxes.first(where: { fold($0.text) == "leave" || fold($0.text) == "leove" }) {
            return .merchantDialog(leave: leave.center)
        }
        if InventoryReader.isOpen(boxes), let x = InventoryReader.closeButton(boxes) { return .inventory(close: x) }
        return nil
    }
}

/// Counts Fish clicks that didn't cast. Three in a row: something is in the way.
public struct CastWatch {
    private var clicks = 0
    public init() {}
    /// Call on each Fish click; true once three in a row did nothing (then counts again from zero).
    public mutating func cast() -> Bool {
        clicks += 1
        if clicks >= 3 { clicks = 0; return true }
        return false
    }
    /// The line went out (or any other screen than the Fish button): start over.
    public mutating func progressed() { clicks = 0 }
}
