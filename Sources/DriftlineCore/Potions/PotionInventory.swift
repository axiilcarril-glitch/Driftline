import CoreGraphics
import Foundation

/// One result tile in the inventory search: its name (read on the enlarged tile) and stock ("x3").
public struct PotionTile: Equatable, Sendable {
    public var name: String
    public var count: Int
    public var center: CGPoint
    public init(name: String, count: Int, center: CGPoint) { self.name = name; self.count = count; self.center = center }
}

/// The inventory as the potion popper sees it. Points are normalized to the Roblox window.
public struct PotionScreen: Equatable, Sendable {
    public var isOpen: Bool
    public var itemsActive: Bool
    public var itemsTab: CGPoint?
    public var search: CGPoint?
    public var tiles: [PotionTile]
    /// Description of the selected item (left panel), to confirm a click changed the selection.
    public var description: String
    public var use: CGPoint?
    public var quantity: CGPoint?

    public init(isOpen: Bool, itemsActive: Bool, itemsTab: CGPoint?, search: CGPoint?, tiles: [PotionTile],
                description: String, use: CGPoint?, quantity: CGPoint?) {
        self.isOpen = isOpen; self.itemsActive = itemsActive; self.itemsTab = itemsTab; self.search = search
        self.tiles = tiles; self.description = description; self.use = use; self.quantity = quantity
    }

    /// Potion descriptions talk about luck or rolls; the Merchant Teleporter's doesn't.
    public var selectedLooksLikePotion: Bool { Self.looksLikePotion(description) }
    static func looksLikePotion(_ d: String) -> Bool {
        let f = PotionCatalog.fold(d)
        return f.contains("luck") || f.contains("rall")
    }
}

/// Reads the inventory from a frame of the Roblox window (owner's screenshots 2026-12-01).
/// Tile names are too small for OCR on the full frame, so each tile is cut out and read alone.
public enum PotionInventoryReader {
    public static func read(_ image: CGImage) throws -> PotionScreen {
        let boxes = try TextReader.read(image)
        let aspect = Double(image.width) / Double(image.height)
        var screen = layout(boxes, aspect: aspect)
        guard screen.isOpen, let geo = geometry(boxes, aspect: aspect) else { return screen }

        // Tiles: found by their stock label "x3"; if none was read, try the first slot.
        var centers = countBoxes(boxes, geo).map { tileCenter(fromCount: $0, geo) }
        if centers.isEmpty { centers = [CGPoint(x: geo.gearsX - 0.268 * geo.d, y: geo.tabsY + 0.415 * geo.d * aspect)] }
        for c in centers {
            let r = CGRect(x: c.x - 0.15 * geo.d, y: c.y - 0.15 * geo.d * aspect, width: 0.3 * geo.d, height: 0.3 * geo.d * aspect)
            guard let crop = image.cropping(to: CGRect(x: r.minX * Double(image.width), y: r.minY * Double(image.height),
                                                       width: r.width * Double(image.width), height: r.height * Double(image.height))),
                  let tile = tile(in: try TextReader.read(crop), center: c) else { continue }
            screen.tiles.append(tile)
        }
        if !screen.tiles.isEmpty { screen.itemsActive = true }
        return screen
    }

    struct Geometry { var gearsX: Double; var itemsX: Double; var tabsY: Double; var d: Double; var aspect: Double; var gearsMinX: Double }

    static func geometry(_ boxes: [TextBox], aspect: Double) -> Geometry? {
        guard let title = InventoryReader.title(boxes),
              let gears = boxes.first(where: { PotionCatalog.fold($0.text) == "gears" && $0.rect.minY > title.rect.maxY }),
              let items = boxes.first(where: { PotionCatalog.fold($0.text) == "items" && abs($0.rect.midY - gears.rect.midY) < gears.rect.height })
        else { return nil }
        return Geometry(gearsX: gears.rect.midX, itemsX: items.rect.midX, tabsY: (gears.rect.midY + items.rect.midY) / 2,
                        d: items.rect.midX - gears.rect.midX, aspect: aspect, gearsMinX: gears.rect.minX)
    }

