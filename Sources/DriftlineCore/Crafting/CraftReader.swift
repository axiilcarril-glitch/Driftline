import CoreGraphics
import Foundation

/// The "Add Ingredients" window that Open Recipe shows. Its red "Add Everything" is pressed only by
/// "Craft here" (owner 2026-12-24), never by the hourly check.
public struct CraftWindow: Equatable, Sendable {
    public var craft: CGPoint
    public var close: CGPoint
    public var everything: CGPoint
    public init(craft: CGPoint, close: CGPoint, everything: CGPoint) { self.craft = craft; self.close = close; self.everything = everything }
}

/// Jake's Workshop as read from a frame (owner's screenshots 2026-12-16). Points are normalized.
public struct CraftScreen: Equatable, Sendable {
    public var station = CraftStation.jake
    public var tabs: [CraftTab: CGPoint]
    public var search: CGPoint?
    public var close: CGPoint?
    /// The texts of the list on the right.
    public var entries: [TextBox]
    /// The chosen craft's name, top of the left panel.
    public var title: String?
    public var recipe: [CraftIngredient]
    public var auto: CGPoint?
    public var autoOn: Bool?
    public var openRecipe: CGPoint?
    public var window: CraftWindow?
    /// "You've crafted Fortune Potion I.": the name, while the game shows it.
    public var crafted: String?
    /// The game asks "Are you sure you want to add every unlocked aura and item you own in the recipe?".
    public var warning = false
    /// Recipe lines with a name or a count missing.
    public var unread = 0

    public init(tabs: [CraftTab: CGPoint], search: CGPoint?, close: CGPoint?, entries: [TextBox], title: String?,
                recipe: [CraftIngredient], auto: CGPoint?, autoOn: Bool?) {
        self.tabs = tabs; self.search = search; self.close = close; self.entries = entries; self.title = title
        self.recipe = recipe; self.auto = auto; self.autoOn = autoOn
    }
    public func entry(_ name: String) -> CGPoint? {
        let tile = PotionCatalog.tileName(name)
        let hits = entries.filter { CraftNames.same(Self.withoutTags($0.text), tile) }
        // The three Godly Potions have the same name: the text under it tells which.
        if tile != name {
            return hits.first { h in
                let under = entries.filter { $0.rect.midY > h.rect.midY && $0.rect.midY < h.rect.midY + 0.07 }.map(\.text).joined(separator: " ")
                return PotionCatalog.version(of: under) == name
            }?.center
        }
        return (hits.first ?? entries.first { CraftNames.looksLike($0.text, name) })?.center
    }
    /// "[Lantern] Frozen Lantern [Pocket]" → "Frozen Lantern". A name that is itself in brackets is kept.
    static func withoutTags(_ s: String) -> String {
        let t = s.replacingOccurrences(of: #"^\s*\[\s*\S+?\s*[\]1|]\s*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s*\[\s*\S+\s*[\]1|]?\s*$"#, with: "", options: .regularExpression)
        return CraftNames.fold(t).count >= 3 ? t : s
    }
}

public enum CraftObservation: Equatable, Sendable {
    case nothing
    case talk
    /// His dialog: [Open] [Who are you?] [Leave].
    case dialog(CGPoint)
    case workshop(CraftScreen)
    /// "Cauldron · Craft Potion", on F (owner 2026-12-16).
    case cauldron
}

public enum CraftReader {
    public static func observe(_ boxes: [TextBox], image: RGBAImage?, at station: CraftStation = .jake) -> CraftObservation {
        if let s = read(boxes, image: image) { return s.station == station ? .workshop(s) : .nothing }
        let f = boxes.map { (CraftNames.fold($0.text), $0) }
        if station == .cauldron {
            // Stella stands right beside it and her Talk doesn't open the menu: only the cauldron's own
            // button counts, and nothing of hers is ever answered (owner 2026-12-16).
            guard let craft = f.first(where: { $0.0 == "craftpatian" })?.1,
                  f.contains(where: { CraftNames.same($0.0, "cauldron") && abs($0.1.rect.midY - craft.rect.midY) < 0.05 && abs($0.1.rect.minX - craft.rect.minX) < 0.05 })
            else { return .nothing }
            return .cauldron
        }
        if let open = f.first(where: { $0.0 == "apen" })?.1, f.contains(where: { $0.0 == "leave" || $0.0 == "whaareyau" }) { return .dialog(open.center) }
        // "Jake" right above "Talk".
        if let talk = f.first(where: { $0.0 == "talk" })?.1,
           f.contains(where: { $0.0 == "jake" && abs($0.1.rect.midY - talk.rect.midY) < 0.06 && abs($0.1.rect.midX - talk.rect.midX) < 0.06 }) { return .talk }
        return .nothing
    }

