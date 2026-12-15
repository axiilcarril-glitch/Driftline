/// What to do once the fish inventory is full (owner 2026-12-03): never stop the whole macro.
/// If the fish can't be sold, fishing stops but merchants, potions, biome items, captures and the
/// aura lock keep going.
public enum FullInventory: Equatable, Sendable {
    case fishAgain
    case keepGoingWithoutFishing(String)

    public static func next(autoSell: Bool, sale: (summary: String, sold: Int)?) -> FullInventory {
        guard autoSell else { return .keepGoingWithoutFishing("Inventory full and auto-sell is off") }
        guard let sale else { return .keepGoingWithoutFishing("Inventory full and the fish couldn't be sold to Captain Flarg") }
        guard sale.sold > 0 else { return .keepGoingWithoutFishing("Inventory full and nothing could be sold") }
        return .fishAgain
    }
}

/// Something fishing needs couldn't be found: the fishing spot, or the way back to it (owner 2026-12-04:
/// "if it can't find something it's looking for, it continues with the rest"). Fishing stops; merchants,
/// potions, biome items, captures and the aura lock keep going.
public struct LostFishing: Error, Equatable, Sendable {
    public let why: String
    public init(_ why: String) { self.why = why }
    public var notice: String { "\(why). Fishing stopped; merchants, potions and the rest keep going" }
}
