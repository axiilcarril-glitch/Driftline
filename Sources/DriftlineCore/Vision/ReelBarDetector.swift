/// What the reel minigame looks like right now, normalized to the image (0–1).
public struct ReelReading: Equatable, Sendable {
    public var barY: Double
    public var barLeft: Double
    public var barRight: Double
    public var zoneStart: Double
    public var zoneEnd: Double
    public var marker: Double
    public var progress: Double?

    public init(barY: Double, barLeft: Double, barRight: Double, zoneStart: Double, zoneEnd: Double, marker: Double, progress: Double?) {
        self.barY = barY; self.barLeft = barLeft; self.barRight = barRight
        self.zoneStart = zoneStart; self.zoneEnd = zoneEnd; self.marker = marker; self.progress = progress
    }

    public var markerInZone: Bool { marker >= zoneStart && marker <= zoneEnd }
    public var zoneCenter: Double { (zoneStart + zoneEnd) / 2 }
}

/// Finds the reel bar by colour: a teal timer bar, a green zone on it, a white marker above it,
/// and a white progress bar below it. No fixed pixel positions, so any window size works.
public enum ReelBarDetector {
    @inline(__always) static func isTeal(_ p: (r: Int, g: Int, b: Int)) -> Bool {
        p.g > 140 && p.b > 140 && p.r < 100 && abs(p.g - p.b) < 50
    }
    @inline(__always) static func isGreen(_ p: (r: Int, g: Int, b: Int)) -> Bool {
        let dark = p.g > 90 && p.g > p.r + 30 && p.g > p.b + 40
        let bright = p.g > 170 && p.r < 150 && p.g > p.b + 50
        return dark || bright
    }
    @inline(__always) static func isWhite(_ p: (r: Int, g: Int, b: Int)) -> Bool { p.r > 215 && p.g > 215 && p.b > 215 }
    /// The bars' grey frames (~142,140,140) or white fill: light and colourless.
    @inline(__always) static func isLight(_ p: (r: Int, g: Int, b: Int)) -> Bool {
        p.r > 110 && p.g > 110 && p.b > 110 && max(p.r, p.g, p.b) - min(p.r, p.g, p.b) < 30
    }

    /// Longest run of matching pixels in a row, tolerating gaps of `gap` pixels. Returns (start, end).
    static func longestRun(_ img: RGBAImage, y: Int, x0: Int = 0, x1: Int? = nil, gap: Int = 2,
                           _ match: ((r: Int, g: Int, b: Int)) -> Bool) -> (Int, Int)? {
        let end = x1 ?? img.width - 1
        var best: (Int, Int)?, start = -1, last = -1
        var x = x0
        while x <= end {
            if match(img[x, y]) {
                if start < 0 || x - last > gap + 1 { start = x }
                last = x
                if best == nil || (last - start) > (best!.1 - best!.0) { best = (start, last) }
            }
            x += 1
        }
        return best
    }