    /// Everything but the tiles, from the full-frame text.
    public static func layout(_ boxes: [TextBox], aspect: Double) -> PotionScreen {
        guard InventoryReader.isOpen(boxes), let g = geometry(boxes, aspect: aspect) else {
            return PotionScreen(isOpen: InventoryReader.isOpen(boxes), itemsActive: false, itemsTab: nil, search: nil,
                                tiles: [], description: "", use: nil, quantity: nil)
        }
        // Measured on the owner's screenshots, in tab spacings (d); vertical offsets scaled by the window shape.
        let use = CGPoint(x: g.gearsX - 0.769 * g.d, y: g.tabsY + 0.728 * g.d * aspect)
        let quantity = CGPoint(x: g.gearsX - 1.115 * g.d, y: use.y)
        let search = CGPoint(x: g.itemsX + 0.4 * g.d, y: g.tabsY + 0.092 * g.d * aspect)
        let headers: Set<String> = ["potion", "potions", "tool", "tools", "material", "materials", "consumable", "consumables"]
        let active = boxes.contains { headers.contains($0.text.lowercased().trimmingCharacters(in: .whitespaces)) && $0.rect.midX > g.gearsMinX }
        let desc = boxes.filter { $0.rect.midX < g.gearsMinX - 0.01 && $0.rect.midY > use.y + 0.02 && $0.rect.midY < use.y + 0.3 }
            .sorted { $0.rect.midY < $1.rect.midY }.map(\.text).joined(separator: " ")
        return PotionScreen(isOpen: true, itemsActive: active, itemsTab: CGPoint(x: g.itemsX, y: g.tabsY), search: search,
                            tiles: [], description: desc, use: use, quantity: quantity)
    }

    /// "x3", also as OCR reads it ("xI", "xl").
    static func count(_ s: String) -> Int? {
        let t = s.trimmingCharacters(in: .whitespaces).lowercased()
        guard t.first == "x", t.count >= 2 else { return nil }
        let digits = t.dropFirst().map { c -> Character in ["i", "l", "|", "!"].contains(c) ? "1" : (c == "o" ? "0" : c) }
        return Int(String(digits))
    }

    static func countBoxes(_ boxes: [TextBox], _ g: Geometry) -> [TextBox] {
        boxes.filter { b in
            count(b.text) != nil && b.rect.midX > g.gearsMinX - 0.05 * g.d && b.rect.midX < g.itemsX + 0.6 * g.d
                && b.rect.midY > g.tabsY + 0.1 * g.d * g.aspect
        }
    }

    static func tileCenter(fromCount b: TextBox, _ g: Geometry) -> CGPoint {
        CGPoint(x: b.rect.midX - 0.09 * g.d, y: b.rect.midY - 0.0865 * g.d * g.aspect)
    }

    /// The name and stock read on one enlarged tile.
    static func tile(in boxes: [TextBox], center: CGPoint) -> PotionTile? {
        let lines = boxes.sorted { $0.rect.midY < $1.rect.midY }
        let stock = lines.compactMap { count($0.text) }.first
        let words = lines.filter { count($0.text) == nil }.map(\.text).joined(separator: " ")
        guard !PotionCatalog.fold(words).isEmpty else { return nil }
        return PotionTile(name: PotionCatalog.canonical(words) ?? words, count: stock ?? 1, center: center)
    }
}

public enum PotionObservation: Equatable, Sendable {
    case closed
    case inventory(PotionScreen)
}

public enum PotionCommand: Equatable, Sendable {
    case openInventory
    case click(CGPoint)
    /// Click the search bar, clear it, type the word.
    case search(CGPoint, String)
    /// Set the quantity to 1, then click Use.
    case use(quantity: CGPoint, use: CGPoint)
    case wait(Int)
    case close
    case finished(String)
}

/// Pops the chosen potions one at a time: search its name, click its tile, confirm the selection changed
/// (never Use on an item we didn't select), quantity 1, Use; stop at the chosen number or when the tile is gone.
public struct PotionPopper: Sendable {
    enum Step: Sendable {
        case searching(misses: Int)
        case selecting(tile: Int, clicks: Int, before: String)
        case using(at: CGPoint, count: Int, misses: Int)
    }

