import Foundation
import DriftlineCore

@MainActor
func reelDetectorChecks(_ t: CheckRunner) {
    t.run("reel detector") {
        for name in ["ready", "reel-early", "reel-mid", "reel-late"] {
            let r = ReelBarDetector.read(Fixtures.load(name))
            let ok = r.map { $0.barLeft < $0.zoneStart && $0.zoneStart < $0.zoneEnd && $0.zoneEnd <= $0.barRight
                && $0.barLeft < $0.marker && $0.marker < $0.barRight } ?? false
            t.check("\(name): bar, zone and marker found", ok, "\(String(describing: r))")
        }
        for name in ["waiting-1", "waiting-2", "result", "reel-end", "fish-button", "walking"] {
            let r = ReelBarDetector.read(Fixtures.load(name))
            t.check("\(name): no bar", r == nil, "\(String(describing: r))")
        }
        for name in ["reel-mid", "reel-late"] {
            t.check("\(name): marker in zone", ReelBarDetector.read(Fixtures.load(name))?.markerInZone == true,
                    "\(String(describing: ReelBarDetector.read(Fixtures.load(name))))")
        }
        let early = ReelBarDetector.read(Fixtures.load("reel-early"))?.progress ?? -1
        let late = ReelBarDetector.read(Fixtures.load("reel-late"))?.progress ?? -1
        t.check("progress early low, late high", early >= 0 && early < 0.3 && late > 0.85, "early=\(early) late=\(late)")
        for s in [0.5, 1.5] {
            let r = ReelBarDetector.read(Fixtures.load("reel-mid").scaled(by: s))
            t.check("reel-mid at scale \(s): marker in zone", r?.markerInZone == true, "\(String(describing: r))")
        }
    }
}

@MainActor
func liveReelChecks(_ t: CheckRunner) {
    t.run("live reel frames (red box, empty bar)") {
        for name in ["live-red-1", "live-red-2", "live-red-3", "live-red-4", "live-orange-1"] {
            let r = ReelBarDetector.read(Fixtures.load(name))
            let ok = r.map { $0.barLeft < $0.zoneStart && $0.zoneStart < $0.zoneEnd && $0.zoneEnd <= $0.barRight && !$0.markerInZone && $0.marker < $0.zoneStart } ?? false
            t.check("\(name): bar, red box and marker (left of the box) found", ok, "\(String(describing: r))")
        }
        let r2 = ReelBarDetector.read(Fixtures.load("live-red-2"))
        t.check("live-red-2: bar spans ~0.30–0.70", r2.map { abs($0.barLeft - 0.30) < 0.02 && abs($0.barRight - 0.70) < 0.02 } ?? false, "\(String(describing: r2))")
        t.check("live-red-2: red box ~0.435–0.50", r2.map { abs($0.zoneStart - 0.435) < 0.02 && abs($0.zoneEnd - 0.50) < 0.03 } ?? false, "\(String(describing: r2))")
        t.check("live-red-2: marker at the far left", r2.map { abs($0.marker - 0.30) < 0.02 } ?? false, "\(String(describing: r2))")
    }
}
