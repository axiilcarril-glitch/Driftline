import Foundation
import DriftlineCore

/// A toy reel minigame: the marker falls left, taps push it right (or holding pushes it right),
/// and a zone of width 0.15 drifts sinusoidally along the bar.
@MainActor
func simulateReel(mode: ReelTuning.Mode, speed: Double) -> Double {
    var c = ReelController(ReelTuning(mode: mode))
    var marker = 0.3, holding = false, inZone = 0
    let fps = 30.0, frames = Int(6 * fps)
    let fall = 0.35 * speed, tap = 0.06 * speed, push = 0.75 * speed, period = 3.0 / speed
    for i in 0..<frames {
        let t = Double(i) / fps
        let center = 0.5 + 0.15 * sin(2 * .pi * t / period)
        let r = ReelReading(barY: 0.5, barLeft: 0.2, barRight: 0.8,
                            zoneStart: 0.2 + 0.6 * (center - 0.075), zoneEnd: 0.2 + 0.6 * (center + 0.075),
                            marker: 0.2 + 0.6 * marker, progress: nil)
        if r.markerInZone { inZone += 1 }
        switch c.decide(r, at: t) {
        case .press: if mode == .tap { marker += tap } else { holding = true }
        case .release: holding = false
        case .none: break
        }
        marker += (holding ? push - fall : -fall) / fps
        marker = min(1, max(0, marker))
    }
    return Double(inZone) / Double(frames)
}

@MainActor
func reelControllerChecks(_ t: CheckRunner) {
    t.run("reel controller") {
        for mode in [ReelTuning.Mode.tap, .hold] {
            for speed in [1.0, 2.0] {
                let share = simulateReel(mode: mode, speed: speed)
                t.check("\(mode) at speed \(speed): marker in zone ≥ 60%", share >= 0.6, String(format: "%.0f%%", share * 100))
            }
        }
        var c = ReelController(ReelTuning(mode: .tap, maxTapsPerSecond: 10))
        var presses = 0
        for i in 0..<30 {   // marker far left of zone for one second at 30 fps
            let r = ReelReading(barY: 0.5, barLeft: 0, barRight: 1, zoneStart: 0.8, zoneEnd: 0.9, marker: 0.1, progress: nil)
            if c.decide(r, at: Double(i) / 30) == .press { presses += 1 }
        }
        t.check("tap rate limited to maxTapsPerSecond", presses <= 10 && presses >= 8, "\(presses)")
    }
}
