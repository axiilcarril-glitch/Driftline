import Foundation

public struct WishItem: Codable, Equatable, Sendable, Identifiable {
    public var name: String
    /// Buy as many as each visit allows.
    public var max: Bool
    /// Total wanted for the session (ignored when `max`).
    public var amount: Int
    public var id: String { name }
    public init(name: String, max: Bool = false, amount: Int = 1) { self.name = name; self.max = max; self.amount = amount }

    enum CodingKeys: String, CodingKey { case name, max, amount }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        max = c.lenient(.max, false)
        amount = c.lenient(.amount, 1)
    }
}

public struct MerchantConfig: Codable, Equatable, Sendable {
    public var alerts = true
    /// Needs the in-game Merchant Controller pass.
    public var goToMerchants = false
    public var minCoins = 0
    public var mariWishlist: [WishItem] = []
    // Jester: saved now, used once his screens are recorded.
    public var jesterBuy: [WishItem] = []
    public var jesterSell: [WishItem] = []
    public var jesterKeepAtLeast = 0
    public var minDarkPoints = 0
    /// Items Driftline may trade to Jester for Dark Points → how many of each to keep at least
    /// (owner 2026-12-03: "even trade void coins… put a limit"). A name present means ticked.
    public var jesterExchange: [String: Int] = [:]
    /// Resets allowed when walking back to fishing.
    public var returnResets = 20
    /// Send a picture of the merchant's shop to the Merchants webhooks (owner 2026-12-02).
    public var shopScreenshots = false
    /// The way back to the spot that worked last time, tried first (owner 2026-12-02).
    public var returnHint: SearchAttempt?
    /// The last few turns that worked, newest first (one per spawn spot, owner 2026-12-02 18:08).
    public var returnHints: [SearchAttempt] = []
    /// The owner's recorded route from the spawn to the fishing spot (owner 2026-12-02 22:55).
    public var spotRoute: FlargRoute?

    public init() {}

    /// Whether a trip to this merchant has anything to do: Mari always, Jester only with something
    /// ticked to exchange or on his list (owner 2026-12-03), Rin not yet.
    public func shouldVisit(_ m: Merchant) -> Bool {
        switch m {
        case .mari: true
        case .jester: !jesterBuy.isEmpty || !jesterExchange.isEmpty
        default: false
        }
    }

    /// The exchange limits Driftline uses: with the Oblivion Potion (5 Void Coins) on Jester's list,
    /// 5 more Void Coins are kept, so buying it never takes them under the limit (review 2026-12-03).
    public var effectiveJesterExchange: [String: Int] {
        var e = jesterExchange
        if jesterBuy.contains(where: { $0.name == "Oblivion Potion" }), let keep = e["Void Coin"] { e["Void Coin"] = keep + 5 }
        return e
    }

    public var allExchangesTicked: Bool { MerchantCatalog.jesterExchange.allSatisfy { jesterExchange[$0.name] != nil } }

    /// The "Exchange all" button (owner 2026-12-25): every item ticked; a limit already set stays.
    public mutating func tickAllExchanges() {
        for i in MerchantCatalog.jesterExchange where jesterExchange[i.name] == nil { jesterExchange[i.name] = 0 }
    }

    enum CodingKeys: String, CodingKey {
        case alerts, goToMerchants, minCoins, mariWishlist, jesterBuy, jesterSell, jesterKeepAtLeast, minDarkPoints, jesterExchange, returnResets, shopScreenshots, returnHint, returnHints, spotRoute
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = MerchantConfig()
        alerts = c.lenient(.alerts, d.alerts)
        goToMerchants = c.lenient(.goToMerchants, d.goToMerchants)
        minCoins = c.lenient(.minCoins, d.minCoins)
        mariWishlist = ((try? c.decodeIfPresent([Lossy<WishItem>].self, forKey: .mariWishlist)) ?? nil)?.compactMap(\.value) ?? d.mariWishlist
        jesterBuy = ((try? c.decodeIfPresent([Lossy<WishItem>].self, forKey: .jesterBuy)) ?? nil)?.compactMap(\.value) ?? d.jesterBuy
        jesterSell = ((try? c.decodeIfPresent([Lossy<WishItem>].self, forKey: .jesterSell)) ?? nil)?.compactMap(\.value) ?? d.jesterSell
        jesterKeepAtLeast = c.lenient(.jesterKeepAtLeast, d.jesterKeepAtLeast)
        minDarkPoints = c.lenient(.minDarkPoints, d.minDarkPoints)
        jesterExchange = c.lenient(.jesterExchange, d.jesterExchange)
        returnResets = c.lenient(.returnResets, d.returnResets)
        shopScreenshots = c.lenient(.shopScreenshots, d.shopScreenshots)
        returnHint = (try? c.decodeIfPresent(SearchAttempt.self, forKey: .returnHint)) ?? nil
        returnHints = (try? c.decodeIfPresent([SearchAttempt].self, forKey: .returnHints)) ?? []
        if returnHints.isEmpty, let h = returnHint { returnHints = [h] }
        spotRoute = (try? c.decodeIfPresent(FlargRoute.self, forKey: .spotRoute)) ?? nil
    }
}

