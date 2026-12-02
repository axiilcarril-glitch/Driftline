import CoreGraphics
import Foundation
import DriftlineCore

@MainActor
func clickChecks(_ t: CheckRunner) {
    t.run("clicks") {
        let f = CGRect(x: 100, y: 100, width: 800, height: 600)
        t.check("centre maps into the window", ClickTarget.screenPoint(normalized: CGPoint(x: 0.5, y: 0.5), inWindow: f) == CGPoint(x: 500, y: 400))
        t.check("outside the window is refused", ClickTarget.screenPoint(normalized: CGPoint(x: 1.2, y: 0.5), inWindow: f) == nil)
        t.check("corners are inset", ClickTarget.screenPoint(normalized: CGPoint(x: 0, y: 0), inWindow: f) == CGPoint(x: 102, y: 102))
        t.check("our own mouse move is ignored", ActivityEstimate.secondsSinceUser(terms: [0.01, 30], sinceSynthetic: 0.01) == 30)
        t.check("a real mouse move counts", ActivityEstimate.secondsSinceUser(terms: [1.0, 30], sinceSynthetic: 0.01) == 1.0)
    }
}

@MainActor
func ownClickChecks(_ t: CheckRunner) {
    t.run("our own clicks") {
        // A click = mouse down, ~40-90 ms hold, mouse up. The down is older than the last synthetic event.
        let s = ActivityEstimate.secondsSinceUser(terms: [0.45, 60], syntheticAges: [0.36, 0.45])
        t.check("our mouse-down 90 ms before our mouse-up is not the user", s == 60, "\(s)")
        let u = ActivityEstimate.secondsSinceUser(terms: [0.9, 60], syntheticAges: [0.36, 0.45])
        t.check("a click half a second earlier is the user", u == 0.9, "\(u)")
    }
}

@MainActor
func foreignInputChecks(_ t: CheckRunner) {
    t.run("whose input is it (by the event's source)") {
        // 2026-12-02: 346 pauses, most ~0.4 s after Driftline's own Fish click. Events are now told apart
        // by the process that posted them, not by timing.
        t.check("our own click is not the user", !ForeignInput.isUsers(sourcePID: 500, myPID: 500, isKeyRepeat: false))
        t.check("a click from the mouse (pid 0) is the user", ForeignInput.isUsers(sourcePID: 0, myPID: 500, isKeyRepeat: false))
        t.check("another app's event is the user", ForeignInput.isUsers(sourcePID: 77, myPID: 500, isKeyRepeat: false))
        t.check("a key auto-repeat is never the user", !ForeignInput.isUsers(sourcePID: 0, myPID: 500, isKeyRepeat: true))
    }
}
