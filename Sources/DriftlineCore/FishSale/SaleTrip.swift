import CoreGraphics
import Foundation

/// The Fishing Shop's Sell tab (owner's recording 2026-12-01 12:10).
public struct FishShopScreen: Equatable, Sendable {
    /// One box per fish tile (two-line names joined), in reading order.
    public var tiles: [TextBox]
    /// The fish shown in the left panel (the one the Sell button acts on).
    public var selected: String?
    /// The left panel's "Sell" button (one fish, asks to confirm).
    public var sellButton: CGPoint?
    public var close: CGPoint?
    /// "Sell All": used only when every fish and every mutation is set to sell (owner 18:32).
    public var sellAllButton: CGPoint?
    public init(tiles: [TextBox], selected: String?, sellButton: CGPoint?, close: CGPoint?, sellAllButton: CGPoint? = nil) {
        self.tiles = tiles; self.selected = selected; self.sellButton = sellButton; self.close = close
        self.sellAllButton = sellAllButton
    }
}

public enum SaleObservation: Equatable, Sendable {
    case nothing
    /// "Are you sure you want to respawn your character?" with its Respawn button.
    case respawnPrompt(CGPoint)
    /// "Captain Flarg · Talk" above his stand.
    case talk
    /// Flarg's dialog: [Open Shop] [Sell Fish] [Leave].
    case dialog(sellFish: CGPoint)
    /// His text is showing ("Arrr… What do you want??") but not his buttons yet; `skip` = "Click to skip."
    case dialogOpening(skip: CGPoint?)
    /// "Sell Confirm — Do you really want to sell "<fish> weighing <w>?""
    case confirm(name: String, sell: CGPoint, cancel: CGPoint?)
    case shop(FishShopScreen)
    /// The "Fishing Shop" title is there but its Sell All wasn't read this frame: still open.
    case shopOpen
}

