import Foundation

public enum FishRarity: String, Codable, CaseIterable, Sendable {
    case common = "Common", uncommon = "Uncommon", rare = "Rare", legendary = "Legendary"
    /// Sea pearls: rarity not announced yet.
    case special = "Special"
    /// Not fish (Old Boot…).
    case junk = "Junk"

    /// Sell-price multiplier (nil when unknown).
    public var multiplier: Double? {
        switch self {
        case .common: 1
        case .uncommon: 1.5
        case .rare: 2
        case .legendary: 2.5
        case .special, .junk: nil
        }
    }
}

public struct FishInfo: Sendable, Hashable, Identifiable {
    public let name: String
    public let rarity: FishRarity
    /// The only biome it can be caught in (nil = any biome).
    public let biome: String?
    public var id: String { name }
}

/// Mutation = the biome the fish was caught in; shown as a coloured word before its name
/// ("Tainted Rosefin", owner's screenshot 2026-12-01).
public enum FishMutation: String, CaseIterable, Sendable {
    case ruffled = "Ruffled", crusted = "Crusted", slick = "Slick", rough = "Rough", charred = "Charred",
         shimmering = "Shimmering", tainted = "Tainted", hollow = "Hollow", lucid = "Lucid", fragmented = "Fragmented"

    public var biome: String {
        switch self {
        case .ruffled: "Windy"
        case .crusted: "Snowy"
        case .slick: "Rainy"
        case .rough: "Sandstorm"
        case .charred: "Hell"
        case .shimmering: "Starfall"
        case .tainted: "Corruption"
        case .hollow: "Null"
        case .lucid: "Dreamspace"
        case .fragmented: "Glitched"
        }
    }

    public var multiplier: Double {
        switch self {
        case .ruffled, .crusted, .slick: 1.5
        case .rough: 2
        case .charred: 2.5
        case .shimmering: 3
        case .tainted: 3.5
        case .hollow: 4
        case .lucid: 4.5
        case .fragmented: 5
        }
    }
}

/// Every fish (Sol's RNG fishing guides, April 2026: roonby.com, techwiser.com). Names as in game.
public enum FishCatalog {
    private static func f(_ n: String, _ r: FishRarity, _ b: String? = nil) -> FishInfo { FishInfo(name: n, rarity: r, biome: b) }

    public static let all: [FishInfo] = [
        f("Flounder", .common), f("Stonefish", .common), f("Silverfin", .common), f("Emberfin", .common), f("Rosefin", .common),
        f("Shrimprite", .common), f("Piranha", .common), f("Tunavax", .common), f("Zebream", .common),
        f("Coelacanth", .common, "Snowy"), f("Flying Fish", .common, "Windy"), f("Skull Piranha", .common, "Sandstorm"),
        f("Ghost Shark", .common, "Starfall"), f("Vanta Sunfish", .common, "Null"), f("Wolf Eel", .common, "Corruption"),

        f("Gwrasse", .uncommon), f("Bluetang", .uncommon), f("Moonfish", .uncommon), f("Duskray", .uncommon), f("Octo", .uncommon),
        f("Squibby", .uncommon), f("Crabbie", .uncommon), f("Turtlo", .uncommon),
        f("Wahoo", .uncommon, "Windy"), f("Bluefin Tuna", .uncommon, "Snowy"), f("Monk Fish", .uncommon, "Rainy"),
        f("Obsidian Tiger Oscar", .uncommon, "Hell"), f("Tripod Fish", .uncommon, "Starfall"), f("Skull Seahorse", .uncommon, "Sandstorm"),
        f("Hand Fish", .uncommon, "Corruption"), f("Ocean Sunfish Fry", .uncommon, "Starfall"), f("Marine Angelfish", .uncommon, "Heaven"),

        f("Spiraldrift", .rare), f("Spinepuff", .rare), f("Marlin", .rare), f("Sunfish", .rare),
        f("Pelican Eel", .rare, "Rainy"), f("Skull Mackerel", .rare, "Sandstorm"), f("Magma Discus", .rare, "Hell"),
        f("Barreleye", .rare, "Starfall"), f("Freshwater Angelfish", .rare, "Heaven"), f("Betta", .rare, "Null"),
        f("Saw Shark", .rare, "Null"), f("Sailfish", .rare, "Windy"),

        f("Sharko", .legendary),
        f("Striped Marlin", .legendary, "Windy"), f("Goblin Shark", .legendary, "Rainy"), f("Dragon Fish", .legendary, "Corruption"),
        f("Antarctic Icefish", .legendary, "Snowy"), f("Ripsaw Catfish", .legendary, "Hell"), f("Angel Shark", .legendary, "Heaven"),
        f("Starfish", .legendary, "Starfall"), f("Vanta Ray", .legendary, "Null"), f("Skull Moray Eel", .legendary, "Sandstorm"),
        f("Umbrella Octopus", .legendary, "Rainy"), f("Clione", .legendary, "Heaven"),

        f("Sea Pearl", .special), f("Abyssal Sea Pearl", .special),
        f("Old Boot", .junk),
    ]

