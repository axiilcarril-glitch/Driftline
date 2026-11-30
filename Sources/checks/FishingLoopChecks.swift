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