/// Turns OCR boxes (normalized to the Roblox window, top-left origin) into what the trip sees.
public enum SaleScreenReader {
    static func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter } }
    static func word(_ b: TextBox) -> String { fold(b.text) }

    /// "Sell All" and how OCR writes it: "Sell AlI", "Sell Al", "Sel All", "Sell AIl" (owner 19:01).
    public static func isSellAll(_ text: String) -> Bool {
        let w = fold(text)
        // At least "Sel Al": a stray "selo" next to a player's profile card passed for Sell All (owner 2026-12-04).
        guard w.hasPrefix("sel"), w.count >= 5 else { return false }
        let rest = w.dropFirst(3).filter { $0 != "l" && $0 != "i" }
        return rest == "a"
    }

    public static func read(_ boxes: [TextBox]) -> SaleObservation {
        if boxes.contains(where: { word($0).contains("respawnyaurcharacter") }),
           let b = boxes.first(where: { word($0) == "respawn" }) { return .respawnPrompt(b.center) }

        if let q = boxes.first(where: { word($0).contains("reallywanttasell") }) {
            let nameBox = boxes.filter { $0.rect.minY > q.rect.minY && $0.rect.minY < q.rect.maxY + q.rect.height * 2 && $0.text.contains("weigh") }.first
            func clean(_ t: String) -> String {
                var s = t.replacingOccurrences(of: "\"", with: "").replacingOccurrences(of: "“", with: "").replacingOccurrences(of: "”", with: "")
                if let r = s.range(of: "weigh") { s = String(s[..<r.lowerBound]) }
                return s.trimmingCharacters(in: .whitespaces)
            }
            // The name can end the question's line ("…to sell "Octo", owner 23:49) or start the next one.
            let quoted = q.text.firstIndex { "\"“”".contains($0) }.map { clean(String(q.text[$0...])) } ?? ""
            let name = !quoted.isEmpty ? quoted : nameBox.map { clean($0.text) } ?? ""
            let below = boxes.filter { $0.rect.minY > q.rect.maxY }
            if let sell = below.filter({ word($0) == "sell" }).min(by: { $0.rect.minY < $1.rect.minY }) {
                let cancel = below.first { ["cancel", "cancal", "cancei"].contains(word($0)) }
                return .confirm(name: name, sell: sell.center, cancel: cancel?.center)
            }
        }

        if let sellAll = boxes.first(where: { isSellAll($0.text) }) { return .shop(shop(boxes, sellAll: sellAll)) }

        if boxes.contains(where: { word($0).contains("fishingshap") }) { return .shopOpen }

        if let b = boxes.first(where: { word($0).contains("sellfish") }) { return .dialog(sellFish: b.center) }
        // OCR may split the button ("Sell" | "Fishy") or garble it (owner 18:10: never clicked).
        for s in boxes where word(s).hasSuffix("sell") {
            if let f = boxes.first(where: { word($0).hasPrefix("fish") && abs($0.rect.midY - s.rect.midY) < s.rect.height
                                            && $0.rect.minX > s.rect.midX && $0.rect.minX - s.rect.maxX < s.rect.width }) {
                return .dialog(sellFish: CGPoint(x: (s.rect.minX + f.rect.maxX) / 2, y: (s.rect.midY + f.rect.midY) / 2))
            }
        }
        // Unreadable: it sits halfway between [Open Shop] and [Leave] on the same row.
        if let open = boxes.first(where: { word($0).contains("penshap") }),
           let leave = boxes.first(where: { word($0).contains("leave") && abs($0.rect.midY - open.rect.midY) < open.rect.height * 1.5
                                            && $0.rect.minX > open.rect.maxX }) {
            return .dialog(sellFish: CGPoint(x: (open.rect.midX + leave.rect.midX) / 2, y: (open.rect.midY + leave.rect.midY) / 2))
        }
        if boxes.contains(where: { word($0).contains("whatdayauwant") || word($0).contains("clicktaskip") }) {
            return .dialogOpening(skip: boxes.first { word($0).contains("clicktaskip") }?.center)
        }

        if let name = boxes.first(where: { word($0).contains("captainflarg") }),
           boxes.contains(where: { word($0) == "talk" && abs($0.rect.minY - name.rect.maxY) < name.rect.height * 2.5 }) { return .talk }
        return .nothing
    }

    static func shop(_ boxes: [TextBox], sellAll: TextBox) -> FishShopScreen {
        // The left panel's Sell: same row as "Sell All", to its left.
        let sell = boxes.filter { word($0) == "sell" && abs($0.rect.midY - sellAll.rect.midY) < sellAll.rect.height && $0.rect.maxX <= sellAll.rect.minX + 0.005 }
            .max { $0.rect.minX < $1.rect.minX }
        // Buy / Sell tabs above the grid.
        let tabs = boxes.filter { ["buy", "sell"].contains(word($0)) && $0.rect.midY < sellAll.rect.midY - 0.2 }
        let buyTab = tabs.first { word($0) == "buy" }, sellTab = tabs.first { word($0) == "sell" }
        var close: CGPoint?
        if let b = buyTab, let s = sellTab {
            let d = s.rect.midX - b.rect.midX                 // the cross sits at the end of the tab row (measured)
            close = CGPoint(x: s.rect.midX + d * 0.42, y: s.rect.midY - d * 0.18)
        }
        // Grid: right of "Sell All", below the tabs, left of the cross; notifications are further right.
        let gridMinX = sellAll.rect.maxX + 0.005
        let gridMaxX = (close?.x ?? sellAll.rect.maxX + 0.45) + 0.01
        let gridMinY = (sellTab?.rect.maxY ?? sellAll.rect.minY - 0.42) + 0.01
        let gridMaxY = sellAll.rect.maxY + 0.08
        // UI words, and Flarg's own "Captain Flarg · Talk" label showing through behind an emptied grid.
        let ui = ["sell", "buy", "sellall", "sellal", "sellali", "talk", "captainflarg", "captainflargtalk"]
        let inGrid = boxes.filter { b in
            b.rect.minX >= gridMinX && b.rect.maxX <= gridMaxX && b.rect.midY > gridMinY && b.rect.midY < gridMaxY
                && !ui.contains(word(b)) && word(b).count >= 3
        }.sorted { abs($0.rect.midY - $1.rect.midY) > 0.02 ? $0.rect.midY < $1.rect.midY : $0.rect.minX < $1.rect.minX }
        // A mutated fish's name may wrap onto two lines: join a box with the one right under it.
        var tiles: [TextBox] = []
        var used = Set<Int>()
        for (i, b) in inGrid.enumerated() where !used.contains(i) {
            var t = b
            if let j = inGrid.indices.first(where: { j in j != i && !used.contains(j) && abs(inGrid[j].rect.midX - b.rect.midX) < 0.03
                                                     && inGrid[j].rect.minY > b.rect.minY && inGrid[j].rect.minY - b.rect.maxY < b.rect.height * 1.2 }) {
                used.insert(j)
                t = TextBox(text: b.text + " " + inGrid[j].text, rect: b.rect.union(inGrid[j].rect))
            }
            used.insert(i)
            tiles.append(t)
        }
        // The selected fish's name: big text in the left panel, above "Weight".
        let weight = boxes.first { word($0).hasPrefix("weight") && $0.rect.maxX < gridMinX }
        let selected = weight.flatMap { w in
            boxes.filter { $0.rect.maxX < gridMinX && $0.rect.maxY <= w.rect.minY + 0.005 && w.rect.minY - $0.rect.maxY < 0.06 }
                .sorted { $0.rect.minY < $1.rect.minY }.map(\.text).joined(separator: " ")
        }
        return FishShopScreen(tiles: tiles, selected: selected?.isEmpty == false ? selected : nil, sellButton: sell?.center, close: close,
                              sellAllButton: sellAll.center)
    }
}

