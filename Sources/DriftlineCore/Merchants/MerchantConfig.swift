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

    enum CodingKeys: String, CodingKey {
        case alerts, goToMerchants, minCoins, mariWishlist, jesterBuy, jesterSell, jesterKeepAtLeast, minDarkPoints, returnResets, shopScreenshots, returnHint, returnHints, spotRoute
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
    public static let jesterBuy = ["Heavenly Potion", "Lucky Potion", "Merchant Tracker", "Oblivion Potion", "Potion of Bound",
                                   "Random Potion Sack", "Rune of Corruption", "Rune of Dust", "Rune of Eclipse", "Rune of Everything",
                                   "Rune of Frost", "Rune of Galaxy", "Rune of Hell", "Rune of Nothing", "Rune of Rainstorm",
                                   "Rune of Wind", "Speed Potion", "Stella's Candle", "Stella's Star", "Strange Potion I", "Strange Potion II"]
    public static let jesterSell = ["Corruptaine", "Eternal Flame", "Hour Glass", "Icicle", "NULL", "Piece of Star",
                                    "Rainy Bottle", "Stella's Star", "Void Coin", "Wind Essence"]
}
