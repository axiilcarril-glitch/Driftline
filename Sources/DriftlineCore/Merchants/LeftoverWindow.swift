import CoreGraphics
import Foundation

/// A window left open in front of the game (owner 2026-12-02 10:14: after a Mari visit the inventory
/// and Mari's dialog stayed open; the Fish button did nothing for 20 minutes and the run ended).
public enum LeftoverWindow: Equatable {
    /// A merchant's talk dialog (Open / Who are you? / Leave): click Leave.
    case merchantDialog(leave: CGPoint)
    /// The inventory: click its X.
    case inventory(close: CGPoint)
    /// Jester's Item Exchanger: click its close cross.
    case exchanger(close: CGPoint)
    /// A "Fish Caught" or "Fishing Failed" window left open: it hides the Fish button (owner 2026-12-03).
    case fishResult(close: CGPoint)
    /// Collection's "Aura Collections [Exit]" screen left open: click [Exit].
    case collection(exit: CGPoint)
    /// The Daily Rewards panel: Claim, then its X (owner 2026-12-11).
    case dailyRewards(DailyRewards)
    /// Jake's Workshop menu (owner 2026-12-15): click its cross.
    case workshop(close: CGPoint)

    public static func find(_ boxes: [TextBox]) -> LeftoverWindow? {
        func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter } }
        if let d = DailyRewards.read(boxes) { return .dailyRewards(d) }
        if let w = CraftReader.read(boxes, image: nil), let x = w.window?.close ?? w.close { return .workshop(close: x) }
        // Leave only counts next to the dialog's other buttons or its "Click to skip." line.
        // Folded, so "Open" is "apen" (it used to say "open", which never matched).
        let dialog = boxes.contains { ["apen", "whaareyau", "clicktaskip"].contains(fold($0.text)) }
        if dialog, let leave = boxes.first(where: { fold($0.text) == "leave" || fold($0.text) == "leove" }) {
            return .merchantDialog(leave: leave.center)
        }
        if let ex = ExchangeReader.read(boxes), let x = ex.close { return .exchanger(close: x) }
        if InventoryReader.isOpen(boxes), let x = InventoryReader.closeButton(boxes) { return .inventory(close: x) }
        if let x = FishingScreenClassifier.closeButton(texts: boxes) { return .fishResult(close: x) }
        if case let c = CollectionScreen.read(boxes), c.isOpen, let e = c.exit { return .collection(exit: e) }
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

/// Closing leftover windows (owner 2026-12-03): a merchant's dialog comes back a moment after its
/// shop closes, so one clear look isn't enough. Done after two clear looks in a row; gives up after
/// 8 windows closed, so it never loops forever.
public struct LeftoverSweep {
    public enum Step: Equatable { case close, lookAgain, done, gaveUp }
    private var clearInARow = 0, closes = 0
    public init() {}
    public mutating func next(clear: Bool) -> Step {
        if clear {
            clearInARow += 1
            return clearInARow >= 2 ? .done : .lookAgain
        }
        clearInARow = 0
        closes += 1
        return closes > 8 ? .gaveUp : .close
    }
}