/// Items each merchant can offer (from MacScope's lists; stock is random per visit).
public enum MerchantCatalog {
    public static let mari = ["Fortune Spoid I", "Fortune Spoid II", "Fortune Spoid III", "Gear A", "Gear B", "Lucky Penny",
                              "Lucky Potion", "Lucky Potion L", "Lucky Potion XL", "Mixed Potion", "Rainbow Syrup",
                              "Speed Potion", "Speed Potion L", "Speed Potion XL", "Void Coin"]
    /// One item Jester can stock: its price (Dark Points, or Void Coins for the Oblivion Potion) and max stock.
    public struct ShopItem: Equatable, Sendable {
        public let name: String
        public let price: String
        public let stock: Int
    }
    /// Jester's shop, from the Sol's RNG wiki (sol-rng.fandom.com/wiki/Jester, read 2026-12-03).
    public static let jesterShop: [ShopItem] = [
        .init(name: "Lucky Potion", price: "1P", stock: 45),
        .init(name: "Speed Potion", price: "2P", stock: 45),
        .init(name: "Random Potion Sack", price: "10P", stock: 10),
        .init(name: "Stella's Star", price: "5P", stock: 1),
        .init(name: "Rune of Wind", price: "50P", stock: 1),
        .init(name: "Rune of Frost", price: "50P", stock: 1),
        .init(name: "Rune of Rainstorm", price: "50P", stock: 1),
        .init(name: "Rune of Hell", price: "300P", stock: 1),
        .init(name: "Rune of Galaxy", price: "375P", stock: 1),
        .init(name: "Rune of Corruption", price: "450P", stock: 1),
        .init(name: "Rune of Nothing", price: "650P", stock: 1),
        .init(name: "Rune of Everything", price: "3000P", stock: 1),
        .init(name: "Strange Potion I", price: "15P", stock: 25),
        .init(name: "Strange Potion II", price: "25P", stock: 25),
        .init(name: "Stella's Candle", price: "50P", stock: 5),
        .init(name: "Oblivion Potion", price: "5 Void Coins", stock: 1),
        .init(name: "Potion of Bound", price: "500P", stock: 1),
        .init(name: "Merchant Tracker", price: "1000P", stock: 1),
        .init(name: "Heavenly Potion", price: "1000P", stock: 1),
    ]
    public static let jesterBuy = jesterShop.map(\.name)
    /// What Jester takes in his Item Exchanger, and the Dark Points each gives (Sol's RNG wiki / Rblxguide,
    /// read 2026-12-03; "Curruptaine" as the game writes it).
    public struct ExchangeItem: Equatable, Sendable {
        public let name: String
        public let points: Int
    }
    public static let jesterExchange: [ExchangeItem] = [
        .init(name: "Icicle", points: 1), .init(name: "Wind Essence", points: 1), .init(name: "Rainy Bottle", points: 1),
        .init(name: "Stella's Star", points: 3), .init(name: "Hour Glass", points: 7), .init(name: "Eternal Flame", points: 13),
        .init(name: "Piece of Star", points: 15), .init(name: "Feather Vial", points: 16), .init(name: "Curruptaine", points: 18),
        .init(name: "NULL?", points: 27), .init(name: "Void Coin", points: 250),
    ]
    public static let jesterSell = jesterExchange.map(\.name)
}
