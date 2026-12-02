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

@MainActor
func bgraChecks(_ t: CheckRunner) {
    t.run("video frames (BGRA)") {
        // 2×1 image with padding: pixel 0 = pure red, pixel 1 = teal; rows padded to 16 bytes.
        let row: [UInt8] = [0, 0, 255, 255,   170, 170, 36, 255,   9, 9, 9, 9, 9, 9, 9, 9]
        let img = RGBAImage(bgra: row, width: 2, height: 1, bytesPerRow: 16)
        t.check("red pixel converted", img[0, 0] == (r: 255, g: 0, b: 0), "\(img[0, 0])")
        t.check("teal pixel converted", img[1, 0] == (r: 36, g: 170, b: 170), "\(img[1, 0])")
        t.check("padding dropped", img.pixels.count == 8)
    }
}

@MainActor
func darkFillChecks(_ t: CheckRunner) {
    t.run("dark teal line fill") {
        // Synthetic bar: grey frame, DARK teal fill from the left to the line, a red box further right.
        let w = 400, h = 400
        var px = [UInt8](repeating: 0, count: w * h * 4)
        func set(_ x: Int, _ y: Int, _ c: (UInt8, UInt8, UInt8)) { let i = (y * w + x) * 4; px[i] = c.0; px[i+1] = c.1; px[i+2] = c.2; px[i+3] = 255 }
        for y in 0..<h { for x in 0..<w { set(x, y, (5, 5, 8)) } }
        for x in 100...300 { set(x, 100, (130, 131, 130)); set(x, 140, (130, 131, 130)) }
        // Its progress bar just below (every real reel bar has one), a little narrower.
        for x in 115...285 { set(x, 160, (130, 131, 130)); set(x, 175, (130, 131, 130)) }
        for y in 101..<140 {
            for x in 101...199 { set(x, y, (30, 118, 128)) }      // dark teal fill (the player's line)
            for x in 220...250 { set(x, y, (131, 30, 36)) }       // the red box
        }
        for y in 70...92 { for x in 196...204 { set(x, y, (255, 255, 255)) } }   // marker icon above the bar
        let r = ReelBarDetector.read(RGBAImage(width: w, height: h, pixels: px))
        t.check("the box is the red part, not the teal fill", r.map { abs($0.zoneStart - 0.55) < 0.02 && abs($0.zoneEnd - 0.63) < 0.02 } ?? false, "\(String(describing: r))")
        t.check("line at the end of the fill", r.map { abs($0.marker - 0.5) < 0.02 && !$0.markerInZone } ?? false, "\(String(describing: r))")
    }
}

@MainActor
func glowChecks(_ t: CheckRunner) {
    t.run("bright character above the bar") {
        let r = ReelBarDetector.read(Fixtures.load("live-teal-glow"))
        t.check("line at the end of the teal fill (0.37), not the glowing gadget (0.53)", r.map { abs($0.marker - 0.37) < 0.02 } ?? false, "\(String(describing: r))")
        t.check("green box 0.47–0.53", r.map { abs($0.zoneStart - 0.47) < 0.02 && abs($0.zoneEnd - 0.535) < 0.02 } ?? false, "\(String(describing: r))")
    }
}

/// Owner (2026-12-01): "the fishing tends to overreel by a very little bit". Where the teal line
/// covers the green box the colour turns mint; that part was taken for line only, so the box looked
/// like a thin strip just past the line and Driftline kept clicking.
@MainActor
func overlapChecks(_ t: CheckRunner) {
    t.run("line over the green box (mint overlap)") {
        let r = ReelBarDetector.read(Fixtures.load("live-green-overlap"))
        t.check("box starts where the mint overlap starts (~0.51)", r.map { $0.zoneStart > 0.495 && $0.zoneStart < 0.52 } ?? false, "\(String(describing: r))")
        t.check("box ends after the line (~0.565)", r.map { $0.zoneEnd > 0.555 && $0.zoneEnd < 0.575 } ?? false, "\(String(describing: r))")
        t.check("line ~0.553 and inside the box", r.map { $0.marker > 0.545 && $0.marker < 0.56 && $0.markerInZone } ?? false, "\(String(describing: r))")
        var c = ReelController(ReelTuning())
        let a = r.map { c.decide($0, at: 0) }
        t.check("line near the end of the box: no click", a == ReelAction.none, "\(String(describing: a))")
    }
}

