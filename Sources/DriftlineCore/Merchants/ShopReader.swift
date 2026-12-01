import CoreGraphics
import Foundation

/// Numbers as the game shows them: "559,887", "1.000", "(4,000 Coins)", "Stock Left: 25".
public enum NumberText {
    public static func parse(_ s: String) -> Int? {
        guard let r = s.range(of: #"[0-9][0-9.,]*"#, options: .regularExpression) else { return nil }
        let digits = s[r].filter(\.isNumber)
        guard !digits.isEmpty, digits.count <= 12 else { return nil }
        return Int(digits)
    }
}

/// The HUD counters at the bottom-left of the window; coins are the lowest one.
public enum HUD {
    public static func coins(texts: [TextBox]) -> Int? {
        texts.filter { $0.rect.minX < 0.25 && $0.rect.midY > 0.75 && NumberText.parse($0.text) != nil
                       && $0.text.trimmingCharacters(in: .whitespaces).allSatisfy { $0.isNumber || $0 == "," || $0 == "." } }
            .max { $0.rect.midY < $1.rect.midY }
            .flatMap { NumberText.parse($0.text) }
    }
}

public struct ShopScreen: Equatable, Sendable {
    public var merchant: Merchant
    public var selected: String
    public var stockLeft: Int?
    public var unitPrice: Int?
    /// The item buttons along the bottom, left to right.
    public var slots: [TextBox]
    public var purchase: CGPoint?
    public var quantityField: CGPoint?
    public var close: CGPoint?

    public init(merchant: Merchant, selected: String, stockLeft: Int?, unitPrice: Int?, slots: [TextBox],
                purchase: CGPoint?, quantityField: CGPoint?, close: CGPoint?) {
        self.merchant = merchant; self.selected = selected; self.stockLeft = stockLeft; self.unitPrice = unitPrice
        self.slots = slots; self.purchase = purchase; self.quantityField = quantityField; self.close = close
    }
}

/// Reads "<Name>'s Shop" from OCR boxes (normalized, top-left origin).
public enum ShopReader {
    static func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a") }

    public static func read(_ texts: [TextBox]) -> ShopScreen? {
        guard let title = texts.first(where: { fold($0.text).contains("shap") || fold($0.text).contains("shop") }),
              let merchant = Merchant.allCases.first(where: { fold(title.text).contains(fold($0.rawValue)) })
        else { return nil }
        let purchaseBox = texts.first { fold($0.text).contains("purchase far") || fold($0.text).contains("purchase for") }
        // "Name | Rarity": the line ending in a rarity word (OCR may read the "|" as I, l or drop it).
        let rarities = ["uncommon", "common", "rare", "epic", "legendary", "mythic", "exotic", "divine", "unique"]
        let selected: String = texts
            .filter { $0.rect.midY > title.rect.midY }
            .sorted { $0.rect.minY < $1.rect.minY }
            .compactMap { box -> String? in
                let lower = box.text.lowercased()
                guard let rarity = rarities.first(where: { lower.hasSuffix($0) }) else { return nil }
                var name = String(box.text.dropLast(rarity.count)).trimmingCharacters(in: .whitespaces)
                // Remove exactly one separator ("|", or "I"/"l" when OCR misreads it), keeping "Spoid I".
                if name.hasSuffix("|") { name.removeLast() }
                else if name.hasSuffix(" I") || name.hasSuffix(" l"),
                        !name.dropLast(2).hasSuffix(" I") && name.dropLast(2).last.map({ $0 != " " }) == true,
                        !["spoid", "potion i", "potion ii"].contains(where: { name.lowercased().dropLast(2).hasSuffix($0) }) {
                    name.removeLast(2)
                }
                name = name.trimmingCharacters(in: .whitespaces)
                return name.isEmpty ? nil : name
            }
            .first ?? ""
        let stock = texts.first { fold($0.text).contains("stack") || fold($0.text).contains("stock") }.flatMap { NumberText.parse($0.text) }

        // Slot buttons: the row just under the Purchase button.
        var slots: [TextBox] = []
        if let p = purchaseBox {
            let below = texts.filter { $0.rect.midY > p.rect.maxY && $0.rect.midY < p.rect.maxY + p.rect.height * 3 && !$0.text.isEmpty }
            if let rowY = below.map(\.rect.midY).min() {
                slots = below.filter { abs($0.rect.midY - rowY) < p.rect.height * 0.6 }.sorted { $0.rect.minX < $1.rect.minX }
            }
        }
        // Quantity field: left of "Set to Max" on the same row.
        let setMax = texts.first { fold($0.text).contains("set ta max") || fold($0.text).contains("set to max") }
        let quantity = setMax.map { CGPoint(x: $0.rect.minX - $0.rect.width * 0.9, y: $0.rect.midY) }
        // Close cross: an "X" box on the title row, else the window's right edge (end of the slot row).
        let xBox = texts.first { ["x", "×"].contains($0.text.trimmingCharacters(in: .whitespaces).lowercased()) && abs($0.rect.midY - title.rect.midY) < title.rect.height * 1.5 }
        let close = xBox?.center ?? slots.last.map { CGPoint(x: $0.rect.maxX - 0.005, y: title.rect.midY) }

        return ShopScreen(merchant: merchant, selected: selected, stockLeft: stock,
                          unitPrice: purchaseBox.flatMap { NumberText.parse($0.text) },
                          slots: slots, purchase: purchaseBox?.center, quantityField: quantity, close: close)
    }
}

/// The merchant's talk dialog: Open / Who are you? / Leave.
public enum DialogReader {
    public static func openButton(_ texts: [TextBox]) -> CGPoint? {
        texts.first { $0.text.trimmingCharacters(in: .whitespaces).lowercased() == "open" }?.center
    }
}
