import Foundation
import DriftlineCore

@MainActor
func supervisorChecks(_ t: CheckRunner) {
    t.run("supervisor") {
        var budget = ResetBudget(ResetBudgetConfig(maxResets: 5, windowSeconds: 600))
        let t0 = Date(timeIntervalSince1970: 1_000)
        let firstFive = (0..<5).map { budget.request(at: t0.addingTimeInterval(Double($0))) }
        let sixth = budget.request(at: t0.addingTimeInterval(5))
        let later = budget.request(at: t0.addingTimeInterval(601))
        t.check("reset budget 5 per 10 minutes", firstFive == [true, true, true, true, true] && !sixth && later, "\(firstFive) \(sixth) \(later)")

        let p = SupervisorPolicy(userInputPauseSeconds: 3)
        let ok = SupervisorInput(robloxRunning: true, robloxFrontmost: true, secondsSinceUserInput: 100, secondsSinceProgress: 1)
        var i = ok; i.robloxRunning = false
        t.check("roblox closed stops", p.decide(i) == .stop(reason: "Roblox closed"))
        i = ok; i.secondsSinceUserInput = 1; i.robloxFrontmost = false
        t.check("user input pauses even when not frontmost", p.decide(i) == .pauseForUser)
        i = ok; i.robloxFrontmost = false
        t.check("focus stolen refocuses", p.decide(i) == .refocusRoblox)
        i = ok; i.secondsSinceProgress = 120
        t.check("no progress recovers", p.decide(i) == .recover)
        t.check("normal proceeds", p.decide(ok) == .proceed)
    }
}

/// Owner 2026-12-25 04:54: Driftline quit Roblox to rejoin, and its own check ended the run a second later.
@MainActor
func robloxClosedChecks(_ t: CheckRunner) {
    t.run("Roblox closed: not while rejoining") {
        t.check("Roblox closed during a run: stop", SupervisorPolicy.stopsForClosedRoblox(running: true, robloxRunning: false, rejoining: false))
        t.check("closed by Driftline to rejoin: keep going", !SupervisorPolicy.stopsForClosedRoblox(running: true, robloxRunning: false, rejoining: true))
        t.check("no run: nothing to stop", !SupervisorPolicy.stopsForClosedRoblox(running: false, robloxRunning: false, rejoining: false))
        t.check("Roblox open: keep going", !SupervisorPolicy.stopsForClosedRoblox(running: true, robloxRunning: true, rejoining: false))
    }
}
