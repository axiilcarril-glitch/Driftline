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
    /// The counters at the bottom-left, top to bottom.
    /// A counter's number. OCR reads each counter's icon as a symbol in front ("© 594,688", "(₩ 23,165",
    /// owner's HUD 2026-12-06), or as one capital letter; "v5.108" (the game version) is no counter.
    static func counterNumber(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard let first = t.firstIndex(where: \.isNumber) else { return nil }
        let icon = t[..<first].trimmingCharacters(in: .whitespaces)
        let iconOK = icon.count <= 2 && (icon.allSatisfy { !$0.isLetter && !$0.isNumber } || (icon.count == 1 && icon.first!.isUppercase))
        let digits = t[first...]
        guard iconOK, digits.allSatisfy({ $0.isNumber || $0 == "," || $0 == "." }) else { return nil }
        return String(digits)
    }
    private static func counters(_ texts: [TextBox]) -> [TextBox] {
        texts.filter { $0.rect.minX < 0.25 && $0.rect.midY > 0.75 && counterNumber($0.text).flatMap(NumberText.parse) != nil }
            .sorted { $0.rect.midY < $1.rect.midY }
    }
    public static func coins(texts: [TextBox]) -> Int? {
        counters(texts).last.flatMap { counterNumber($0.text).flatMap(NumberText.parse) }
    }
    /// Jester's Dark Points: the counter just above the coins, with the purple P (owner's HUD 2026-12-03).
    public static func darkPoints(texts: [TextBox]) -> Int? {
        // All three counters must show; otherwise the one above the coins may be another (review 2026-12-03).
        let c = counters(texts)
        return c.count >= 3 ? counterNumber(c[c.count - 2].text).flatMap(NumberText.parse) : nil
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
        var selected: String = texts
            .filter { $0.rect.midY > title.rect.midY }
            .sorted { $0.rect.minY < $1.rect.minY }
            .compactMap { box -> String? in
                // Folded like the rest: the game font's "a" reads as "o" ("Rore", "Legendory").
                let lower = fold(box.text)
                guard let rarity = rarities.first(where: { lower.hasSuffix(fold($0)) }) else { return nil }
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
        // Lucky Penny's name was never read (owner's logs 2026-12-13): a rarity we don't know. Then the
        // line that is exactly one of the shop's items, a separator and one word.
        if selected.isEmpty, let p = purchaseBox {
            let lines = texts.filter { $0.rect.midY > title.rect.midY && $0.rect.midY < p.rect.midY }.sorted { $0.rect.minY < $1.rect.minY }
            for line in lines {
                let parts = line.text.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                guard parts.count == 2, parts[1].count >= 4, parts[1].allSatisfy(\.isLetter),
                      slots.contains(where: { fold($0.text) == fold(parts[0]) }) else { continue }
                selected = parts[0]; break
            }
        }
        // Quantity field: left of "Set to Max" on the same row.
        let setMax = texts.first { fold($0.text).contains("set ta max") || fold($0.text).contains("set to max") }
        let quantity = setMax.map { CGPoint(x: $0.rect.minX - $0.rect.width * 0.9, y: $0.rect.midY) }
        // Close cross: an "X" box on the title row, else its place in the window. The title and the Purchase text
        // are centred on fixed places, so the X is always 2.825 times their distance right of the title. (It was
        // guessed from the end of the last item's name: with a short one, "Gear B", the click missed the X for
        // 90 seconds, owner's logs 2026-12-25.)
        let xBox = texts.first { ["x", "×"].contains($0.text.trimmingCharacters(in: .whitespaces).lowercased()) && abs($0.rect.midY - title.rect.midY) < title.rect.height * 1.5 }
        let close = xBox?.center ?? purchaseBox.map {
            CGPoint(x: min(0.995, title.rect.midX + (title.rect.midX - $0.rect.midX) * 2.825), y: title.rect.midY)
        }

        return ShopScreen(merchant: merchant, selected: selected, stockLeft: stock,
                          unitPrice: purchaseBox.flatMap { NumberText.parse($0.text) },
                          slots: slots, purchase: purchaseBox?.center, quantityField: quantity, close: close)
    }
}

