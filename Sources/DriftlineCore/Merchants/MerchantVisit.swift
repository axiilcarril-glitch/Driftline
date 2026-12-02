import CoreGraphics

/// What the screen shows during a merchant visit (built by the app from OCR).
public enum VisitObservation: Equatable, Sendable {
    case nothing
    case inventory(itemsTab: CGPoint?, searchField: CGPoint?, teleporter: CGPoint?, useButton: CGPoint?, itemsActive: Bool)
    case talkPrompt
    case dialog(open: CGPoint)
    case shop(ShopScreen, coins: Int?)
    case noMerchant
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
    private var processed = Set<Int>()
    private var pendingSlot: Int?
    private var pendingClicks = 0
    private var log: [String: Int] = [:]
    /// Items bought this session (updated as purchases are made).
    public private(set) var bought: [String: Int]

    public init(wishlist: [WishItem], bought: [String: Int], minCoins: Int, maxTries: Int = 3) {
        self.wishlist = wishlist; self.bought = bought; self.minCoins = minCoins; self.maxTries = maxTries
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
        log.isEmpty ? "Nothing bought" : "Bought " + log.sorted { $0.key < $1.key }.map { "\($0.value) × \($0.key)" }.joined(separator: ", ")
    }

    public mutating func next(_ obs: VisitObservation, nowMs: Int) -> VisitCommand {
        // The game says no merchant is around: stop here and go back to fishing (owner, design §11.5).
        if case .noMerchant = obs { return .noMerchant }
        if case .shop(let shop, let coins) = obs { return shopping(shop, coins: coins) }
        if case .dialog(let open) = obs { phase = .talking(waits: 0); return .click(open) }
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
        if let i = pendingSlot, i < shop.slots.count {
            // The shop must show the clicked item as selected before buying (a missed click would buy
            // whatever was selected before, review 2026-12-01).
            if wish(for: shop.selected)?.name != wish(for: shop.slots[i].text)?.name {
                pendingClicks += 1
                if pendingClicks <= 2 { return .click(shop.slots[i].center) }
                pendingSlot = nil; pendingClicks = 0; processed.insert(i)
                return shopping(shop, coins: coins)
            }
            pendingSlot = nil; pendingClicks = 0
            processed.insert(i)
            let name = wish(for: shop.slots[i].text)?.name ?? shop.slots[i].text
            if let w = wish(for: shop.slots[i].text), let field = shop.quantityField, let purchase = shop.purchase, let coins {
                let qty = PurchasePlanner.quantity(wish: w, boughtThisSession: bought[name, default: 0], stock: shop.stockLeft ?? 0,
                                                   unitPrice: shop.unitPrice ?? 0, coins: coins, minCoins: minCoins)
                if qty > 0 {
                    bought[name, default: 0] += qty
                    log[name, default: 0] += qty
                    return .buy(quantityField: field, quantity: qty, purchase: purchase)
                }
            }
        }
        for (i, slot) in shop.slots.enumerated() where !processed.contains(i) {
            guard let w = wish(for: slot.text) else { processed.insert(i); continue }
            if !w.max && bought[w.name, default: 0] >= w.amount { processed.insert(i); continue }
            pendingSlot = i
            pendingClicks = 0
            return .click(slot.center)
        }
        phase = .closing
        if let close = shop.close { return .click(close) }
        return .finished(summary)
    }
}