public enum SaleCommand: Equatable, Sendable {
    case reset
    case click(CGPoint)
    /// Hold W for `ms`, after turning the camera (`turn`) on the first leg of a try.
    case walk(ms: Int, turn: GameKey?, turnMs: Int)
    /// Hold one movement key (A, D, S) for `ms`: a short side step to look for Captain Flarg.
    case step(GameKey, ms: Int)
    /// Set the camera with Collection (the route was recorded from there, owner 2026-12-03).
    case alignCamera
    /// Replay the owner's recorded route to Captain Flarg.
    case followRoute
    case press(GameKey)
    /// Scroll the shop grid down by `lines` (the mouse over `at`).
    case scroll(at: CGPoint, lines: Int)
    case wait(Int)
    case finished(String)
    case giveUp(String)
}

/// One trip to Captain Flarg to sell what the Fish Sale settings allow. Each fish is checked three
/// times: its tile, the selected name, and the confirm dialog (which must name the same species).
public struct FishSaleTrip: Sendable {
    enum Phase: Sendable {
        case start
        case resetting(since: Int)
        case spawning
        case walking(legs: Int)
        case afterRoute(checks: Int)
        case talking(presses: Int, since: Int)
        case shopping
        case closing
    }

    public static let legMs = 1000
    public static let legsPerTry = 14
    // Owner 2026-12-02 22:00: no try limit. A spawn a few studs off makes the route miss now and
    // then; with a full inventory there's nothing else to do, so keep looking until Flarg is found.

    private let config: FishSaleConfig
    private var phase = Phase.start
    private var tryNumber = 0
    private var pending: String?
    private var shopMisses = 0
    private var scrolls = 0
    private var lastScrolled: [String] = []
    private var usedSellAll = false
    private var openFrames = 0
    private var confirmingAll = false
    private var sellAllAt = 0
    private var pendingClicks = 0
    private var skipped = Set<String>()
    private var cancels: [String: Int] = [:]
    private var actions = 0
    private var openingSince: Int?
    private var lastSkip: Int?
    public private(set) var sold: [String: Int] = [:]
    /// Why fish were left unsold, for the run log (owner 2026-12-02 13:05).
    public private(set) var notes: [String] = []

    private let route: FlargRoute?

    public init(config: FishSaleConfig, builtIn: FlargRoute? = FlargRoute.builtIn) {
        self.config = config
        route = config.effectiveRoute(builtIn: builtIn)
    }

    private var summary: String {
        let n = sold.values.reduce(0, +)
        return n == 0 ? "Nothing sold" : "Sold \(n) fish (" + sold.sorted { $0.key < $1.key }.map { "\($0.value) × \($0.key)" }.joined(separator: ", ") + ")"
    }

    static func sameFish(tile: String, confirm: String) -> Bool {
        guard let t = FishSaleConfig.parse(tile), let c = FishSaleConfig.parse(confirm) else { return key(tile) == key(confirm) }
        return t.fish.name == c.fish.name && (t.mutation == nil || t.mutation == c.mutation)
    }

    private static func key(_ name: String) -> String { FishSaleConfig.parse(name).map { "\($0.mutation?.rawValue ?? "")|\($0.fish.name)" } ?? name }

    /// Side steps after the route, each followed by a look: left, right, back to the middle, back, then the same.
    /// Then the camera tilted up, more up, down past the start, and back (Page Up / Page Down): the
    /// player often aims it high over the head, which keeps Flarg's "Talk" out of view (owner 2026-12-02 22:10).
    static let lookAround: [(key: GameKey, ms: Int)] = [(.a, 300), (.d, 600), (.a, 300), (.s, 600), (.a, 300), (.d, 600),
                                                       (.pageUp, 250), (.pageUp, 250), (.pageDown, 750), (.pageUp, 250)]