/// The merchant's talk dialog: Open / Who are you? / Leave (Jester adds Exchange).
public enum DialogReader {
    public static func openButton(_ texts: [TextBox]) -> CGPoint? {
        texts.first { $0.text.trimmingCharacters(in: .whitespaces).lowercased() == "open" }?.center
    }
    /// Jester's "Exchange" button, only next to the dialog's Open button.
    public static func exchangeButton(_ texts: [TextBox]) -> CGPoint? {
        guard openButton(texts) != nil else { return nil }
        return texts.first { ExchangeReader.fold($0.text) == "exchange" }?.center
    }
}

/// Jester's "Item Exchanger" (wiki picture JesterUi2): the selected item, a quantity box with
/// "Set to Max", the points in total, the Exchange button, and the item row under it.
public struct ExchangeScreen: Equatable, Sendable {
    public var selected: String
    public var quantity: Int?
    public var quantityField: CGPoint?
    public var setMax: CGPoint?
    public var exchange: CGPoint?
    public var slots: [TextBox]
    public var close: CGPoint?
    /// Another likely place for the X when it isn't read: tried every other click.
    public var otherClose: CGPoint?
}

public enum ExchangeReader {
    /// Letters only, o folded to a (the game font).
    public static func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter } }

    public static func read(_ texts: [TextBox]) -> ExchangeScreen? {
        guard let title = texts.first(where: { fold($0.text).contains("itemexchanger") || fold($0.text) == "exchanger" }) else { return nil }
        let setMax = texts.first { fold($0.text) == "settamax" }
        let button = texts.first { fold($0.text) == "exchange" && $0.rect.midY > title.rect.maxY }
        // The quantity: the plain number on the Set to Max row, left of it.
        let rowY = setMax?.rect.midY
        // Never a number that belongs to "x18 Points in Total", even read in pieces (review 2026-12-03).
        let total = rowY.flatMap { y in texts.first { abs($0.rect.midY - y) < 0.02 && (fold($0.text).contains("paints") || fold($0.text).contains("total")) } }
        let limit = min(setMax?.rect.minX ?? 1, (total?.rect.minX ?? 1) - 0.03)
        let qtyBox = rowY.flatMap { y in
            texts.filter { abs($0.rect.midY - y) < 0.02 && $0.rect.maxX <= limit
                && $0.text.trimmingCharacters(in: .whitespaces).allSatisfy { $0.isNumber || $0 == "," } && NumberText.parse($0.text) != nil }
                .min { $0.rect.minX < $1.rect.minX }
        }
        let field = qtyBox?.center ?? setMax.map { CGPoint(x: $0.rect.minX - $0.rect.width * 1.5, y: $0.rect.midY) }
        // The selected item: the first line under the title, above the quantity row.
        let selected = texts
            .filter { $0.rect.minY > title.rect.maxY && $0.rect.midY < (rowY ?? 1) - 0.03 && !fold($0.text).isEmpty }
            .min { $0.rect.minY < $1.rect.minY }?.text.trimmingCharacters(in: .whitespaces) ?? ""
        var slots: [TextBox] = []
        if let b = button {
            let below = texts.filter { $0.rect.midY > b.rect.maxY && $0.rect.midY < b.rect.maxY + b.rect.height * 4 && !$0.text.isEmpty }
            if let y = below.map(\.rect.midY).min() {
                slots = below.filter { abs($0.rect.midY - y) < b.rect.height * 0.6 }.sorted { $0.rect.minX < $1.rect.minX }
            }
        }
        let xBox = texts.first { ["x", "×"].contains($0.text.trimmingCharacters(in: .whitespaces).lowercased()) && abs($0.rect.midY - title.rect.midY) < title.rect.height * 1.5 }
        let close = xBox?.center ?? slots.last.map { CGPoint(x: $0.rect.maxX - 0.005, y: title.rect.midY) }
        // Placed as in the shops: the X is 2.447 item widths right of the title (owner's logs 2026-12-25).
        let pitch = zip(slots, slots.dropFirst()).map { $1.rect.midX - $0.rect.midX }.min()
        let other = xBox == nil ? pitch.map { CGPoint(x: min(0.995, title.rect.midX + $0 * 2.447), y: title.rect.midY) } : nil
        return ExchangeScreen(selected: selected, quantity: qtyBox.flatMap { NumberText.parse($0.text) }, quantityField: field,
                              setMax: setMax?.center, exchange: button?.center, slots: slots, close: close, otherClose: other)
    }
}
