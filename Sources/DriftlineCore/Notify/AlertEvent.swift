import Foundation

public enum AlertCategory: Sendable { case biomes, merchants, errors, auras, crafting, test }

public enum AlertEvent: Equatable, Sendable {
    case biome(BiomeChange)
    case merchant(name: String)
    case stopped(reason: String)
    case error(String)
    /// "Send test": names the message types this webhook is set to receive (owner, 2026-12-02).
    case webhookTest(kinds: [String])
    /// A new aura in the chat's Server tab (owner, 2026-12-02).
    case aura(AuraFound)
    /// The update on a craft at Jake's (owner 2026-12-15).
    case craft(name: String, text: String)

    public static func test(_ hook: WebhookConfig) -> AlertEvent { .webhookTest(kinds: hook.kinds) }

    public var isStop: Bool { if case .stopped = self { true } else { false } }

    public var category: AlertCategory {
        switch self {
        case .biome: .biomes
        case .merchant: .merchants
        case .stopped, .error: .errors
        case .webhookTest: .test
        case .aura: .auras
        case .craft: .crafting
        }
    }

    public var title: String {
        switch self {
        case .biome(let c): "Biome: \(c.to)"
        case .merchant(let n): "Merchant: \(n)"
        case .stopped: "Driftline stopped"
        case .error: "Driftline error"
        case .webhookTest(let k): k.isEmpty ? "Test" : "Test: " + k.joined(separator: ", ")
        case .aura(let a): "Aura: \(a.aura)"
        case .craft(let n, _): "Crafting: \(n)"
        }
    }

    public var detail: String {
        switch self {
        case .biome(let c): c.from.map { "\($0) → \(c.to)" } ?? "Now \(c.to)"
        case .merchant(let n): "\(n) has arrived."
        case .stopped(let r): r
        case .error(let m): m
        case .webhookTest(let k): k.isEmpty ? "This webhook works, but nothing is ticked: it will receive nothing."
            : "This webhook works. It will receive: " + k.joined(separator: ", ") + "."
        case .craft(_, let text): text
        case .aura(let a): (a.player.isEmpty ? "" : "\(a.player) found ") + "\(a.aura), 1 in \(a.rarity.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US"))))"
        }
    }
}
