import CoreGraphics

/// What the screen shows during a merchant visit (built by the app from OCR).
public enum VisitObservation: Equatable, Sendable {
    case nothing
    case inventory(itemsTab: CGPoint?, searchField: CGPoint?, teleporter: CGPoint?, useButton: CGPoint?, itemsActive: Bool)
    case talkPrompt
    case dialog(open: CGPoint)
    /// Jester's dialog: Open, and Exchange (owner 2026-12-03).
    case jesterDialog(open: CGPoint, exchange: CGPoint)
    case exchanger(ExchangeScreen)
    case shop(ShopScreen, coins: Int?)
    case noMerchant
    /// The Daily Rewards panel is in front: click its Claim or its X (owner 2026-12-11).
    case dailyRewards(DailyRewards)
}

public enum VisitCommand: Equatable, Sendable {
    case openInventory
    case click(CGPoint)
    case type([GameKey])
    case press(GameKey)
    case turnCamera(GameKey, ms: Int)
    case buy(quantityField: CGPoint, quantity: Int, purchase: CGPoint)
    case wait(Int)
    case finished(String)
    case giveUp(String)
    case noMerchant
}

/// One trip to a merchant: inventory → Items tab → search "mer" → Merchant Teleporter → Use →
/// turn the camera until "Talk" shows → E → Open → buy the wishlist → close.
public struct MerchantVisit: Sendable {
    enum Phase: Sendable {
        case start
        case inventory(searchClicked: Bool, typed: Bool, since: Int)
        case teleporting
        case arrived(turns: Int)
        case talking(waits: Int)
        case shopping
        case closing
    }

    public static let turnStepMs = 150
    public static let turnsPerFullCircle = 24

    private let wishlist: [WishItem]
    private let minCoins: Int
    private let maxTries: Int
    private var phase = Phase.start
    private var tries = 0
    /// True once the Merchant Teleporter was used. Before that, a "Talk" belongs to someone else.
    public var teleported: Bool { tries > 0 }
    private var processed = Set<Int>()
    private var pendingSlot: Int?
    private var pendingClicks = 0
    /// Looks since the last click on the pending slot: the shop takes a moment to show it selected.
    private var pendingLooks = 0
    private var log: [String: Int] = [:]
    /// Claim clicks on the Daily Rewards panel this visit.
    private var dailyClaims = 0
    /// The counters read before the shop opened: the game hides them while a shop is open (owner 2026-12-06).
    private var hudCoins: Int?
    private var hudDarkPoints: Int?
    /// Items bought this session (updated as purchases are made).
    public private(set) var bought: [String: Int]
    // Jester's Exchange: ticked item → keep at least.
    private let exchange: [String: Int]
    private var exchangeDone: Bool
    private var exProcessed = Set<String>()
    private var exPending: String?
    private var exSelectClicks = 0
    private var exMaxClicked = false
    private var exPreMax: Int?
    private var exLastRead: Int?
    private var exReads = 0
    private var exDialogClicks = 0
    private var exLog: [String: Int] = [:]

    public init(wishlist: [WishItem], bought: [String: Int], minCoins: Int, maxTries: Int = 3, exchange: [String: Int] = [:]) {
        self.wishlist = wishlist; self.bought = bought; self.minCoins = minCoins; self.maxTries = maxTries
        self.exchange = exchange; self.exchangeDone = exchange.isEmpty
    }