    public mutating func next(_ obs: SaleObservation, nowMs: Int) -> SaleCommand {
        actions += 1
        if actions > 1_500 { return .giveUp("Selling took too many steps (\(summary))") }

        if case .respawnPrompt(let b) = obs { phase = .spawning; return .click(b) }
        if case .confirm(let name, let sell, let cancel) = obs { return confirm(name, sell: sell, cancel: cancel) }
        if case .shop(let shop) = obs { shopMisses = 0; openFrames = 0; return shopping(shop, nowMs: nowMs) }
        if case .shopOpen = obs {
            // Something unreadable over the shop (a dialog we don't know yet): don't wait more than ~20 s.
            openFrames += 1
            if openFrames > 40 { return .finished(summary + " (stopped: the shop showed something unreadable)") }
            return .wait(400)
        }
        if case .dialog(let sellFish) = obs { phase = .talking(presses: 0, since: nowMs); openingSince = nil; return .click(sellFish) }
        if case .dialogOpening(let skip) = obs {
            // His text first, buttons after: wait, never press E again (that restarts it, owner 14:37).
            // Buttons late: click "Click to skip." every 3 s; none after 15 s: reset and try again
            // (it used to wait here forever, owner 18:10).
            if case .talking(let presses, _) = phase { phase = .talking(presses: presses, since: nowMs) }
            let since = openingSince ?? nowMs
            openingSince = since
            if nowMs - since < 15_000 {
                if nowMs - since >= 3_000, let skip, nowMs - (lastSkip ?? -10_000) >= 3_000 { lastSkip = nowMs; return .click(skip) }
                return .wait(400)
            }
            openingSince = nil; lastSkip = nil
            phase = .start
        }

        switch phase {
        case .start:
            tryNumber += 1
            actions = 0   // the step limit guards one try (a stuck shop), not the search for Flarg
            phase = .resetting(since: nowMs)
            return .reset

        case .resetting(let since):
            // No respawn prompt within 3 s: assume the reset went through anyway.
            if nowMs - since > 3_000 { phase = .spawning }
            return .wait(300)

        case .spawning:
            // The route on most tries; every third one a search walk, in case the route keeps missing.
            if route != nil, tryNumber % 3 != 0 { phase = .afterRoute(checks: -2) } else { phase = .walking(legs: 0) }
            return .wait(3_000)

        case .afterRoute(let checks):
            if checks == -2 { phase = .afterRoute(checks: -1); return .alignCamera }
            if checks == -1 { phase = .afterRoute(checks: 0); return .followRoute }
            if case .talk = obs { phase = .talking(presses: 1, since: nowMs); return .press(.e) }
            // Route over and no Talk yet: look once, then a few short steps forward (a slower walker
            // than the one who recorded the route stops a little short).
            if checks == 0 { phase = .afterRoute(checks: 1); return .wait(500) }
            if checks <= 2 { phase = .afterRoute(checks: checks + 1); return .walk(ms: 500, turn: nil, turnMs: 0) }
            // Still no Talk: a few short side steps around the route's end (owner 16:08: 5 misses out of 7,
            // each a full reset).
            if checks - 3 < Self.lookAround.count {
                let m = Self.lookAround[checks - 3]
                phase = .afterRoute(checks: checks + 1)
                return .step(m.key, ms: m.ms)
            }
            phase = .start
            return .wait(300)

        case .walking(let legs):
            if case .talk = obs { phase = .talking(presses: 1, since: nowMs); return .press(.e) }
            if legs < Self.legsPerTry {
                phase = .walking(legs: legs + 1)
                // Try 1 straight ahead (owner's recording), then slightly left, then slightly right.
                let turn: GameKey? = legs == 0 ? [nil, GameKey.left, GameKey.right][(tryNumber - 1) % 3] : nil
                return .walk(ms: Self.legMs, turn: turn, turnMs: 120)
            }
            phase = .start
            return .wait(300)

        case .talking(let presses, let since):
            if case .talk = obs, nowMs - since > 1_500 {
                guard presses < 4 else { phase = .start; return .wait(300) }
                phase = .talking(presses: presses + 1, since: nowMs)
                return .press(.e)
            }
            return .wait(400)

        case .shopping:
            // Shop not read: OCR misses a frame now and then (owner 18:15 ended on one). Gone for 3 s: done.
            shopMisses += 1
            if shopMisses < 6 { return .wait(400) }
            return .finished(summary)

        case .closing:
            return .finished(summary)
        }
    }

