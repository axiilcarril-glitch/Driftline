public struct ReelTuning: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, Sendable { case tap, hold }
    public var mode: Mode
    public var maxTapsPerSecond: Double
    /// Dead band around the zone centre, as a fraction of the bar.
    public var lead: Double

    public init(mode: Mode = .tap, maxTapsPerSecond: Double = 30, lead: Double = 0.04) {
        self.mode = mode; self.maxTapsPerSecond = maxTapsPerSecond; self.lead = lead
    }

    enum CodingKeys: String, CodingKey { case mode, maxTapsPerSecond, lead }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ReelTuning()
        mode = c.lenient(.mode, d.mode)
        let rate = c.lenient(.maxTapsPerSecond, d.maxTapsPerSecond)
        // 12 was the first default, far too slow for the game (measured): upgrade it.
        maxTapsPerSecond = rate == 12 ? d.maxTapsPerSecond : rate
        lead = c.lenient(.lead, d.lead)
    }
}

/// tap = one full click (down and up); press/release = hold the button (hold mode only).
public enum ReelAction: Equatable, Sendable { case tap, press, release, none }

/// Keeps the marker on the moving zone: push when the (predicted) marker is left of the zone
/// centre, let go when it is right of it. Works from positions only, so game speed doesn't matter.
public struct ReelController: Sendable {
    private let tuning: ReelTuning
    private var last: (marker: Double, time: Double)?
    private var pressed = false
    private var lastTap = -Double.infinity

    public init(_ tuning: ReelTuning) { self.tuning = tuning }

    public mutating func decide(_ r: ReelReading, at time: Double) -> ReelAction {
        let span = max(1e-6, r.barRight - r.barLeft)
        let m = (r.marker - r.barLeft) / span
        // Taps jump the marker forward, so aim a little before the zone centre in tap mode.
        let aim = tuning.mode == .tap ? r.zoneStart + (r.zoneEnd - r.zoneStart) * 0.35 : r.zoneCenter
        let target = (aim - r.barLeft) / span
        var velocity = 0.0
        if let l = last, time > l.time { velocity = (m - l.marker) / (time - l.time) }
        last = (m, time)
        let predicted = m + velocity * 0.1

        switch tuning.mode {
        case .hold:
            if predicted < target - tuning.lead, !pressed { pressed = true; return .press }
            if predicted > target + tuning.lead, pressed { pressed = false; return .release }
            return .none
        case .tap:
            // Each click nudges the line forward; keep clicking while it's behind the target.
            if predicted < target - tuning.lead, time - lastTap >= 1 / tuning.maxTapsPerSecond - 1e-9 {
                lastTap = time
                return .tap
            }
            return .none
        }
    }
}
