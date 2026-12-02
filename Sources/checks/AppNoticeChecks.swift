import DriftlineCore

/// Owner 2026-12-02: say on the Mac's screen when Driftline starts, stops, or can't find Roblox.
@MainActor
func appNoticeChecks(_ t: CheckRunner) {
    t.run("on-screen notices: started, stopped, Roblox not found") {
        t.check("started", AppNotice.started.title == "Driftline started" && !AppNotice.started.body.isEmpty)
        let s = AppNotice.forStop(reason: "Nothing changed on screen for 2.5 minutes")
        t.check("stopped, with the reason", s.title == "Driftline stopped" && s.body == "Nothing changed on screen for 2.5 minutes")
        t.check("stopped by you", AppNotice.forStop(reason: "Stopped").body == "You stopped it.")
        t.check("Roblox closed during a run: Roblox not found", AppNotice.forStop(reason: "Roblox closed") == .robloxNotFound)
        t.check("Roblox not found", AppNotice.robloxNotFound.title == "Driftline can't find Roblox"
                && AppNotice.robloxNotFound.body.contains("Open Roblox"))
        t.check("a stop isn't shown twice (only by the notice)", AlertEvent.stopped(reason: "x").isStop && !AlertEvent.merchant(name: "Mari").isStop)
    }
}