    private mutating func confirm(_ name: String, sell: CGPoint, cancel: CGPoint?) -> SaleCommand {
        if confirmingAll {    // Sell All's confirm
            confirmingAll = false
            sold["everything (Sell All)", default: 0] += 1
            return .click(sell)
        }
        // The confirm must be for the fish we chose (same species).
        // Same mutation and species, and still allowed (a mutation word only the confirm shows wins,
        // review 2026-12-01).
        // A name OCR can't place ("Fish" for Monk Fish, owner 23:49): the fish we selected (checked before
        // Sell) is the one being sold.
        // No fish named at all (Sell All's own question): never trusted (review 2026-12-02).
        // The tile may hide the mutation ("Zebream" → "Ruffled Zebream", owner 2026-12-02 16:29): same species,
        // and the confirm's mutation, if the tile showed one, must be the same; the settings decide on the
        // confirm's full name.
        let readable = FishSaleConfig.parse(name) != nil
        let ok = name.trimmingCharacters(in: .whitespaces).isEmpty ? false : config.sellEverything ? pending != nil : readable
            ? pending.map { Self.sameFish(tile: $0, confirm: name) } == true && config.decision(for: name) == .sell
            : pending.map { config.decision(for: $0) == .sell } == true
        if ok, let p = pending {
            let full = readable ? name : p
            let n = FishSaleConfig.parse(full).map { ($0.mutation.map { "\($0.rawValue) " } ?? "") + $0.fish.name } ?? p
            sold[n, default: 0] += 1
            pending = nil; pendingClicks = 0
            return .click(sell)
        }
        // Skipped after a second mismatch only: one misread mustn't keep a fish unsold.
        if let p = pending {
            cancels[Self.key(p), default: 0] += 1
            if cancels[Self.key(p)]! >= 2 { skipped.insert(Self.key(p)); notes.append("skipped \(p): the confirm named \"\(name)\" twice") }
        }
        pending = nil
        return cancel.map { .click($0) } ?? .wait(400)
    }

    private mutating func shopping(_ shop: FishShopScreen, nowMs: Int) -> SaleCommand {
        if case .closing = phase { return .finished(summary) }
        phase = .shopping
        // No Sell All (owner 2026-12-02): it never emptied the shop, and its confirm names no fish.
        // Always one by one, each fish checked.
        // Waiting for Sell All's confirm; none within 3 s: it did nothing, sell one by one (owner 23:03).
        if confirmingAll {
            if nowMs - sellAllAt < 3_000 { return .wait(400) }
            confirmingAll = false
        }
        // The chosen fish is neither selected nor in the grid any more (sold, or scrolled away): move on.
        if let p = pending, shop.selected.map({ Self.key($0) == Self.key(p) }) != true,
           !shop.tiles.contains(where: { Self.key($0.text) == Self.key(p) }) {
            pending = nil; pendingClicks = 0
        }
        // The chosen fish is selected (and still allowed): Sell.
        if let p = pending, let sel = shop.selected, Self.key(sel) == Self.key(p), config.decision(for: sel) == .sell, let b = shop.sellButton {
            return .click(b)
        }
        if let p = pending {
            pendingClicks += 1
            if pendingClicks > 3 {      // selecting it doesn't work: skip
                notes.append("skipped \(p): the panel read \(shop.selected.map { "\"\($0)\"" } ?? "nothing")")
                skipped.insert(Self.key(p)); pending = nil; pendingClicks = 0
            } else if pendingClicks == 2, shop.selected == nil, let b = shop.sellButton {
                // The panel's name isn't read for some fish (owner 13:05: Sunfish, Squibby, Emberfin never
                // sold). Sell anyway: the confirm dialog names the fish and is checked.
                return .click(b)
            }
        }
        if pending == nil,
           let tile = shop.tiles.first(where: { config.decision(for: $0.text) == .sell && !skipped.contains(Self.key($0.text)) }) {
            pending = tile.text
            pendingClicks = 0
            return .click(tile.center)
        }
        if let p = pending, let tile = shop.tiles.first(where: { Self.key($0.text) == Self.key(p) }) { return .click(tile.center) }
        // Nothing to sell in view: the grid shows 3 rows, the rest (mutated fish often) is below
        // (owner 18:45). Scroll down until the view stops changing.
        let view = shop.tiles.map(\.text)
        if pending == nil, !shop.tiles.isEmpty, scrolls < 12, view != lastScrolled {
            scrolls += 1
            lastScrolled = view
            let xs = shop.tiles.map(\.center.x), ys = shop.tiles.map(\.center.y)
            let mid = CGPoint(x: (xs.min()! + xs.max()!) / 2, y: (ys.min()! + ys.max()!) / 2)
            return .scroll(at: mid, lines: 3)
        }
        pending = nil
        phase = .closing
        if let c = shop.close { return .click(c) }
        return .finished(summary)
    }
}