    /// The menu, or nil when it isn't open. His sign reads "Jake's Workshop" too: the menu also has its tabs.
    public static func read(_ boxes: [TextBox], image: RGBAImage?) -> CraftScreen? {
        func fold(_ b: TextBox) -> String { CraftNames.fold(b.text) }
        guard let head = boxes.first(where: { fold($0).contains("warkshap") && $0.rect.midX > 0.6 }) else { return nil }
        let station = fold(head).contains("stell") ? CraftStation.cauldron : .jake
        var tabs: [CraftTab: CGPoint] = [:]
        for b in boxes where b.rect.midX > 0.6 && b.rect.midY > head.rect.midY && b.rect.midY < head.rect.midY + 0.07 {
            // "Aurol": the button's corner is read as a letter.
            for t in station.tabs where fold(b).hasPrefix(CraftNames.fold(t.label)) && fold(b).count <= t.label.count + 1 { tabs[t] = b.center }
        }
        guard tabs.count >= 2 else { return nil }

        let listX = head.rect.midX
        let search = CGPoint(x: listX + 0.01, y: head.rect.midY + 0.0745)
        let cross = boxes.first { ["x", "×"].contains($0.text.trimmingCharacters(in: .whitespaces).lowercased())
            && abs($0.rect.midY - head.rect.midY) < 0.02 && $0.rect.midX > listX }
        let close = cross?.center ?? CGPoint(x: listX + 0.1137, y: head.rect.midY - 0.001)
        let entries = boxes.filter { $0.rect.midX > 0.7 && $0.rect.midY > search.y + 0.012 }

        // Left panel.
        let left = boxes.filter { $0.rect.midX < 0.28 }
        let recipeTitle = left.first { fold($0) == "recipe" && $0.rect.midY > 0.5 }
        let open = left.first { reads($0, as: "apenrecipe") }
        var s = CraftScreen(tabs: tabs, search: search, close: close, entries: entries, title: nil, recipe: [], auto: nil, autoOn: nil)
        s.station = station
        s.openRecipe = open?.center
        s.title = left.filter { $0.rect.midY > 0.255 && $0.rect.midY < 0.30 && fold($0).count >= 3 }
            .min { $0.rect.minY < $1.rect.minY }?.text.trimmingCharacters(in: .whitespaces)

        if let top = recipeTitle?.rect.midY, let bottom = open?.rect.midY {
            let rows = left.filter { $0.rect.midY > top + 0.012 && $0.rect.midY < bottom - 0.03 }
            var counts: [(TextBox, String, (Int, Int))] = []   // box, the name read with it, have/need
            for b in rows { if let c = count(b.text) { counts.append((b, c.name, (c.have, c.need))) } }
            var names = rows.filter { count($0.text) == nil && fold($0).count >= 3 && $0.rect.midX < 0.2 }
            counts.sort { $0.0.rect.midY < $1.0.rect.midY }
            func cut(_ b: TextBox) -> Bool { b.rect.midY > bottom - 0.04 || b.rect.midY < top + 0.02 }   // half hidden by scrolling
            for (b, inline, n) in counts {
                if CraftNames.fold(inline).count >= 3 { s.recipe.append(CraftIngredient(name: CraftNames.ingredient(inline), have: n.0, need: n.1)); continue }
                if let i = names.indices.filter({ abs(names[$0].rect.midY - b.rect.midY) < 0.011 })
                    .min(by: { abs(names[$0].rect.midY - b.rect.midY) < abs(names[$1].rect.midY - b.rect.midY) }) {
                    s.recipe.append(CraftIngredient(name: CraftNames.ingredient(names.remove(at: i).text), have: n.0, need: n.1))
                } else if !cut(b) { s.unread += 1 }
            }
            s.unread += names.filter { !cut($0) }.count
        }

        if let open {
            // Auto sits on Open Recipe's row, at a fixed distance (its text is often misread: "Autn").
            let p = CGPoint(x: open.rect.midX + 0.1137, y: open.rect.midY)
            s.auto = p
            if let image { s.autoOn = isGreen(image, around: p) }
        }
        s.window = window(boxes)
        s.warning = isWarning(boxes)
        s.crafted = craftedName(boxes)
        return s
    }

    /// On, the button is filled in green (23, 64, 18); off, it is nearly black.
    static func isGreen(_ image: RGBAImage, around p: CGPoint) -> Bool {
        var r = 0, g = 0, b = 0, n = 0
        for dx in [-0.027, -0.023, 0.023, 0.027] { for dy in [-0.006, 0, 0.006] {
            let x = Int((p.x + dx) * Double(image.width)), y = Int((p.y + dy) * Double(image.height))
            guard x >= 0, y >= 0, x < image.width, y < image.height else { continue }
            let c = image[x, y]; r += c.r; g += c.g; b += c.b; n += 1
        } }
        return n > 0 && g > 40 * n && Double(g) > 1.6 * Double(r) && Double(g) > 1.6 * Double(b)
    }

