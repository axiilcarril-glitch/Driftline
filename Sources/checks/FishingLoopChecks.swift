import CoreGraphics
import Foundation
import DriftlineCore

@MainActor
func fishingLoopChecks(_ t: CheckRunner) {
    t.run("fishing loop") {
        let fish = CGPoint(x: 0.43, y: 0.77)
        var loop = FishingLoop()
        var cmds: [FishingCommand] = []
        cmds.append(loop.next(.castPrompt(fishButton: fish), nowMs: 0))
        cmds.append(loop.next(.waiting, nowMs: 1_000))
        cmds.append(loop.next(.bite, nowMs: 9_000))
        cmds.append(loop.next(.reeling, nowMs: 9_400))
        cmds.append(loop.next(.result(item: "Old Boot"), nowMs: 15_000))
        t.check("full cycle", cmds == [.click(fish), .wait(300), .click(CGPoint(x: 0.5, y: 0.5)), .startReeling, .caught("Old Boot")], "\(cmds)")

        let again = loop.next(.result(item: "Old Boot"), nowMs: 15_300)
        t.check("same result twice counts once", again == .wait(300), "\(again)")

        var l2 = FishingLoop()
        _ = l2.next(.castPrompt(fishButton: fish), nowMs: 0)
        t.check("no double click on Fish within 2 s", l2.next(.castPrompt(fishButton: fish), nowMs: 1_000) == .wait(300))
        t.check("clicks Fish again after 2 s", l2.next(.castPrompt(fishButton: fish), nowMs: 2_500) == .click(fish))

        var l3 = FishingLoop()
        _ = l3.next(.unknown, nowMs: 0)
        let u = l3.next(.unknown, nowMs: 21_000)
        t.check("unknown screen for 21 s asks for navigation", u == .needNavigation, "\(u)")

        var l4 = FishingLoop()
        _ = l4.next(.waiting, nowMs: 0)
        let w = l4.next(.waiting, nowMs: 91_000)
        t.check("waiting 91 s recovers", { if case .recover = w { true } else { false } }(), "\(w)")

        var l5 = FishingLoop()
        let noClicks = [FishingScreen.waiting, .unknown, .waiting].enumerated().map { l5.next($1, nowMs: $0 * 300) }
        t.check("never clicks on waiting or unknown screens", !noClicks.contains { if case .click = $0 { true } else { false } }, "\(noClicks)")
    }
}

@MainActor
func atSpotChecks(_ t: CheckRunner) {
    t.run("start at the spot") {
        let at: [FishingScreen] = [.castPrompt(fishButton: .zero), .waiting, .bite, .reeling, .result(item: "Old Boot")]
        t.check("any fishing screen means we're at the spot", at.allSatisfy { $0.isAtFishingSpot })
        t.check("an unknown screen means we're not", !FishingScreen.unknown.isAtFishingSpot)
    }
}

@MainActor
func closeResultChecks(_ t: CheckRunner) {
    t.run("closing the result window") {
        // Title "Fish Caught...?" box as OCR reports it (normalized, top-left origin).
        let title = TextBox(text: "Fish Caught...?", rect: CGRect(x: 0.40, y: 0.20, width: 0.20, height: 0.04))
        let p = FishingScreenClassifier.closeButton(texts: [title, TextBox(text: "You've got Old Boot...", rect: .zero)])
        t.check("cross is just right of and above the title", p.map { $0.x > 0.60 && $0.x < 0.64 && $0.y > 0.16 && $0.y < 0.20 } ?? false, "\(String(describing: p))")
        t.check("no title, no cross", FishingScreenClassifier.closeButton(texts: [TextBox(text: "Fishing", rect: .zero)]) == nil)

        let close = CGPoint(x: 0.62, y: 0.18)
        var loop = FishingLoop()
        let first = loop.next(.result(item: "Old Boot"), nowMs: 0, closeButton: close)
        let second = loop.next(.result(item: "Old Boot"), nowMs: 300, closeButton: close)
        let third = loop.next(.result(item: "Old Boot"), nowMs: 600, closeButton: close)
        let later = loop.next(.result(item: "Old Boot"), nowMs: 2_000, closeButton: close)
        t.check("counts the catch, then clicks the cross (not more than every 1.5 s)",
                first == .caught("Old Boot") && second == .click(close) && third == .wait(300) && later == .click(close),
                "\(first) \(second) \(third) \(later)")
    }
}

@MainActor
func failedResultChecks(_ t: CheckRunner) {
    t.run("fishing failed window") {
        // Owner's screenshot (2000×1162 window): title "Fishing Failed" ≈ x 845–1155, y 355–395; cross at (1187, 359).
        let title = TextBox(text: "Fishing Failed", rect: CGRect(x: 845.0 / 2000, y: 355.0 / 1162, width: 310.0 / 2000, height: 40.0 / 1162))
        let texts = [title, TextBox(text: "The fish is gone...", rect: .zero), TextBox(text: "Auto roll : ON", rect: .zero)]
        let screen = FishingScreenClassifier.classify(texts: texts, reel: nil)
        t.check("'Fishing Failed' is recognised", screen == .failed, "\(screen)")
        let p = FishingScreenClassifier.closeButton(texts: texts)
        t.check("its cross is found near (1187, 359)", p.map { abs($0.x * 2000 - 1187) < 25 && abs($0.y * 1162 - 359) < 20 } ?? false,
                "\(String(describing: p.map { CGPoint(x: $0.x * 2000, y: $0.y * 1162) }))")

        var loop = FishingLoop()
        let close = CGPoint(x: 0.59, y: 0.31)
        let a = loop.next(.failed, nowMs: 0, closeButton: close)
        let b = loop.next(.failed, nowMs: 300, closeButton: close)
        let c = loop.next(.castPrompt(fishButton: CGPoint(x: 0.43, y: 0.78)), nowMs: 2_000, closeButton: nil)
        t.check("failed: close it, no catch counted, then cast again", a == .click(close) && b == .wait(300) && c == .click(CGPoint(x: 0.43, y: 0.78)), "\(a) \(b) \(c)")
    }
}

/// Owner (2026-12-01 12:29): stuck on "Fish Caught...?" — OCR read the title together with its cross
/// ("Fish Cought...? x"), so the cross was placed a title-width too far right (6 clicks in the void).
@MainActor
func mergedCrossChecks(_ t: CheckRunner) {
    t.run("result title read together with its cross") {
        let title = TextBox(text: "Fish Caught...?", rect: CGRect(x: 0.42, y: 0.30, width: 0.16, height: 0.03))
        let cross = TextBox(text: "×", rect: CGRect(x: 0.585, y: 0.295, width: 0.012, height: 0.02))
        let c = FishingScreenClassifier.closeButton(texts: [title, cross])
        t.check("a cross read on its own next to the title is clicked directly", c == cross.center, "\(String(describing: c))")
        let live = try TextReader.read(Fixtures.cgImage("result-title-with-x"))
        let q = FishingScreenClassifier.closeButton(texts: live)
        // The cross on the owner's screenshot: (1185, 355) of 2000 × 1157.
        t.check("owner's screenshot: click lands on the cross", q.map { abs($0.x - 0.5925) < 0.012 && abs($0.y - 0.307) < 0.015 } ?? false,
                "\(String(describing: q)) \(live.map { "\($0.text)@\(String(format: "%.3f,%.3f %.3fx%.3f", $0.rect.minX, $0.rect.minY, $0.rect.width, $0.rect.height))" })")
    }
}