    static func fold(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter || $0.isNumber }
    }

    private func wish(for slot: String) -> WishItem? {
        let f = Self.fold(slot)
        // Exact name; OCR may add a count or price after it, never more letters ("Lucky Potion XL" is
        // another item, review 2026-12-01).
        return wishlist.first { Self.fold($0.name) == f }
            ?? wishlist.first { f.hasPrefix(Self.fold($0.name)) && !f.dropFirst(Self.fold($0.name).count).contains { $0.isLetter } }
    }

    private var summary: String {
        let b = log.isEmpty ? "Nothing bought" : "Bought " + log.sorted { $0.key < $1.key }.map { "\($0.value) × \($0.key)" }.joined(separator: ", ")
        guard !exLog.isEmpty else { return b }
        return "Exchanged " + exLog.sorted { $0.key < $1.key }.map { "\($0.value) × \($0.key)" }.joined(separator: ", ") + "; " + b
    }

    /// The HUD counters from a frame where they show; the shop uses the latest ones read.
    public mutating func sawHUD(coins: Int?, darkPoints: Int?) {
        if let coins { hudCoins = coins }
        if let darkPoints { hudDarkPoints = darkPoints }
    }

    public mutating func next(_ seen: VisitObservation, nowMs: Int) -> VisitCommand {
        // Before the teleport, "Talk" is someone else's: Captain Flarg's when fishing stopped beside him
        // (owner's logs 2026-12-11 and 13: E for 2 minutes, never teleported).
        let obs = seen == .talkPrompt && !teleported ? VisitObservation.nothing : seen
        // The game says no merchant is around: stop here and go back to fishing (owner, design §11.5).
        if case .noMerchant = obs { return .noMerchant }
        // The panel is in front of everything: its button first (owner 2026-12-11).
        if case .dailyRewards(let d) = obs, let p = d.click(afterClaims: dailyClaims) {
            if p == d.claim { dailyClaims += 1 }
            return .click(p)
        }
        if case .shop(let shop, let coins) = obs { return shopping(shop, coins: coins) }
        if case .dialog(let open) = obs { phase = .talking(waits: 0); return .click(open) }
        if case .jesterDialog(let open, let exch) = obs {
            phase = .talking(waits: 0)
            // An Exchange button that does nothing 3 times: go to the shop instead (review 2026-12-03).
            if !exchangeDone { exDialogClicks += 1; if exDialogClicks > 3 { exchangeDone = true } }
            return .click(exchangeDone ? open : exch)
        }
        if case .exchanger(let screen) = obs { phase = .talking(waits: 0); return exchanging(screen) }
        if case .talkPrompt = obs { phase = .talking(waits: 0); return .press(.e) }

        switch phase {
        case .start:
            phase = .inventory(searchClicked: false, typed: false, since: nowMs)
            return .openInventory

        case .inventory(let searchClicked, let typed, let since):
            guard case .inventory(let tab, let search, let tele, let use, let itemsActive) = obs else {
                if nowMs - since > 3_000 { phase = .start }   // inventory didn't open: try again
                return .wait(400)
            }
            if let use { tries += 1; phase = .teleporting; return .click(use) }
            if let tele { return .click(tele) }
            if !itemsActive, let tab { return .click(tab) }
            if !searchClicked, let search { phase = .inventory(searchClicked: true, typed: false, since: since); return .click(search) }
            if searchClicked && !typed { phase = .inventory(searchClicked: true, typed: true, since: since); return .type([.m, .e, .r]) }
            // Searched, and no teleporter shows: the merchant isn't around (or it's used up). Don't wait
            // the whole visit out (owner 12:29: 2 minutes on an open inventory).
            if typed, nowMs - since > 12_000 { return .noMerchant }
            // Nothing usable read at all (owner 16:31: the search bar still read "controller"): never sit there.
            if nowMs - since > 15_000 { return .noMerchant }
            return .wait(300)

        case .teleporting:
            phase = .arrived(turns: 0)
            return .wait(2_500)

        case .arrived(let turns):
            // Camera may face away from the merchant: turn until "Talk" shows (owner).
            if turns < Self.turnsPerFullCircle {
                phase = .arrived(turns: turns + 1)
                return .turnCamera(.right, ms: Self.turnStepMs)
            }
            guard tries < maxTries else { return .giveUp("Couldn't reach the merchant after \(maxTries) teleports") }
            phase = .inventory(searchClicked: false, typed: false, since: nowMs)
            return .openInventory

        case .talking(let waits):
            if waits < 6 { phase = .talking(waits: waits + 1); return .wait(500) }
            phase = .arrived(turns: 0)
            return .wait(300)

        case .shopping:
            return .finished(summary + " (the shop closed early)")

        case .closing:
            return .finished(summary)
        }
    }

    private mutating func shopping(_ shop: ShopScreen, coins: Int?) -> VisitCommand {
        phase = .shopping
        let jester = shop.merchant == .jester
        let coins = coins ?? (jester ? hudDarkPoints : hudCoins)
        if let i = pendingSlot, i < shop.slots.count {
            // The shop must show the clicked item as selected before buying (a missed click would buy
            // whatever was selected before, review 2026-12-01).
            if wish(for: shop.selected)?.name != wish(for: shop.slots[i].text)?.name {
                // Owner 2026-12-04 01:38: give the shop a few looks to show the clicked item before clicking again.
                if pendingLooks < 2 { pendingLooks += 1; return .wait(400) }
                pendingLooks = 0
                pendingClicks += 1
                if pendingClicks <= 2 { return .click(shop.slots[i].center) }
                pendingSlot = nil; pendingClicks = 0; processed.insert(i)
                return shopping(shop, coins: coins)
            }
            pendingSlot = nil; pendingClicks = 0; pendingLooks = 0
            processed.insert(i)
            let name = wish(for: shop.slots[i].text)?.name ?? shop.slots[i].text
            if let w = wish(for: shop.slots[i].text), let field = shop.quantityField, let purchase = shop.purchase, let coins {
                let qty = PurchasePlanner.quantity(wish: w, boughtThisSession: bought[name, default: 0], stock: shop.stockLeft ?? 0,
                                                   unitPrice: shop.unitPrice ?? 0, coins: coins, minCoins: minCoins)
                if qty > 0 {
                    bought[name, default: 0] += qty
                    log[name, default: 0] += qty
                    // What was spent, so the next item still keeps the minimum.
                    let left = coins - qty * (shop.unitPrice ?? 0)
                    if jester { hudDarkPoints = left } else { hudCoins = left }
                    return .buy(quantityField: field, quantity: qty, purchase: purchase)
                }
            }
        }
        for (i, slot) in shop.slots.enumerated() where !processed.contains(i) {
            guard let w = wish(for: slot.text) else { processed.insert(i); continue }
            if !w.max && bought[w.name, default: 0] >= w.amount { processed.insert(i); continue }
            pendingSlot = i
            pendingClicks = 0
            pendingLooks = 0
            return .click(slot.center)
        }
        phase = .closing
        if let close = shop.close { return .click(close) }
        return .finished(summary)
    }

    // MARK: Jester's Exchange

    /// The ticked name an exchanger text stands for (exact, or followed by a count but no more letters).
    private func ticked(_ text: String) -> String? {
        let f = Self.fold(text)
        return exchange.keys.sorted().first { Self.fold($0) == f }
            ?? exchange.keys.sorted().first { f.hasPrefix(Self.fold($0)) && !f.dropFirst(Self.fold($0).count).contains { $0.isLetter } }
    }

    /// Select each ticked item, "Set to Max" to learn how many there are, then trade all but the
    /// number to keep. Closes the window when done.
    private mutating func exchanging(_ s: ExchangeScreen) -> VisitCommand {
        if let name = exPending {
            if ticked(s.selected) != name {
                exSelectClicks += 1
                if exSelectClicks <= 2, let slot = s.slots.first(where: { ticked($0.text) == name }) { return .click(slot.center) }
                exProcessed.insert(name); exPending = nil
                return exchanging(s)
            }
            if !exMaxClicked, let m = s.setMax {
                exMaxClicked = true; exPreMax = s.quantity; exLastRead = nil; exReads = 0
                return .click(m)
            }
            // Trades can't be undone (review 2026-12-03): the amount must read the same twice after
            // Set to Max, and must have changed from before the click (unless it is 1).
            exReads += 1
            if exMaxClicked, exReads <= 6 {
                guard let q = s.quantity, q == exLastRead else { exLastRead = s.quantity; return .wait(300) }
            }
            exProcessed.insert(name); exPending = nil
            let read = exReads <= 6 ? exLastRead : nil
            let confirmed = read.map { $0 != exPreMax || $0 == 1 } ?? false
            let qty = (read ?? 0) - (exchange[name] ?? 0)
            if exMaxClicked, confirmed, qty > 0, let field = s.quantityField, let button = s.exchange {
                exLog[name, default: 0] += qty
                return .buy(quantityField: field, quantity: qty, purchase: button)
            }
            return exchanging(s)
        }
        for slot in s.slots {
            guard let name = ticked(slot.text), !exProcessed.contains(name) else { continue }
            exPending = name; exSelectClicks = 0; exMaxClicked = false
            return ticked(s.selected) == name ? exchanging(s) : .click(slot.center)
        }
        exchangeDone = true
        if let close = s.close { return .click(close) }
        return .wait(500)
    }
}
