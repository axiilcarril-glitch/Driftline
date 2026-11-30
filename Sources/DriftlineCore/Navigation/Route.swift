import Foundation

/// One recorded input: a game key, the right mouse button (turns the camera in Roblox), or a
/// relative mouse movement (turns the camera while the right button is held, or in shift-lock).
public struct RouteStep: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case key, rightButton, mouseMove }
    public var kind: Kind
    public var key: GameKey?
    public var down: Bool
    public var dx: Double
    public var dy: Double
    public var atMs: Int

    public init(key: GameKey, down: Bool, atMs: Int) {
        self.kind = .key; self.key = key; self.down = down; self.dx = 0; self.dy = 0; self.atMs = atMs
    }
    private init(kind: Kind, down: Bool, dx: Double, dy: Double, atMs: Int) {
        self.kind = kind; self.key = nil; self.down = down; self.dx = dx; self.dy = dy; self.atMs = atMs
    }

    public static func key(_ k: GameKey, down: Bool, atMs: Int) -> RouteStep { RouteStep(key: k, down: down, atMs: atMs) }
    public static func rightButton(down: Bool, atMs: Int) -> RouteStep { RouteStep(kind: .rightButton, down: down, dx: 0, dy: 0, atMs: atMs) }
    public static func mouseMove(dx: Double, dy: Double, atMs: Int) -> RouteStep { RouteStep(kind: .mouseMove, down: false, dx: dx, dy: dy, atMs: atMs) }

    /// Largest single mouse movement accepted (points); anything bigger is a recording glitch.
    public static let maxMoveStep = 400.0

    enum CodingKeys: String, CodingKey { case kind, key, down, dx, dy, atMs }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = c.lenient(.kind, Kind.key)       // routes saved before camera support had no kind
        key = try c.decodeIfPresent(GameKey.self, forKey: .key)
        down = c.lenient(.down, false)
        dx = c.lenient(.dx, 0.0)
        dy = c.lenient(.dy, 0.0)
        atMs = try c.decode(Int.self, forKey: .atMs)
    }
}

/// A recorded walk: key downs/ups with times relative to the start (taken right after a reset).
public struct Route: Codable, Equatable, Sendable {
    public var name: String
    public var steps: [RouteStep]
    public var durationMs: Int
    public init(name: String, steps: [RouteStep], durationMs: Int) { self.name = name; self.steps = steps; self.durationMs = durationMs }

    /// Drops mouse movement after the last key or right-button event: that is the pointer travelling
    /// to the Stop button, not part of the walk.
    public func trimmingTrailingMoves() -> Route {
        guard let lastInput = steps.lastIndex(where: { $0.kind != .mouseMove }) else { return self }
        let kept = Array(steps[...lastInput])
        return Route(name: name, steps: kept, durationMs: kept.last?.atMs ?? durationMs)
    }

    /// Steps in time order, every key and the right button released, no absurd mouse jumps.
    public var isValid: Bool {
        guard !steps.isEmpty, zip(steps, steps.dropFirst()).allSatisfy({ $0.atMs <= $1.atMs }) else { return false }
        var held = Set<GameKey>(), rightHeld = false
        for s in steps {
            switch s.kind {
            case .key:
                guard let k = s.key else { return false }
                if s.down { held.insert(k) } else { held.remove(k) }
            case .rightButton:
                rightHeld = s.down
            case .mouseMove:
                guard abs(s.dx) <= RouteStep.maxMoveStep, abs(s.dy) <= RouteStep.maxMoveStep else { return false }
            }
        }
        return held.isEmpty && !rightHeld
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
