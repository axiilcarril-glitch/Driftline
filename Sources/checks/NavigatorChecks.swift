import CoreGraphics
import Foundation
import DriftlineCore

@MainActor
func navigatorChecks(_ t: CheckRunner) {
    t.run("navigation") {
        let route = Route(name: "fishing-spot", steps: [RouteStep(key: .w, down: true, atMs: 0), RouteStep(key: .w, down: false, atMs: 1200)], durationMs: 1300)
        let data = try JSONEncoder().encode(route)
        t.check("route round-trips", try JSONDecoder().decode(Route.self, from: data) == route)
        t.check("valid route passes", route.isValid)
        let stuck = Route(name: "x", steps: [RouteStep(key: .a, down: true, atMs: 0)], durationMs: 100)
        t.check("route with a key left down is invalid", !stuck.isValid)

        let prompt = FishingScreen.castPrompt(fishButton: CGPoint(x: 0.4, y: 0.8))
        var n = Navigator()
        var cmds: [NavCommand] = []
        cmds.append(n.next(observed: nil, elapsedMs: 0, budgetOK: true))      // reset
        cmds.append(n.next(observed: nil, elapsedMs: 0, budgetOK: true))      // settle
        cmds.append(n.next(observed: nil, elapsedMs: 0, budgetOK: true))      // walk
        cmds.append(n.next(observed: .unknown, elapsedMs: 500, budgetOK: true)) // verifying
        cmds.append(n.next(observed: prompt, elapsedMs: 900, budgetOK: true))  // arrived
        t.check("happy path", cmds == [.reset, .wait(3500), .playRoute, .wait(300), .done], "\(cmds)")

        var n2 = Navigator(maxAttempts: 3)
        var last = NavCommand.wait(0), resets = 0, steps = 0
        while steps < 100 {
            last = n2.next(observed: .unknown, elapsedMs: 7000, budgetOK: true)
            if last == .reset { resets += 1 }
            if case .giveUp = last { break }
            steps += 1
        }
        t.check("never arrives: 3 attempts then give up", resets == 3 && { if case .giveUp = last { true } else { false } }(), "resets=\(resets) last=\(last)")

        var n3 = Navigator()
        let c = n3.next(observed: nil, elapsedMs: 0, budgetOK: false)
        t.check("no reset budget: give up at once", { if case .giveUp = c { true } else { false } }(), "\(c)")
    }
}
