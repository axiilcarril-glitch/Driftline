import CoreGraphics
import DriftlineCore

/// Owner 2026-12-03, fishing off: after a Mari visit her dialog (Open / Who are you? / Leave) came
/// back a moment after the shop closed. Driftline had looked once, seen nothing, and moved on, so the
/// dialog stayed on screen for good.
@MainActor
func leftoverSweepChecks(_ t: CheckRunner) {
    t.run("leftover windows: look again before calling it clear") {
        func box(_ s: String, _ x: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: 0.87, width: 0.05, height: 0.02)) }
        t.check("Open + Leave alone is Mari's dialog",
                LeftoverWindow.find([box("Open", 0.34), box("Leave", 0.66)]) != nil)
        t.check("Leave alone isn't a dialog", LeftoverWindow.find([box("Leave", 0.66)]) == nil)

        var s = LeftoverSweep()
        t.check("first clear look: look again", s.next(clear: true) == .lookAgain)
        t.check("then something shows up: close it", s.next(clear: false) == .close)
        t.check("one clear look after that: look again", s.next(clear: true) == .lookAgain)
        t.check("two clear looks in a row: done", s.next(clear: true) == .done)

        var stuck = LeftoverSweep()
        var steps = 0
        while stuck.next(clear: false) != .gaveUp { steps += 1; if steps > 50 { break } }
        t.check("a window that never closes: gives up", steps < 50, "\(steps)")
    }

    // Owner 2026-12-03 23:37: a "Fishing Failed" window stayed open; at the spot the Fish button was
    // hidden behind it, so the route was walked again and again. Also Collection left open.
    t.run("leftover windows: fishing result and Collection") {
        func box(_ s: String, _ x: Double, _ y: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x, y: y, width: 0.12, height: 0.03)) }
        if case .fishResult(let x)? = LeftoverWindow.find([box("Fishing Failed", 0.44, 0.3), box("The fish is gone", 0.42, 0.4)]) {
            t.check("Fishing Failed: click its cross, right of the title", x.x > 0.5 && x.y < 0.33)
        } else { t.check("Fishing Failed is a leftover", false) }
        if case .fishResult? = LeftoverWindow.find([box("Fish Caught...?", 0.44, 0.3)]) { t.check("Fish Caught is a leftover", true) }
        else { t.check("Fish Caught is a leftover", false) }
        if case .collection(let e)? = LeftoverWindow.find([box("Aura Collections [Exit]", 0.4, 0.05)]) {
            t.check("Collection: click [Exit]", e.x > 0.5)
        } else { t.check("Collection is a leftover", false) }
        t.check("the Fishing panel alone: nothing", LeftoverWindow.find([box("Fishing", 0.4, 0.7), box("Fish", 0.42, 0.77)]) == nil)
    }
}