    public static func read(_ img: RGBAImage) -> ReelReading? {
        let w = img.width, h = img.height
        guard w > 20, h > 20 else { return nil }

        // 1. The bar: rows whose longest teal run is close to the longest overall.
        var runs = [(Int, Int)?](repeating: nil, count: h)
        var bestLen = 0, bestRow = 0
        for y in 0..<h {
            if let r = longestRun(img, y: y, isTeal) {
                runs[y] = r
                if r.1 - r.0 > bestLen { bestLen = r.1 - r.0; bestRow = y }
            }
        }
        guard bestLen >= w / 12 else { return nil }
        var top = bestRow, bottom = bestRow
        while top > 0, let r = runs[top - 1], r.1 - r.0 >= bestLen * 7 / 10 { top -= 1 }
        while bottom < h - 1, let r = runs[bottom + 1], r.1 - r.0 >= bestLen * 7 / 10 { bottom += 1 }
        let barH = bottom - top + 1
        guard barH >= 3, barH < h / 4 else { return nil }
        let midY = (top + bottom) / 2
        let barLeft = runs[bestRow]!.0

        // 2. Right edge: the light border just above the bar spans the whole bar.
        var barRight = runs[bestRow]!.1
        for y in max(0, top - 4)..<top {
            if let r = longestRun(img, y: y, x0: max(0, barLeft - barH), gap: 3, isLight), r.1 > barRight,
               r.1 - r.0 >= bestLen { barRight = r.1 }
        }

        // 3. Green zone: columns where most of the middle band is green.
        let bandTop = max(top, midY - barH / 4), bandBottom = min(bottom, midY + barH / 4)
        var greenCols: [Int] = []
        for x in barLeft...barRight {
            var n = 0
            for y in bandTop...bandBottom where isGreen(img[x, y]) { n += 1 }
            if n * 2 > (bandBottom - bandTop + 1) { greenCols.append(x) }
        }
        guard let zone = largestCluster(greenCols, gap: max(2, barH / 3)), zone.1 - zone.0 >= 2 else { return nil }

        // 4. Marker: the white icon above the bar. Skip long white lines (panel borders), then take
        //    the column cluster holding the most white pixels.
        let mTop = max(0, top - Int(Double(barH) * 3.5)), mBottom = max(0, top - max(1, barH / 3))
        let x0 = max(0, barLeft - barH), x1 = min(w - 1, barRight + barH)
        var colCount = [Int](repeating: 0, count: w)
        if mBottom > mTop {
            for y in mTop..<mBottom {
                var rowWhite: [Int] = []
                for x in x0...x1 where isWhite(img[x, y]) { rowWhite.append(x) }
                if rowWhite.count * 4 > (x1 - x0) { continue }   // a border line, not the marker
                for x in rowWhite { colCount[x] += 1 }
            }
        }
        let markerCols = (x0...x1).filter { colCount[$0] > 0 }
        guard let mc = heaviestCluster(markerCols, weights: colCount, gap: max(2, barH / 4)) else { return nil }
        var sumX = 0, count = 0
        for x in mc.0...mc.1 { sumX += x * colCount[x]; count += colCount[x] }
        guard count >= 4 else { return nil }
        let marker = Double(sumX) / Double(count)

        return ReelReading(
            barY: Double(midY) / Double(h),
            barLeft: Double(barLeft) / Double(w), barRight: Double(barRight) / Double(w),
            zoneStart: Double(zone.0) / Double(w), zoneEnd: Double(zone.1 + 1) / Double(w),
            marker: marker / Double(w),
            progress: progress(img, barLeft: barLeft, barRight: barRight, bottom: bottom, barH: barH))
    }

    /// Fill fraction of the white progress bar below the reel bar, if visible.
    static func progress(_ img: RGBAImage, barLeft: Int, barRight: Int, bottom: Int, barH: Int) -> Double? {
        let y0 = min(img.height - 1, bottom + max(3, barH / 3)), y1 = min(img.height - 1, bottom + barH * 2)
        guard y1 > y0 else { return nil }
        // The progress bar's top frame: first row below the reel bar with a long light run.
        var frame: (Int, Int)?, frameRow = y0
        for y in y0...y1 {
            if let r = longestRun(img, y: y, x0: barLeft, x1: barRight, gap: 3, isLight), r.1 - r.0 > (barRight - barLeft) / 2 {
                frame = r; frameRow = y; break
            }
        }
        guard let f = frame else { return nil }
        // The fill: white run from the frame's left edge (small gaps allowed for the red tick).
        var fill = 0
        for y in (frameRow + 2)...min(img.height - 1, frameRow + max(3, barH / 2)) {
            if let r = longestRun(img, y: y, x0: f.0, x1: f.1, gap: max(3, barH / 6), isWhite), r.0 <= f.0 + max(6, barH / 4) {
                fill = max(fill, r.1 - f.0 + 1)
            }
        }
        return min(1, Double(fill) / Double(f.1 - f.0 + 1))
    }

    static func heaviestCluster(_ xs: [Int], weights: [Int], gap: Int) -> (Int, Int)? {
        guard var s = xs.first else { return nil }
        var best = (s, s), bestW = 0, curW = 0, last = s
        for x in xs {
            if x - last > gap { s = x; curW = 0 }
            last = x; curW += weights[x]
            if curW > bestW { bestW = curW; best = (s, x) }
        }
        return best
    }

    static func largestCluster(_ xs: [Int], gap: Int) -> (Int, Int)? {
        guard var s = xs.first else { return nil }
        var best = (s, s), last = s
        for x in xs.dropFirst() {
            if x - last > gap { s = x }
            last = x
            if last - s > best.1 - best.0 { best = (s, last) }
        }
        return best
    }
}
