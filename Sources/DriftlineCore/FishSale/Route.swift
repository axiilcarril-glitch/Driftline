import Foundation

/// One key press or release of a recorded route, `atMs` after the recording started.
public struct RouteStep: Codable, Equatable, Sendable {
    public var key: GameKey
    public var down: Bool
    public var atMs: Int
    public init(key: GameKey, down: Bool, atMs: Int) { self.key = key; self.down = down; self.atMs = atMs }
}

/// The owner's own way from the spawn to Captain Flarg (recorded once, replayed by every sale trip).
public struct FlargRoute: Codable, Equatable, Sendable {
    public var steps: [RouteStep]
    public var durationMs: Int
    public init(steps: [RouteStep], durationMs: Int) { self.steps = steps; self.durationMs = durationMs }
    public var presses: Int { steps.filter(\.down).count }
}

/// Records movement keys only: W A S D or ↑ ↓, Space and the ← → camera keys. Key repeats are ignored,
/// and keys still held when recording stops are released at that moment.
public struct RouteRecorder: Sendable {
    public static let allowed: [GameKey] = [.w, .a, .s, .d, .space, .left, .right, .up, .down]
    private var steps: [RouteStep] = []
    private var held = Set<GameKey>()
    public init() {}

    public mutating func key(code: UInt16, down: Bool, isRepeat: Bool, atMs: Int) {
        guard let k = Self.allowed.first(where: { $0.keyCode == code }), !isRepeat else { return }
        if down {
            guard !held.contains(k) else { return }
            held.insert(k)
        } else {
            guard held.contains(k) else { return }
            held.remove(k)
        }
        steps.append(RouteStep(key: k, down: down, atMs: max(0, atMs)))
    }

    public mutating func finish(atMs: Int) -> FlargRoute {
        for k in Self.allowed where held.contains(k) { steps.append(RouteStep(key: k, down: false, atMs: atMs)) }
        held.removeAll()
        return FlargRoute(steps: steps, durationMs: steps.isEmpty ? 0 : atMs)
    }
}
