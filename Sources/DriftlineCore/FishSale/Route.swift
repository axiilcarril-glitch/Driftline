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
    /// Presses of ← or →, which turn the camera.
    public var turns: Int { steps.filter { $0.down && ($0.key == .left || $0.key == .right) }.count }
}

/// Records movement keys only: W A S D or ↑ ↓, Space and the ← → camera keys. Key repeats are ignored,
/// and keys still held when recording stops are released at that moment. A key already held when listening
/// starts (only its repeats or its release are seen) counts as held from the start: ignoring it lost the
/// first camera turn (owner 2026-12-16).
public struct RouteRecorder: Sendable {
    public static let allowed: [GameKey] = [.w, .a, .s, .d, .space, .left, .right, .up, .down]
    private var steps: [RouteStep] = []
    private var held = Set<GameKey>()
    private var seen = Set<GameKey>()
    public init() {}

    public mutating func key(code: UInt16, down: Bool, isRepeat: Bool, atMs: Int) {
        guard let k = Self.allowed.first(where: { $0.keyCode == code }) else { return }
        if seen.insert(k).inserted, isRepeat || !down {
            steps.insert(RouteStep(key: k, down: true, atMs: 0), at: 0)
            held.insert(k)
        }
        guard !isRepeat else { return }
        if down {
            guard !held.contains(k) else { return }
            held.insert(k)
        } else {
            guard held.contains(k) else { return }
            held.remove(k)
        }
        steps.append(RouteStep(key: k, down: down, atMs: max(0, atMs)))
    }

    /// `readyMs`: when the camera was confirmed set, which is where a replay starts. Keys pressed before it
    /// are kept: the route then starts at the first of them.
    public mutating func finish(atMs: Int, readyMs: Int = 0) -> FlargRoute {
        for k in Self.allowed where held.contains(k) { steps.append(RouteStep(key: k, down: false, atMs: atMs)) }
        held.removeAll()
        let origin = min(readyMs, steps.first?.atMs ?? 0)
        let shifted = steps.map { RouteStep(key: $0.key, down: $0.down, atMs: $0.atMs - origin) }
        return FlargRoute(steps: shifted, durationMs: steps.isEmpty ? 0 : atMs - origin)
    }
}
