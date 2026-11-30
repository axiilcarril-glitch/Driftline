import Foundation
import DriftlineCore

@MainActor
func reviewFixChecks(_ t: CheckRunner) {
    t.run("review fixes") {
        // I1: an older session file becoming "newest" again must not be replayed from byte 0.
        let dir = tempDir()
        let a = dir.appendingPathComponent("0.748_20261130T010000Z_Player_aaaa_last.log")
        try Data("old biome line\n".utf8).write(to: a)
        let sink = LineSink()
        let tailer = LogTailer(directory: dir, pollInterval: 0.05) { sink.add($0) }
        tailer.start()
        Thread.sleep(forTimeInterval: 0.1)
        let b = dir.appendingPathComponent("0.748_20261130T020000Z_Player_bbbb_last.log")
        try Data("new session\n".utf8).write(to: b)
        Thread.sleep(forTimeInterval: 0.3)
        let h = try FileHandle(forWritingTo: a); try h.seekToEnd(); try h.write(contentsOf: Data("old shutdown\n".utf8)); try h.close()
        Thread.sleep(forTimeInterval: 0.4)
        tailer.stop()
        t.check("old session not replayed when its mtime flips back", !sink.lines.contains("old biome line"), "\(sink.lines)")

        // I2: nested/partial/wrong-typed config values keep everything else.
        let d = tempDir()
        try Data(#"{"userInputPauseSeconds":"3","webhooks":[{"name":"keep","url":"https://discord.com/api/webhooks/1/x"},{"bogus":1}],"resetBudget":{"maxResets":2}}"#.utf8)
            .write(to: d.appendingPathComponent("config.json"))
        let r = ConfigStore(directory: d).load()
        t.check("webhook missing fields keeps defaults", r.config.webhooks.count == 1 && r.config.webhooks[0].name == "keep" && r.config.webhooks[0].merchants, "\(r.config.webhooks)")
        t.check("wrong-typed value falls back, file not discarded", r.config.userInputPauseSeconds == 3.0 && r.warning == nil, "\(String(describing: r.warning))")
        t.check("partial nested object keeps defaults", r.config.resetBudget.maxResets == 2 && r.config.resetBudget.windowSeconds == 600)

        // I3: no key-down while the user physically holds a modifier; Shift is not a game key.
        t.check("held command blocks key-down", !KeySanitizer.mayPostKeyDown(physicalFlags: 0x100000))
        t.check("held shift blocks key-down", !KeySanitizer.mayPostKeyDown(physicalFlags: 0x20000))
        t.check("no modifiers allows key-down", KeySanitizer.mayPostKeyDown(physicalFlags: 0x100))
        t.check("shift is not a game key", !GameKey.allCases.contains { $0.keyCode == 56 })

        // I4: our synthetic keys must not hide real user input of other kinds.
        let s1 = ActivityEstimate.secondsSinceUser(keyDown: 0.01, others: [1.0, 50], sinceSyntheticKey: 0.01)
        t.check("mouse move 1 s ago still counts while we type", s1 == 1.0, "\(s1)")
        let s2 = ActivityEstimate.secondsSinceUser(keyDown: 0.01, others: [40], sinceSyntheticKey: 2.0)
        t.check("real keypress newer than ours counts", s2 == 0.01, "\(s2)")
        let s3 = ActivityEstimate.secondsSinceUser(keyDown: 0.5, others: [100], sinceSyntheticKey: 0.5)
        t.check("our own key alone is ignored", s3 == 100, "\(s3)")

        // I5: once disarmed, no further key-downs.
        var gate = InputGate()
        let before = gate.mayPress
        gate.arm()
        let armed = gate.mayPress
        gate.disarm()
        t.check("gate blocks presses unless armed", !before && armed && !gate.mayPress)
    }
}
