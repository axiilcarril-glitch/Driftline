import Foundation

public struct RouteStep: Codable, Equatable, Sendable {
    public var key: GameKey
    public var down: Bool
    public var atMs: Int
    public init(key: GameKey, down: Bool, atMs: Int) { self.key = key; self.down = down; self.atMs = atMs }
}

/// A recorded walk: key downs/ups with times relative to the start (taken right after a reset).
public struct Route: Codable, Equatable, Sendable {
    public var name: String
    public var steps: [RouteStep]
    public var durationMs: Int
    public init(name: String, steps: [RouteStep], durationMs: Int) { self.name = name; self.steps = steps; self.durationMs = durationMs }

    /// Steps in time order and every key that goes down comes back up.
    public var isValid: Bool {
        guard !steps.isEmpty, zip(steps, steps.dropFirst()).allSatisfy({ $0.atMs <= $1.atMs }) else { return false }
        var held = Set<GameKey>()
        for s in steps { if s.down { held.insert(s.key) } else { held.remove(s.key) } }
        return held.isEmpty
    }
}

public struct RouteStore: Sendable {
    public let directory: URL
    public init(directory: URL = ConfigStore.defaultDirectory.appendingPathComponent("routes", isDirectory: true)) {
        self.directory = directory
    }
    public func url(_ name: String) -> URL { directory.appendingPathComponent(name + ".json") }

    public func load(_ name: String) -> Route? {
        guard let d = try? Data(contentsOf: url(name)), let r = try? JSONDecoder().decode(Route.self, from: d), r.isValid else { return nil }
        return r
    }

    public func save(_ r: Route) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(r).write(to: url(r.name), options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url(r.name).path)
    }
}
