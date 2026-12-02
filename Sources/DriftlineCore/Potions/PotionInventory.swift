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
    /// The quantity field shows "1" (a single narrow glyph: OCR can't read it reliably).
    public var quantityIsOne: Bool

    public init(isOpen: Bool, itemsActive: Bool, itemsTab: CGPoint?, search: CGPoint?, tiles: [PotionTile],
                description: String, use: CGPoint?, quantity: CGPoint?, quantityIsOne: Bool = false) {
        self.isOpen = isOpen; self.itemsActive = itemsActive; self.itemsTab = itemsTab; self.search = search
        self.tiles = tiles; self.description = description; self.use = use; self.quantity = quantity
        self.quantityIsOne = quantityIsOne
    }

    /// Words of a description (letters only, 3+ long), for comparing two OCR readings.
    static func words(_ d: String) -> Set<String> {
        Set(d.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count >= 3 })
    }

    /// Two readings of the same text (OCR differs a little from frame to frame).
    public static func similar(_ a: String, _ b: String) -> Bool {
        let x = words(a), y = words(b)
        guard !x.isEmpty || !y.isEmpty else { return true }
        return Double(x.intersection(y).count) / Double(x.union(y).count) >= 0.8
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
        if let q = screen.quantity { screen.quantityIsOne = showsOne(RGBAImage(cgImage: image), at: q, geo) }
        return screen
    }

    /// The quantity field's inside holds exactly one narrow bright glyph: "1" (owner's screenshots;
    /// "10" or "5" would be two glyphs or a wide one).
    static func showsOne(_ img: RGBAImage, at q: CGPoint, _ g: Geometry) -> Bool {
        let w = Double(img.width), h = Double(img.height)
        let x0 = Int((q.x - 0.12 * g.d) * w), x1 = Int((q.x + 0.12 * g.d) * w)
        let y0 = Int((q.y - 0.035 * g.d * g.aspect) * h), y1 = Int((q.y + 0.035 * g.d * g.aspect) * h)
        guard x0 >= 0, y0 >= 0, x1 < img.width, y1 < img.height, x1 > x0, y1 > y0 else { return false }
        var runs: [(start: Int, end: Int, peak: Int)] = []
        for x in x0..<x1 {
            var n = 0
            for y in y0..<y1 { let p = img[x, y]; if p.r > 190 && p.g > 190 && p.b > 190 { n += 1 } }
            guard n >= 2 else { continue }
            if let last = runs.last, last.end == x - 1 { runs[runs.count - 1] = (last.start, x, max(last.peak, n)) }
            else { runs.append((x, x, n)) }
        }
        guard runs.count == 1, let r = runs.first else { return false }
        let width = r.end - r.start + 1
        return Double(width) <= 0.025 * g.d * w && Double(r.peak) >= 0.4 * Double(y1 - y0)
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
    /// Click the quantity field, clear it, type 1.
    case setQuantity(CGPoint)
    /// Click Use (only once the selection is confirmed and the quantity reads 1).
    case use(CGPoint)
    case wait(Int)
    case close
    case finished(String)
}

/// Pops the chosen potions one at a time: search its name, click its tile, confirm the selection is that
/// potion, quantity 1, Use; stop at the chosen number or when the tile is gone. Never Use on something
/// that wasn't confirmed (review 2026-12-01): the description must change to a new text after clicking
/// our tile (not another potion's known text), or match the text learned for this potion earlier.
public struct PotionPopper: Sendable {
    enum Step: Sendable {
        case searching(misses: Int)
        case selecting(tile: Int, clicks: Int, before: String)
        case ready(at: CGPoint, count: Int, tries: Int)
        case using(at: CGPoint, count: Int, misses: Int)
    }

    private let plan: [(String, Int)]
    private var index = 0
    private var step = Step.searching(misses: -1)
    private var popped: [String: Int] = [:]
    private var skipped: [String] = []
    private var opens = 0
    private var itemsClicked = false
    private var closing = false
    /// Potion → its description as read once confirmed. Kept between runs by the app.
    public private(set) var learned: [String: String]

    public init(plan: [(String, Int)], known: [String: String] = [:]) { self.plan = plan; self.learned = known }

