import Foundation
import DriftlineCore

@MainActor
func searchWalkChecks(_ t: CheckRunner) {
    t.run("search walk") {
        let a = SearchWalk.attempts(count: 20)
        t.check("20 attempts", a.count == 20)
        t.check("all different", Set(a.map { "\($0.turnKey)-\($0.turnMs)" }).count == 20)
        t.check("both directions used", a.contains { $0.turnKey == .left } && a.contains { $0.turnKey == .right })
        t.check("turns between 150 and 1500 ms", a.allSatisfy { (150...1500).contains($0.turnMs) })
        t.check("owner's timings", SearchWalk.straightMs == 2000 && SearchWalk.legMs == 1000 && SearchWalk.attemptMs == 30_000)
    }
}