    /// A button's words, up to two letters misread: "Ooen Recioe", "Add Evervthing" (owner's screenshots 2026-12-24).
    static func reads(_ b: TextBox, as word: String) -> Bool {
        let f = CraftNames.fold(b.text)
        return f.contains(word) || (abs(f.count - word.count) <= 1 && FishSaleConfig.distance(f, word) <= 2)
    }

    /// The green line at the bottom after a craft, "You've crafted Fortune Potion I." (owner's screenshot
    /// 2026-12-24). "Add everything completed.", at the same place, only says that button was pressed.
    public static func craftedName(_ boxes: [TextBox]) -> String? {
        for b in boxes where b.rect.midX > 0.35 && b.rect.midX < 0.65 && b.rect.midY > 0.75 {
            let words = b.text.split(separator: " ").map(String.init)
            guard let i = words.prefix(3).firstIndex(where: { FishSaleConfig.distance(CraftNames.fold($0), "crafted") <= 1 }),
                  i > 0, CraftNames.fold(words[0]).hasPrefix("yau") else { continue }
            let name = words[(i + 1)...].joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .,!"))
            guard CraftNames.fold(name).count >= 3 else { continue }
            return CraftCatalog.all.first { CraftNames.same($0, name) } ?? name
        }
        return nil
    }

    /// Found from its title, Add Everything or Craft, whichever is read: over a busy background the title
    /// wasn't, and Driftline kept pressing Open Recipe (owner's log 2026-12-24). They are at fixed distances.
    static func window(_ boxes: [TextBox]) -> CraftWindow? {
        guard !isWarning(boxes) else { return nil }
        let middle = boxes.filter { $0.rect.midX > 0.3 && $0.rect.midX < 0.7 }
        let head = middle.first { CraftNames.fold($0.text).contains("addingredient") }
        // Below the title, and never "Add everything completed." at the bottom of the screen.
        let row = middle.filter { b in head.map { b.rect.midY > $0.rect.midY && b.rect.midY < $0.rect.midY + 0.35 } ?? (b.rect.midY > 0.5 && b.rect.midY < 0.8) }
        let everything = row.first { reads($0, as: "addeverything") && $0.rect.midX < (head?.rect.midX ?? 0.5) - 0.03 }
        let craft = row.first { FishSaleConfig.distance(CraftNames.fold($0.text), "craft") <= 1 && $0.rect.midX > (head?.rect.midX ?? 0.5) + 0.03 }
        guard let button = everything ?? craft else { return nil }
        let x = head?.rect.midX ?? everything.map { $0.rect.midX + 0.0625 } ?? button.rect.midX - 0.0625
        let y = button.rect.midY, top = head?.rect.midY ?? y - 0.2635
        return CraftWindow(craft: CGPoint(x: x + 0.0625, y: y), close: CGPoint(x: x + 0.1185, y: top - 0.0005), everything: CGPoint(x: x - 0.0625, y: y))
    }

    /// "WARNING: Are you sure you want to add every unlocked aura and item you own in the recipe? This can't
    /// be reversed.", over the same window (owner's picture 2026-12-24).
    static func isWarning(_ boxes: [TextBox]) -> Bool {
        boxes.contains { b in
            guard b.rect.midX > 0.35, b.rect.midX < 0.65, b.rect.midY > 0.38, b.rect.midY < 0.65 else { return false }
            let f = CraftNames.fold(b.text)
            return ["warning", "areyausure", "cantbereversed", "dantshawthis"].contains { f.contains($0) }
        }
    }

    /// "(152 /152)", with the letters the font's digits are read as.
    static func count(_ text: String) -> (name: String, have: Int, need: Int)? {
        guard let r = text.range(of: #"[0-9OoDIl|SB][0-9OoDIl|SB,. ]*/\s*[0-9OoDIl|SB][0-9OoDIl|SB,. ]*\)?\s*$"#, options: .regularExpression) else { return nil }
        let parts = text[r].split(separator: "/").map { p -> Int? in
            let d = p.map { c -> Character in "OoD".contains(c) ? "0" : "Il|".contains(c) ? "1" : c == "S" ? "5" : c == "B" ? "8" : c }.filter(\.isNumber)
            return d.isEmpty || d.count > 9 ? nil : Int(String(d))
        }
        guard parts.count == 2, let have = parts[0], let need = parts[1], need > 0 else { return nil }
        return (String(text[..<r.lowerBound]).trimmingCharacters(in: CharacterSet(charactersIn: " (")), have, need)
    }
}
