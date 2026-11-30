public enum RobloxLogEvent: Equatable, Sendable {
    case biome(String)
    case equipped(String?)
    case inMainMenu
}

public struct BiomeChange: Equatable, Sendable {
    public let from: String?
    public let to: String
    public init(from: String?, to: String) { self.from = from; self.to = to }
}

/// Turns a stream of biome events into changes only.
public struct BiomeTracker: Sendable {
    public private(set) var current: String?
    public init() {}
    public mutating func ingest(_ e: RobloxLogEvent) -> BiomeChange? {
        guard case .biome(let name) = e, name != current else { return nil }
        defer { current = name }
        return BiomeChange(from: current, to: name)
    }
}