    private let plan: [(String, Int)]
    private var index = 0
    private var step = Step.searching(misses: -1)
    private var popped: [String: Int] = [:]
    private var opens = 0
    private var itemsClicked = false
    private var closing = false

    public init(plan: [(String, Int)]) { self.plan = plan }

    private var summary: String {
        let used = plan.compactMap { n, _ in popped[n].map { "\($0) × \(n)" } }
        return used.isEmpty ? "No potion used" : "Used " + used.joined(separator: ", ")
    }

    private mutating func nextPotion(_ s: PotionScreen) -> PotionCommand {
        index += 1
        step = .searching(misses: -1)
        return current(s)
    }

    public mutating func next(_ obs: PotionObservation) -> PotionCommand {
        guard case .inventory(let s) = obs else {
            if closing || index >= plan.count { return .finished(summary) }
            opens += 1
            if opens > 3 { return .finished("Couldn't open the inventory. " + summary) }
            return .openInventory
        }
        if closing { return .close }
        if !s.itemsActive && !itemsClicked, let tab = s.itemsTab { itemsClicked = true; return .click(tab) }
        return current(s)
    }

    private mutating func current(_ s: PotionScreen) -> PotionCommand {
        guard index < plan.count else { closing = true; return .close }
        let (name, wanted) = plan[index]
        // Tiles carrying this potion's name (the three Godly versions share one).
        let tiles = s.tiles.filter { $0.name == PotionCatalog.tileName(name) || $0.name == name }
        switch step {
        case .searching(let misses):
            if misses < 0 {
                guard let search = s.search else { return .wait(400) }
                step = .searching(misses: 0)
                return .search(search, PotionCatalog.searchWord(name))
            }
            guard let tile = tiles.first else {
                if misses >= 3 { return nextPotion(s) }
                step = .searching(misses: misses + 1)
                return .wait(500)
            }
            step = .selecting(tile: 0, clicks: 1, before: s.description)
            return .click(tile.center)

        case .selecting(let index, let clicks, let before):
            guard index < tiles.count else { return nextPotion(s) }
            let tile = tiles[index]
            let changed = s.description != before
            // Selected, but another version (Poseidon's when Zeus' is wanted): try the next tile, never Use.
            if changed, !s.description.isEmpty, !PotionCatalog.isVersion(name, description: s.description) {
                guard index + 1 < tiles.count else { return nextPotion(s) }
                step = .selecting(tile: index + 1, clicks: 1, before: s.description)
                return .click(tiles[index + 1].center)
            }
            // Changed after clicking our tile, or already a potion's text after a second click (it was
            // selected before). Some potions (Miracle Rose?) may not mention luck: a change is enough.
            if (changed && !s.description.isEmpty) || (clicks >= 2 && s.selectedLooksLikePotion && PotionCatalog.isVersion(name, description: s.description)),
               let q = s.quantity, let use = s.use {
                step = .using(at: tile.center, count: tile.count, misses: 0)
                return .use(quantity: q, use: use)
            }
            if clicks >= 2 { return nextPotion(s) }      // still not selected: never Use on something else
            step = .selecting(tile: index, clicks: clicks + 1, before: before)
            return .click(tile.center)

        case .using(let at, let count, let misses):
            // Gone, or another tile slid into its place (more in stock, or another version's description).
            guard let tile = tiles.first(where: { abs($0.center.x - at.x) < 0.01 && abs($0.center.y - at.y) < 0.01 }),
                  tile.count <= count, PotionCatalog.isVersion(name, description: s.description) else {                          // the last one was used
                popped[name, default: 0] += 1
                return nextPotion(s)
            }
            if tile.count < count {
                popped[name, default: 0] += count - tile.count
                if popped[name, default: 0] >= wanted { return nextPotion(s) }
                step = .using(at: at, count: tile.count, misses: 0)
            } else {
                if misses >= 1 { return nextPotion(s) }
                step = .using(at: at, count: count, misses: misses + 1)
            }
            guard let q = s.quantity, let use = s.use else { return .wait(400) }
            return .use(quantity: q, use: use)
        }
    }
}
