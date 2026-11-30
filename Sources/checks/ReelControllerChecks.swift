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
        case .tap: marker += tap
        case .press: holding = true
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
            if c.decide(r, at: Double(i) / 30) == .tap { presses += 1 }
        }
        t.check("tap rate limited to maxTapsPerSecond", presses <= 10 && presses >= 8, "\(presses)")

        // Measured on the owner's game: a click pushes the line ~5% of the bar, it falls back ~30%/s.
        // At 30 fps the controller must tap several times per second, never alternate press/release.
        var c2 = ReelController(ReelTuning(mode: .tap))
        var taps = 0
        for i in 0..<30 {
            let r = ReelReading(barY: 0.5, barLeft: 0.3, barRight: 0.7, zoneStart: 0.43, zoneEnd: 0.50, marker: 0.35, progress: nil)
            let a = c2.decide(r, at: Double(i) / 30)
            if a == .tap { taps += 1 }
            t.check("tap mode never sends press/release", a != .press && a != .release)
        }
        t.check("line well behind the box: ≥ 8 taps per second", taps >= 8, "\(taps)")
    }
}

@MainActor
func tapRateChecks(_ t: CheckRunner) {
    t.run("tap rate") {
        t.check("default allows 30 taps per second", ReelTuning().maxTapsPerSecond == 30)
        let old = try JSONDecoder().decode(ReelTuning.self, from: Data(#"{"mode":"tap","maxTapsPerSecond":12,"lead":0.04}"#.utf8))
        t.check("settings saved with the old default (12) are upgraded", old.maxTapsPerSecond == 30, "\(old.maxTapsPerSecond)")
        let custom = try JSONDecoder().decode(ReelTuning.self, from: Data(#"{"maxTapsPerSecond":20}"#.utf8))
        t.check("a custom rate is kept", custom.maxTapsPerSecond == 20)
    }
}