/// Owner (2026-12-01): "the colour of the ground/sky depending on the biome is influencing the
/// fishing". Lost fish today: the line over a red box turns mauve (neither box nor line), and a
/// darker green box was taken for the line itself.
@MainActor
func boxColourChecks(_ t: CheckRunner) {
    t.run("box colours (red overlap, dark green box)") {
        let a = ReelBarDetector.read(Fixtures.load("live-red-overlap"))
        t.check("red: box ~0.405–0.468 (mauve overlap counts as box)", a.map { abs($0.zoneStart - 0.405) < 0.01 && abs($0.zoneEnd - 0.468) < 0.01 } ?? false, "\(String(describing: a))")
        t.check("red: line ~0.46, inside the box", a.map { abs($0.marker - 0.46) < 0.01 && $0.markerInZone } ?? false, "\(String(describing: a))")
        let b = ReelBarDetector.read(Fixtures.load("live-dark-green"))
        t.check("dark green: box ~0.53–0.595", b.map { abs($0.zoneStart - 0.53) < 0.01 && abs($0.zoneEnd - 0.595) < 0.01 } ?? false, "\(String(describing: b))")
        t.check("dark green: line ~0.424, behind the box", b.map { abs($0.marker - 0.424) < 0.01 && !$0.markerInZone } ?? false, "\(String(describing: b))")
        // Dark starry sky: the line looks bluer than usual, the box is navy blue (half hidden by the digits).
        let c = ReelBarDetector.read(Fixtures.load("live-night-navy"))
        t.check("night: box ends ~0.548", c.map { abs($0.zoneEnd - 0.548) < 0.01 && $0.zoneStart > 0.475 && $0.zoneStart < 0.515 } ?? false, "\(String(describing: c))")
        t.check("night: line ~0.395, behind the box", c.map { abs($0.marker - 0.395) < 0.01 && !$0.markerInZone } ?? false, "\(String(describing: c))")
        // Line over a blue box: only a slightly different blue (98,181,191 → 97,175,214).
        let d = ReelBarDetector.read(Fixtures.load("live-blue-overlap"))
        t.check("blue: box ~0.429–0.486", d.map { abs($0.zoneStart - 0.429) < 0.01 && abs($0.zoneEnd - 0.486) < 0.01 } ?? false, "\(String(describing: d))")
        t.check("blue: line ~0.482, inside the box", d.map { abs($0.marker - 0.482) < 0.01 && $0.markerInZone } ?? false, "\(String(describing: d))")
    }
}

/// Owner (2026-12-01 12:17): bright daylight, see-through panel: the white floor tiles behind it form
/// light rectangles that were taken for the reel bar (fish lost, then clicks on the cast prompt).
@MainActor
func brightSceneChecks(_ t: CheckRunner) {
    t.run("bright scene behind the panel") {
        let r = ReelBarDetector.read(Fixtures.load("live-bright-tiles"))
        t.check("the real bar ~0.30–0.70 is used", r.map { abs($0.barLeft - 0.298) < 0.01 && abs($0.barRight - 0.70) < 0.01 } ?? false, "\(String(describing: r))")
        // The box spans 0.486–0.549 (measured), but the timer digits cover its first ~2 %: the visible start is enough.
        t.check("box ~0.49–0.549", r.map { $0.zoneStart > 0.484 && $0.zoneStart < 0.50 && abs($0.zoneEnd - 0.549) < 0.01 } ?? false, "\(String(describing: r))")
        t.check("line at the far right (~0.697), past the box", r.map { abs($0.marker - 0.697) < 0.01 && !$0.markerInZone } ?? false, "\(String(describing: r))")
        let none = ReelBarDetector.read(Fixtures.load("live-bright-cast-prompt"))
        t.check("cast prompt over bright tiles: no reel bar", none == nil, "\(String(describing: none))")
    }
}

