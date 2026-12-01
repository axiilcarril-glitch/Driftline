import CoreGraphics
import Foundation
import DriftlineCore

/// Owner notes, merchants design §11 (2026-12-01).
@MainActor
func merchantFlowChecks(_ t: CheckRunner) {
    let mari = "[Merchant]: Mari has arrived on the island."
    let jester = "[Merchant]: Jester has arrived on the island."
    let tip = "[Tip]: Thank you so much for playing our game!"

    t.run("§11.1 leave fishing before the Merchant Controller") {
        let boxes = [TextBox(text: "Fishing", rect: CGRect(x: 0.45, y: 0.6, width: 0.1, height: 0.03)),
                     TextBox(text: "Exit", rect: CGRect(x: 0.48, y: 0.8, width: 0.04, height: 0.02))]
        let p = FishingScreenClassifier.exitButton(texts: boxes)
        t.check("Exit button found at its centre", p.map { abs($0.x - 0.5) < 0.001 && abs($0.y - 0.81) < 0.001 } ?? false, "\(String(describing: p))")
        let misread = [TextBox(text: "Еxi", rect: CGRect(x: 0.48, y: 0.8, width: 0.04, height: 0.02))]
        t.check("OCR typo 'Еxi' still found", FishingScreenClassifier.exitButton(texts: misread) != nil)
        let chat = [TextBox(text: "I exited the game lol", rect: CGRect(x: 0.05, y: 0.1, width: 0.3, height: 0.02))]
        t.check("a chat line containing 'exit' is not the button", FishingScreenClassifier.exitButton(texts: chat) == nil)
        let live = try TextReader.read(Fixtures.cgImage("waiting-1"))
        t.check("waiting-1 (real frame): Exit button found", FishingScreenClassifier.exitButton(texts: live) != nil, "\(live.map(\.text))")
    }

    t.run("§11.3 starting point in the chat") {
        let boxes = [TextBox(text: tip, rect: CGRect(x: 0.01, y: 0.20, width: 0.3, height: 0.02)),
                     TextBox(text: mari, rect: CGRect(x: 0.01, y: 0.10, width: 0.3, height: 0.02))]
        t.check("chat lines read top to bottom", MerchantChat.lines(boxes) == [mari, tip])

        var a = MerchantWatch()
        t.check("Start: older announcement ignored", a.newArrivals(in: [mari, tip], at: 0).isEmpty)
        t.check("then a new one is reported", a.newArrivals(in: [mari, tip, jester], at: 20) == [.jester])

        var b = MerchantWatch()
        t.check("Start: last message IS an announcement → go", b.newArrivals(in: [tip, mari], at: 0) == [.mari])
        t.check("and only once", b.isCoolingDown(at: 20) && b.newArrivals(in: [tip, mari], at: 20).isEmpty)
    }

    t.run("§11.2 every 20 s until a merchant, then 15 min from its departure") {
        var w = MerchantWatch()
        _ = w.newArrivals(in: [tip], at: 0)
        t.check("no merchant: keep checking", !w.isCoolingDown(at: 20))
        t.check("merchant seen", w.newArrivals(in: [tip, mari], at: 40) == [.mari])
        t.check("paused right after", w.isCoolingDown(at: 41))
        w.merchantLeaves(inSeconds: 60, at: 50)                    // leaves at t=110
        t.check("still paused 15 min after it left", w.isCoolingDown(at: 1009))
        t.check("checking again after 15 min", !w.isCoolingDown(at: 1011))
    }

    t.run("same announcement text as an old one still in the chat (owner 13:28: Mari ignored)") {
        let w1 = "[Windy]: A refreshing and cool wind passes through the", w2 = "[Snowy]: White snow and cold begin to cover the"
        var w = MerchantWatch()
        t.check("Start: old Mari higher up is ignored", w.newArrivals(in: [mari, w1, w2, tip], at: 0).isEmpty)
        t.check("nothing new", w.newArrivals(in: [mari, w1, w2, tip], at: 20).isEmpty)
        t.check("a new Mari with the very same text is seen", w.newArrivals(in: [mari, w1, w2, tip, mari], at: 40) == [.mari])
        var s = MerchantWatch()
        _ = s.newArrivals(in: [mari, w1, w2, tip], at: 0)
        t.check("also when the old one scrolled away meanwhile", s.newArrivals(in: [w1, w2, tip, w1, mari], at: 20) == [.mari])
    }

    t.run("§11.4 forget the starting point after the first merchant") {
        var w = MerchantWatch()
        _ = w.newArrivals(in: [tip], at: 0)
        t.check("first Mari", w.newArrivals(in: [tip, mari], at: 20) == [.mari])
        w.visitDone()
        // 20 min later the same text comes back (a new Mari): it must not be taken for the old line.
        t.check("same announcement text later is a new merchant", w.newArrivals(in: [mari, tip, mari], at: 1200) == [.mari])

        var alerts = MerchantWatch()                                 // alerts only: no visit, keep de-duplicating
        _ = alerts.newArrivals(in: [tip], at: 0)
        _ = alerts.newArrivals(in: [tip, mari], at: 20)
        t.check("alerts only: old line not re-announced after the pause", alerts.newArrivals(in: [tip, mari], at: 1000).isEmpty)
    }

    t.run("§11.5 no merchant after teleporting → resume fishing") {
        var w = MerchantWatch()
        _ = w.newArrivals(in: [tip, mari], at: 0)                    // last line was Mari, but she had left
        w.noMerchant()
        t.check("no 15 min pause for a merchant that wasn't there", !w.isCoolingDown(at: 20))
        t.check("the same line doesn't send us again", w.newArrivals(in: [tip, mari], at: 20).isEmpty)
        t.check("a new announcement still works", w.newArrivals(in: [tip, mari, jester], at: 40) == [.jester])

        var v = MerchantVisit(wishlist: [], bought: [:], minCoins: 0)
        _ = v.next(.nothing, nowMs: 0)
        t.check("error message on screen → stop the visit, resume fishing", v.next(.noMerchant, nowMs: 3000) == .noMerchant)
    }
}
