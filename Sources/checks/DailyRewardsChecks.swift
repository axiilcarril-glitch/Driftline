import CoreGraphics
import DriftlineCore

/// Owner 2026-12-11 07:54: the Daily Rewards panel was open. The merchant's "Talk" showed faintly
/// behind it, so the visit pressed E nine times (E does nothing while the panel is up) until "Visit
/// took too long". Driftline must press Claim, then close the panel with its X.
@MainActor
func dailyRewardsChecks(_ t: CheckRunner) {
    t.run("daily rewards: Claim, then the X") {
        let boxes = try TextReader.read(Fixtures.cgImage("daily-rewards", folder: "merchant"))
        guard let d = DailyRewards.read(boxes), let c = d.claim else {
            t.check("the real panel: Claim found", false, "\(boxes.map(\.text))"); return
        }
        t.check("Claim is the green button", abs(c.x - 0.5) < 0.03 && abs(c.y - 0.633) < 0.03, "\(c)")
        if let x = d.close { t.check("the real panel: its X", abs(x.x - 0.738) < 0.02 && abs(x.y - 0.391) < 0.02, "\(x)") }
        else { t.check("the real panel: its X", false) }
        t.check("Claim twice, then the X", d.click(afterClaims: 0) == c && d.click(afterClaims: 1) == c && d.click(afterClaims: 2) == d.close)

        func box(_ s: String, _ x: Double, _ y: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: x - 0.04, y: y - 0.01, width: 0.08, height: 0.02)) }
        let claimed = DailyRewards.read([box("Daily Rewards", 0.5, 0.391), box("Login Reward", 0.31, 0.427)])
        t.check("claimed (no Claim): the X, right of the title",
                claimed?.claim == nil && claimed?.click(afterClaims: 0).map { abs($0.x - 0.738) < 0.02 && abs($0.y - 0.391) < 0.02 } == true)
        t.check("no panel: nothing", DailyRewards.read([box("Talk", 0.47, 0.58), box("Claim", 0.5, 0.63)]) == nil)

        // In a visit the panel comes before the "Talk" behind it, and a Claim that stays isn't clicked forever.
        var v = MerchantVisit(wishlist: [], bought: [:], minCoins: 0)
        t.check("visit: Claim, not E", v.next(.dailyRewards(d), nowMs: 0) == .click(c))
        t.check("visit: Claim again", v.next(.dailyRewards(d), nowMs: 500) == .click(c))
        t.check("visit: still there: the X", v.next(.dailyRewards(d), nowMs: 1000) == .click(d.close!))
        if case .dailyRewards(let l)? = LeftoverWindow.find(boxes) { t.check("leftover: the panel", l == d) }
        else { t.check("leftover: the panel is a leftover", false) }
    }
}
