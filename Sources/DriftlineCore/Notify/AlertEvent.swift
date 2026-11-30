import Foundation

public enum AlertCategory: Sendable { case biomes, merchants, errors }

public enum AlertEvent: Equatable, Sendable {
    case biome(BiomeChange)
    case merchant(name: String)
    case stopped(reason: String)
    case error(String)

    public var category: AlertCategory {
        switch self {
        case .biome: .biomes
        case .merchant: .merchants
        case .stopped, .error: .errors
        }
    }

    public var title: String {
        switch self {
        case .biome(let c): "Biome: \(c.to)"
        case .merchant(let n): "Merchant: \(n)"
        case .stopped: "Driftline stopped"
        case .error: "Driftline error"
        }
    }

    public var detail: String {
        switch self {
        case .biome(let c): c.from.map { "\($0) → \(c.to)" } ?? "Now \(c.to)"
        case .merchant(let n): "\(n) has arrived."
        case .stopped(let r): r
        case .error(let m): m
        }
    }
}
