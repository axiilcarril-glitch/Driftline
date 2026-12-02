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
    /// The player's line fill: cyan hue at any brightness (it gets darker with the game's lighting).
    @inline(__always) static func isTeal(_ p: (r: Int, g: Int, b: Int)) -> Bool {
        let hi = max(p.r, p.g, p.b), lo = min(p.r, p.g, p.b)
        guard hi > 60, hi - lo > 35, p.r == lo else { return false }        // red is the smallest channel
        // Hue between green-cyan and blue-cyan: g and b both well above r and close to each other.
        // Blue at least about as strong as green: a green box (even a dark one) or the mint where the
        // line covers a green box is box, not line (owner's frames 2026-12-01).
        return Double(min(p.g, p.b)) >= Double(max(p.g, p.b)) * 0.72 && p.b >= p.g - 8
    }
    @inline(__always) static func isGreen(_ p: (r: Int, g: Int, b: Int)) -> Bool {
        let dark = p.g > 90 && p.g > p.r + 30 && p.g > p.b + 40
        let bright = p.g > 170 && p.r < 150 && p.g > p.b + 50
        return dark || bright
    }
    @inline(__always) static func isWhite(_ p: (r: Int, g: Int, b: Int)) -> Bool { p.r > 215 && p.g > 215 && p.b > 215 }
    /// The bars' grey frames (~142,140,140) or white fill: light and colourless.
    @inline(__always) static func isLight(_ p: (r: Int, g: Int, b: Int)) -> Bool {
        min(p.r, p.g, p.b) > 80 && max(p.r, p.g, p.b) - min(p.r, p.g, p.b) < 70   // grey frame, possibly tinted by the scene behind it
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

    /// The coloured box the line must stay in. Its colour varies (red, orange, green…), so accept
    /// any clearly coloured pixel that isn't the teal line fill.
    @inline(__always) static func isZone(_ p: (r: Int, g: Int, b: Int)) -> Bool {
        let hi = max(p.r, p.g, p.b), lo = min(p.r, p.g, p.b)
        // Also the faded mix where the line covers the box (mauve over red, mint over green): less
        // saturated, but still tinted and not white like the timer digits.
        return hi > 80 && !isTeal(p) && (hi - lo > 45 || (hi - lo >= 15 && hi < 200))
    }

    /// Hue of a clearly coloured pixel: channels minus the smallest, over the spread. Lighter or darker
    /// shading (biome lighting, white digits blended in) keeps the hue; nil for black, grey and white.
    @inline(__always) static func hue(_ p: (r: Int, g: Int, b: Int)) -> (Double, Double, Double)? {
        let hi = max(p.r, p.g, p.b), lo = min(p.r, p.g, p.b), c = Double(hi - lo)
        guard hi > 60, hi - lo > 25 else { return nil }
        return (Double(p.r - lo) / c, Double(p.g - lo) / c, Double(p.b - lo) / c)
    }
    @inline(__always) static func hueDistance(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        max(abs(a.0 - b.0), abs(a.1 - b.1), abs(a.2 - b.2))
    }

    /// The line's own colour in this frame, from the bar's left edge (the fill always starts there).
    /// The biome's lighting tints it (bluer at night), so it is measured each time. nil when the
    /// fill is too short to see or the left edge isn't line-coloured.
    static func lineHue(_ img: RGBAImage, barLeft: Int, rows: ClosedRange<Int>, width: Int) -> (Double, Double, Double)? {
        var sum = (0.0, 0.0, 0.0), n = 0, total = 0
        for x in (barLeft + 2)...(barLeft + 2 + width) {
            for y in rows {
                total += 1
                let p = img[x, y]
                guard p.r == min(p.r, p.g, p.b), let h = hue(p) else { continue }   // cyan family: red is the smallest
                sum.0 += h.0; sum.1 += h.1; sum.2 += h.2; n += 1
            }
        }
        guard n * 3 > total * 2 else { return nil }
        return (sum.0 / Double(n), sum.1 / Double(n), sum.2 / Double(n))
    }

    /// A horizontal light-grey line (bar frames): row y, from x0 to x1.
    struct Line { let y: Int; let x0: Int; let x1: Int }

    /// Finds the reel bar by its grey frame (always drawn), then the coloured box inside it, the
    /// white marker above it (the player's line) and the progress bar below it.
    public static func read(_ img: RGBAImage) -> ReelReading? {
        let w = img.width, h = img.height
        guard w > 20, h > 20 else { return nil }
        let minLen = w / 5, tol = max(3, w / 60)

        // 1. Long light horizontal lines (one per group of adjacent rows).
        var lines: [Line] = []
        // The reel bar is centred in the panel. Over a bright scene (white floor tiles seen through the
        // panel) its frame line runs on into the tiles, so keep only the part symmetric around the
        // centre: the end nearer the centre is the true one (owner's frame 2026-12-01 12:17).
        let centre = w / 2
        for y in 0..<h {
            guard let raw = longestRun(img, y: y, gap: 3, isLight), raw.0 < centre, raw.1 > centre else { continue }
            let half = min(centre - raw.0, raw.1 - centre)
            let r = (centre - half, centre + half)
            guard r.1 - r.0 >= minLen else { continue }
            if let last = lines.last, y - last.y <= 2, abs(last.x0 - r.0) <= tol, abs(last.x1 - r.1) <= tol { continue }
            lines.append(Line(y: y, x0: r.0, x1: r.1))
        }

        // 2. Rectangles: a line with a matching line a little below it (same left and right ends).
        var rects: [(top: Line, bottom: Line)] = []
        for (i, top) in lines.enumerated() {
            for bottom in lines[(i + 1)...] where bottom.y - top.y >= 5 && bottom.y - top.y <= h / 6 {
                if abs(bottom.x0 - top.x0) <= tol && abs(bottom.x1 - top.x1) <= tol { rects.append((top, bottom)); break }
            }
        }

        // 3. The reel bar: the first rectangle with a coloured box inside.
        for (k, rect) in rects.enumerated() {
            let top = rect.top.y, bottom = rect.bottom.y, barH = bottom - top - 1
            guard barH >= 3 else { continue }
            let barLeft = rect.top.x0, barRight = rect.top.x1
            // The reel bar is 40 % of today's panel crop (60 % in the first recording's tighter crop);
            // scenery lines across the picture (snowy floor tiles: 73 %) and small buttons are not it.
            let barW = Double(barRight - barLeft) / Double(w)
            guard barW > 0.33, barW < 0.66 else { continue }   // tiled sandy wall: 26 % (owner 13:31)
            // It always has its progress bar just below: centred, a little narrower.
            let progressRect = rects[(k + 1)...].first { r in
                let gap = r.top.y - bottom, pw = Double(r.top.x1 - r.top.x0) / Double(barRight - barLeft)
                return gap >= 0 && gap <= barH * 3 && pw > 0.75 && pw < 0.98
            }
            guard let progressRect else { continue }
            let midY = (top + bottom) / 2
            let bandTop = max(top + 2, midY - barH / 4), bandBottom = min(bottom - 2, midY + barH / 4)
            guard bandBottom >= bandTop else { continue }
            var zoneCols: [Int] = [], tealCols: [Int] = []
            // Line = the hue found at the left edge; box = any other clear hue, including the mix where
            // the line covers the box (mint, mauve, a slightly different blue: owner's frames 2026-12-01).
            let base = lineHue(img, barLeft: barLeft, rows: bandTop...bandBottom, width: max(3, barH / 2))
            for x in barLeft...barRight {
                var z = 0, t = 0
                for y in bandTop...bandBottom {
                    let p = img[x, y]
                    if let base {
                        guard let h = hue(p) else { continue }
                        if hueDistance(h, base) <= 0.1 { t += 1 } else { z += 1 }
                    } else if isZone(p) { z += 1 } else if isTeal(p) { t += 1 }
                }
                let n = bandBottom - bandTop + 1
                if z * 2 > n { zoneCols.append(x) }
                if t * 2 > n { tealCols.append(x) }
            }
            // gap = bar height: the timer digits written over the box must not split it.
            var zoneFound = largestCluster(zoneCols, gap: max(3, barH))
            // A box the same colour as the line (teal in a windy fog, 2026-12-02 13:58): the fill touches the
            // left edge; a stretch of that colour further right, with only dark bar between them, is the box.
            let tealRuns = clusters(tealCols, gap: max(3, barH)), edge = barLeft + max(4, barH / 3)
            if let fillRun = tealRuns.first, fillRun.0 <= edge {
                let zoneSet = Set(zoneCols)
                let detached = tealRuns.dropFirst().filter { r in
                    r.1 - r.0 >= max(3, (barRight - barLeft) / 50)
                        && ((fillRun.1 + 1)..<r.0).filter { zoneSet.contains($0) }.count < max(3, barH)
                }.max { $0.1 - $0.0 < $1.1 - $1.0 }
                if let d = detached {
                    if let z = zoneFound, z.0 <= d.1 + barH, z.1 >= d.0 - barH { zoneFound = (min(z.0, d.0), max(z.1, d.1)) }
                    else if zoneFound.map({ $0.1 - $0.0 < d.1 - d.0 }) ?? true { zoneFound = d }
                }
            }
            guard let zone = zoneFound, zone.1 - zone.0 >= max(3, (barRight - barLeft) / 50) else { continue }
            // Inside the real bar every column is line, box or the dark empty part (plus the timer
            // digits); a rectangle drawn by scenery shows a tile pattern instead.
            var barLike = 0
            for x in barLeft...barRight {
                var ok = 0
                for y in bandTop...bandBottom {
                    let p = img[x, y]
                    // Pale pastel pixels (lowest channel high: snowy tiles) are scenery, not bar.
                    if max(p.r, p.g, p.b) < 70 || isWhite(p) || (hue(p) != nil && min(p.r, p.g, p.b) < 160) { ok += 1 }
                }
                if ok * 4 >= (bandBottom - bandTop + 1) * 3 { barLike += 1 }
            }
            guard barLike * 10 >= (barRight - barLeft + 1) * 8 else { continue }

            // 4. Marker: the white icon above the bar (skip full-width white lines such as borders).
            // Only a thin strip right above the bar: bright scenery or the character higher up
            // (e.g. a glowing gadget) must never be taken for the marker.
            let mTop = max(0, top - Int(Double(barH) * 1.6)), mBottom = max(0, top - 1)
            let x0 = max(0, barLeft - barH), x1 = min(w - 1, barRight + barH)
            var colCount = [Int](repeating: 0, count: w)
            if mBottom > mTop {
                for y in mTop..<mBottom {
                    var rowWhite: [Int] = []
                    for x in x0...x1 where isWhite(img[x, y]) { rowWhite.append(x) }
                    if rowWhite.count * 4 > (x1 - x0) { continue }
                    for x in rowWhite { colCount[x] += 1 }
                }
            }
            var marker: Double
            let markerCols = (x0...x1).filter { colCount[$0] > 0 }
            // The teal fill ends at the line, unless the line is inside the box (the overlap turns the
            // box's colour and the fill stops at the box's start): then use the marker icon.
            // (gap = bar height: the timer digits written on the fill must not cut it short)
            // The fill runs from the left edge to the line, possibly across the box (line past the box):
            // follow line and box columns together from the left edge. It ends on line colour → that
            // end is the line; it ends on box colour → the line is inside the box: use the icon.
            let isTealCol = Set(tealCols), isZoneCol = Set(zoneCols)
            var runEnd = barLeft - 1, lastTeal = -1, lastZone = -1, x = barLeft
            while x <= barRight {
                if isTealCol.contains(x) { lastTeal = x; runEnd = x } else if isZoneCol.contains(x) { lastZone = x; runEnd = x }
                else if x - runEnd > max(3, barH) { break }        // digits bridged, the dark empty part ends it
                x += 1
            }
            if lastTeal >= 0, tealCols.first.map({ $0 <= barLeft + max(4, barH / 3) }) == true, lastTeal > lastZone {
                marker = Double(lastTeal)    // the fill ends at the line (before the box, or past it)
            } else if let teal = largestCluster(tealCols, gap: max(3, barH)), teal.0 <= barLeft + max(4, barH / 3), teal.1 - teal.0 >= 3,
               abs(teal.1 - zone.0) > max(3, barH) {
                marker = Double(teal.1)      // the teal fill always starts at the left edge and ends at the line
            } else if let mc = heaviestCluster(markerCols, weights: colCount, gap: max(2, barH / 4)) {
                var sumX = 0, count = 0
                for x in mc.0...mc.1 { sumX += x * colCount[x]; count += colCount[x] }
                guard count >= 4 else { continue }
                marker = Double(sumX) / Double(count)
            } else if let teal = largestCluster(tealCols, gap: 3) {
                marker = Double(teal.1)      // no icon visible: the end of the teal fill is the line
            } else {
                continue
            }

            // 5. Progress: the next rectangle below, if any.
            let progress: Double? = fill(img, progressRect)

            return ReelReading(
                barY: Double(midY) / Double(h),
                barLeft: Double(barLeft) / Double(w), barRight: Double(barRight) / Double(w),
                zoneStart: Double(zone.0) / Double(w), zoneEnd: Double(zone.1 + 1) / Double(w),
                marker: marker / Double(w), progress: progress)
        }
        return nil
    }

    /// White fill fraction inside a frame rectangle (the progress bar).
    static func fill(_ img: RGBAImage, _ rect: (top: Line, bottom: Line)) -> Double {
        let x0 = rect.top.x0, x1 = rect.top.x1
        var best = 0
        for y in (rect.top.y + 2)..<max(rect.top.y + 3, rect.bottom.y - 1) {
            if let r = longestRun(img, y: y, x0: x0, x1: x1, gap: max(3, (rect.bottom.y - rect.top.y) / 3), isWhite), r.0 <= x0 + 8 {
                best = max(best, r.1 - x0 + 1)
            }
        }
        return min(1, Double(best) / Double(x1 - x0 + 1))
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

    /// Every run of nearby columns, left to right.
    static func clusters(_ xs: [Int], gap: Int) -> [(Int, Int)] {
        guard var s = xs.first else { return [] }
        var out: [(Int, Int)] = [], last = s
        for x in xs.dropFirst() {
            if x - last > gap { out.append((s, last)); s = x }
            last = x
        }
        out.append((s, last))
        return out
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
