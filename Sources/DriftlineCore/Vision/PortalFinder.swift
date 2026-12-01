import Foundation

/// The big red portal near the spawn: the landmark that fixes the camera's direction before the
/// route to Captain Flarg (owner, 2026-12-01: the camera isn't always facing the same way).
public enum PortalFinder {
    @inline(__always) static func isPortalRed(_ p: (r: Int, g: Int, b: Int)) -> Bool {
        p.r > 150 && p.g < 70 && p.b < 80 && p.r - max(p.g, p.b) > 110
    }

    /// Horizontal centre of the portal (0–1 of the window), or nil when it isn't in view.
    /// It covers ~1 % of the window when visible; other saturated reds (the player's name in the
    /// leaderboard, top-right) are excluded or far smaller.
    public static func find(_ img: RGBAImage) -> Double? {
        let w = img.width, h = img.height, step = 3
        guard w > 50, h > 50 else { return nil }
        var columns = [Int](repeating: 0, count: w / step + 1), sampled = 0
        for y in stride(from: Int(Double(h) * 0.12), to: Int(Double(h) * 0.85), by: step) {
            for x in stride(from: Int(Double(w) * 0.03), to: Int(Double(w) * 0.97), by: step) {
                sampled += 1
                if Double(x) > Double(w) * 0.75 && Double(y) < Double(h) * 0.16 { continue }   // leaderboard
                if isPortalRed(img[x, y]) { columns[x / step] += 1 }
            }
        }
        // The largest group of neighbouring red columns.
        let gap = max(2, w / step / 50)
        var best: (sum: Int, weighted: Int) = (0, 0), cur: (sum: Int, weighted: Int) = (0, 0), lastHit = -10_000
        for (i, n) in columns.enumerated() where n > 0 {
            if i - lastHit > gap { cur = (0, 0) }
            cur.sum += n; cur.weighted += n * i; lastHit = i
            if cur.sum > best.sum { best = cur }
        }
        guard best.sum * 500 >= sampled else { return nil }          // at least 0.2 % of the window
        return Double(best.weighted) / Double(best.sum) * Double(step) / Double(w)
    }
}

/// Turns the camera with ← → until the portal is centred.
public enum CameraAim {
    public static let tolerance = 0.04

    /// The key to press and for how long; nil once the portal is centred.
    public static func step(portalX: Double?) -> (key: GameKey, ms: Int)? {
        guard let x = portalX else { return (.right, 150) }               // not in view: keep turning
        let dx = x - 0.5
        guard abs(dx) > tolerance else { return nil }
        // ~150 ms turns about a fifth of the screen width; shorter steps when close (no overshoot).
        return (dx < 0 ? .left : .right, min(200, max(40, Int(abs(dx) * 600))))
    }
}

/// Centres the portal with ← → presses that adapt (owner 2026-12-01 14:24: fixed-length presses
/// bounced from one side to the other forever). Each press is sized from the turn speed measured on
/// the previous one, aiming a little short; every time the portal switches sides, presses get at
/// most half as long.
public struct CameraAimer: Sendable {
    public enum Step: Equatable, Sendable { case turn(GameKey, Int), done(centred: Bool) }
    public static let tolerance = 0.04

    private var lastX: Double?
    private var lastMs = 0
    private var lastSign = 0
    /// Measured turn speed: screen fraction per millisecond.
    private var rate: Double?
    private var maxMs = 200
    private var flips = 0
    private var searching = 0
    public init() {}

    public mutating func next(portalX x: Double?) -> Step {
        guard let x else {
            // Not in view: turn steadily to find it.
            searching += 1
            lastX = nil; lastMs = 0
            return searching > 30 ? .done(centred: false) : .turn(.right, 150)
        }
        let dx = x - 0.5
        if let lx = lastX, lastMs > 0, abs(x - lx) > 0.003 { rate = abs(x - lx) / Double(lastMs) }
        if abs(dx) <= Self.tolerance { return .done(centred: true) }
        let sign = dx < 0 ? -1 : 1
        if lastSign != 0, sign != lastSign { flips += 1; maxMs = max(10, lastMs / 2) }
        if flips >= 8 { return .done(centred: abs(dx) <= 0.08) }
        var ms = rate.map { Int(abs(dx) / $0 * 0.7) } ?? Int(abs(dx) * 300)
        ms = min(maxMs, max(10, ms))
        lastX = x; lastMs = ms; lastSign = sign
        // Portal left of centre: turn the camera left (the portal moves right on screen).
        return .turn(sign < 0 ? .left : .right, ms)
    }
}