    private var summary: String {
        let used = plan.compactMap { n, _ in popped[n].map { "\($0) × \(n)" } }
        var s = used.isEmpty ? "No potion used" : "Used " + used.joined(separator: ", ")
        if !skipped.isEmpty { s += ". Not confirmed, skipped: " + skipped.joined(separator: ", ") }
        return s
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

    /// Is the selected item this potion?
    private func confirmed(_ name: String, _ d: String, before: String) -> Bool {
        guard !d.isEmpty, PotionCatalog.isVersion(name, description: d) else { return false }
        // A biome item's own text: enough alone when it's a phrase no other item has; otherwise the text must
        // also have changed since the click (or match what was learned).
        if PotionCatalog.isSignature(name, description: d),
           PotionCatalog.isStrongSignature(name) || !PotionScreen.similar(d, before)
            || learned[name].map({ PotionScreen.similar(d, $0) }) == true { return true }
        if PotionCatalog.signatures[name] != nil, !PotionCatalog.isSignature(name, description: d) { return false }
        if let known = learned[name] { return PotionScreen.similar(d, known) }
        // Another potion's known text (not a version of the same tile): that one is selected.
        let tile = PotionCatalog.tileName(name)
        if learned.contains(where: { $0.key != name && PotionCatalog.tileName($0.key) != tile && PotionScreen.similar(d, $0.value) }) { return false }
        // A clearly new text since our click; for Godly versions, the version word changed is enough.
        let versionChanged = !PotionCatalog.isVersion(name, description: before)
        return !PotionScreen.similar(d, before) || versionChanged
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

        case .selecting(let i, let clicks, let before):
            guard i < tiles.count else { return nextPotion(s) }
            let tile = tiles[i]
            if confirmed(name, s.description, before: before) {
                learned[name] = s.description
                step = .ready(at: tile.center, count: tile.count, tries: 0)
                return current(s)
            }
            // Selected, but another Godly version: try the next tile with that name, never Use.
            let newText = !PotionScreen.similar(s.description, before)
                || PotionCatalog.version(of: s.description) != PotionCatalog.version(of: before)
            if !s.description.isEmpty, newText, !PotionCatalog.isVersion(name, description: s.description) {
                guard i + 1 < tiles.count else { return nextPotion(s) }
                step = .selecting(tile: i + 1, clicks: 1, before: s.description)
                return .click(tiles[i + 1].center)
            }
            if clicks >= 2 { skipped.append(name); return nextPotion(s) }   // not confirmed: never Use
            step = .selecting(tile: i, clicks: clicks + 1, before: before)
            return .click(tile.center)

        case .ready(let at, let count, let tries):
            // Biome items: no quantity field to set (owner 23:31: waiting for one never ended).
            if BiomeItemCatalog.items.contains(name) {
                guard let use = s.use else { return .wait(400) }
                // Counted once clicked: its tile can keep showing "x1" (owner 23:37: Hell came, summary said nothing used).
                popped[name, default: 0] += 1
                step = .using(at: at, count: count, misses: 0)
                return .use(use)
            }
            guard let q = s.quantity, let use = s.use else { return .wait(400) }
            if s.quantityIsOne { step = .using(at: at, count: count, misses: 0); return .use(use) }
            if tries >= 2 { skipped.append(name); return nextPotion(s) }   // quantity never read as 1
            step = .ready(at: at, count: count, tries: tries + 1)
            return .setQuantity(q)

        case .using(let at, let count, let misses):
            if BiomeItemCatalog.items.contains(name) { return nextPotion(s) }   // used once: never a second Use
            // Gone, or another tile slid into its place (more in stock, or another potion's description).
            guard let tile = tiles.first(where: { abs($0.center.x - at.x) < 0.01 && abs($0.center.y - at.y) < 0.01 }),
                  tile.count <= count, learned[name].map({ PotionScreen.similar(s.description, $0) }) ?? false else {
                popped[name, default: 0] += 1
                return nextPotion(s)
            }
            if tile.count < count {
                popped[name, default: 0] += count - tile.count
                if popped[name, default: 0] >= wanted { return nextPotion(s) }
                step = .ready(at: at, count: tile.count, tries: 0)
                return current(s)
            }
            if misses >= 1 { return nextPotion(s) }
            step = .using(at: at, count: count, misses: misses + 1)
            guard s.quantityIsOne, let use = s.use else { step = .ready(at: at, count: count, tries: 0); return current(s) }
            return .use(use)
        }
    }
}