    public static func fish(in rarity: FishRarity) -> [FishInfo] { all.filter { $0.rarity == rarity } }
}

public enum SaleDecision: Equatable, Sendable { case sell, keep }

/// What may be sold. A fish is sold only when BOTH its species and its mutation are set to sell
/// (owner, 2026-12-01). Anything not recognised is kept.
public struct FishSaleConfig: Codable, Equatable, Sendable {
    /// The "no mutation" choice in `sellMutations`.
    public static let noMutation = "None"

    /// Sell every fish, without looking at the lists (owner 2026-12-03: what most players want).
    public var sellEverything = true
    public var sellFish: Set<String>
    public var sellMutations: Set<String>
    /// Go to Captain Flarg when the inventory is full (selling can't be undone: off by default).
    public var autoSell = false
    /// The owner's recorded way to Captain Flarg (nil: Driftline walks straight and searches).
    public var route: FlargRoute?

    /// Defaults: Common, Uncommon and junk sold; Rare, Legendary, pearls and every mutated fish kept.
    public init() {
        sellFish = Set(FishCatalog.all.filter { [.common, .uncommon, .junk].contains($0.rarity) }.map(\.name))
        sellMutations = [Self.noMutation]
    }

    enum CodingKeys: String, CodingKey { case sellEverything, sellFish, sellMutations, autoSell, route }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FishSaleConfig()
        sellFish = c.lenient(.sellFish, d.sellFish)
        sellMutations = c.lenient(.sellMutations, d.sellMutations)
        autoSell = c.lenient(.autoSell, d.autoSell)
        route = (try? c.decodeIfPresent(FlargRoute.self, forKey: .route)) ?? nil
        // Settings from before this choice keep their lists, unless every box was already ticked.
        let hadLists = c.contains(.sellFish) || c.contains(.sellMutations)
        sellEverything = (try? c.decodeIfPresent(Bool.self, forKey: .sellEverything)) ?? (hadLists ? sellsEverything : true)
    }

    /// The game font makes OCR read "a" as "o": compare letters only, with o and a folded together.
    /// Also i/l and c/g, which OCR mixes up in the shop ("Turtio", "Cwrosse", owner 18:45). Both sides are
    /// folded the same way, so names stay distinct; anything unrecognised is still kept.
    static func fold(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "o", with: "a").replacingOccurrences(of: "i", with: "l")
            .replacingOccurrences(of: "c", with: "g").filter { $0.isLetter }
    }

    /// Splits a name read in the shop ("Tainted Rosefin") into its mutation and species.
    public static func parse(_ name: String) -> (mutation: FishMutation?, fish: FishInfo)? {
        let n = fold(name)
        for m in FishMutation.allCases {
            let p = fold(m.rawValue)
            if n.hasPrefix(p), let fish = FishCatalog.all.first(where: { fold($0.name) == String(n.dropFirst(p.count)) }) { return (m, fish) }
        }
        if let fish = FishCatalog.all.first(where: { fold($0.name) == n }) { return (nil, fish) }
        // One letter misread ("Duskrov", "Ouskroy" for Duskray, owner 23:49), when only one fish is that close.
        guard n.count >= 5 else { return nil }
        var hits: [(FishMutation?, FishInfo)] = []
        for fish in FishCatalog.all {
            let f = fold(fish.name)
            if distance(n, f) <= 1 { hits.append((nil, fish)) }
            for m in FishMutation.allCases where distance(n, fold(m.rawValue) + f) <= 1 { hits.append((m, fish)) }
        }
        return hits.count == 1 ? (hits[0].0, hits[0].1) : nil
    }

    /// Edit distance (insert, delete, replace).
    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        guard abs(a.count - b.count) <= 1 else { return 2 }
        var prev = Array(0...b.count)
        for i in 1...max(a.count, 1) where !a.isEmpty {
            var cur = [i] + [Int](repeating: 0, count: b.count)
            for j in 1...max(b.count, 1) where !b.isEmpty {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }

    /// Every fish and every mutation (and "no mutation") ticked: Sell All is the same thing, faster.
    public var sellsEverything: Bool {
        FishCatalog.all.allSatisfy { sellFish.contains($0.name) }
            && sellMutations.contains(Self.noMutation) && FishMutation.allCases.allSatisfy { sellMutations.contains($0.rawValue) }
    }

    public func decision(for name: String) -> SaleDecision {
        if sellEverything { return name.trimmingCharacters(in: .whitespaces).isEmpty ? .keep : .sell }
        guard let (mutation, fish) = Self.parse(name) else { return .keep }
        let mutationOK = sellMutations.contains(mutation?.rawValue ?? Self.noMutation)
        return sellFish.contains(fish.name) && mutationOK ? .sell : .keep
    }
}