/// Owner (2026-12-01 12:50): "fishing is broken again" — snowy floor tiles across the whole picture
/// made fake bars 74 % wide (two fish lost), and a fading window was read as a bar.
@MainActor
func snowTileChecks(_ t: CheckRunner) {
    t.run("snowy tiles behind the panel") {
        let a = ReelBarDetector.read(Fixtures.load("live-snow-tiles-1"))
        t.check("1: the real bar ~0.30–0.70", a.map { abs($0.barLeft - 0.298) < 0.01 && abs($0.barRight - 0.70) < 0.01 } ?? false, "\(String(describing: a))")
        t.check("1: box ~0.470–0.534, line at its end (~0.534)", a.map { abs($0.zoneStart - 0.470) < 0.01 && abs($0.zoneEnd - 0.534) < 0.01 && abs($0.marker - 0.534) < 0.01 } ?? false, "\(String(describing: a))")
        let b = ReelBarDetector.read(Fixtures.load("live-snow-tiles-2"))
        t.check("2: box ~0.519–0.584", b.map { abs($0.zoneStart - 0.519) < 0.01 && abs($0.zoneEnd - 0.584) < 0.01 } ?? false, "\(String(describing: b))")
        t.check("2: line past the box (~0.681)", b.map { abs($0.marker - 0.681) < 0.01 && !$0.markerInZone } ?? false, "\(String(describing: b))")
        let c = ReelBarDetector.read(Fixtures.load("live-snow-no-bar"))
        t.check("fading window over snow: no reel bar", c == nil, "\(String(describing: c))")
    }
}

/// Owner (2026-12-01 13:31): walking back after Mari, a tiled sandy wall was taken for the reel bar,
/// so the walk "found" the spot and Driftline reeled in the void.
@MainActor
func walkBackChecks(_ t: CheckRunner) {
    t.run("walking back: scenery is not the minigame nor the spot") {
        let img = Fixtures.load("live-sand-walls")
        let r = ReelBarDetector.read(img)
        t.check("tiled sandy wall: no reel bar", r == nil, "\(String(describing: r))")
        let fake = ReelReading(barY: 0.5, barLeft: 0.3, barRight: 0.7, zoneStart: 0.4, zoneEnd: 0.5, marker: 0.6, progress: 0.2)
        let s = FishingScreenClassifier.classify(texts: [TextBox(text: "Auto roll : ON", rect: .zero)], reel: fake)
        t.check("a bar without 'Click / Touch Screen to Reel' is not the minigame", s == .unknown, "\(s)")
        t.check("reeling, results and failures are not 'back at the spot'",
                ![FishingScreen.reeling, .result(item: "x"), .failed, .bite].contains { $0.isFishingPanel })
        t.check("the Fishing panel is", FishingScreen.waiting.isFishingPanel && FishingScreen.castPrompt(fishButton: .zero).isFishingPanel)
    }
}

/// 2026-12-02 13:58: a teal box, the same colour as the line, in a windy fog. The box was read as a
/// sliver (0.55–0.56) and the fish got away. The fill touching the bar's left edge is the line; a
/// separate stretch of the same colour further right is the box.
@MainActor
func tealBoxChecks(_ t: CheckRunner) {
    t.run("box the same colour as the line") {
        let r = ReelBarDetector.read(Fixtures.load("live-teal-box"))
        t.check("teal box ~0.496–0.561", r.map { abs($0.zoneStart - 0.496) < 0.012 && abs($0.zoneEnd - 0.561) < 0.012 } ?? false, "\(String(describing: r))")
        t.check("line ~0.36, outside the box", r.map { abs($0.marker - 0.36) < 0.012 && !$0.markerInZone } ?? false, "\(String(describing: r))")
    }
}
