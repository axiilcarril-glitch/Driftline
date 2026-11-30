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
