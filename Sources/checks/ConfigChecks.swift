import Foundation
import DriftlineCore

func tempDir() -> URL {
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("driftline-check-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}

@MainActor
func configChecks(_ t: CheckRunner) {
    t.run("config") {
        let d1 = tempDir()
        let r1 = ConfigStore(directory: d1).load()
        t.check("load on empty dir returns defaults, no warning", r1.config == AppConfig() && r1.warning == nil)

        let d2 = tempDir()
        var c = AppConfig()
        c.userInputPauseSeconds = 9
        c.webhooks = [WebhookConfig(name: "main", url: "https://discord.com/api/webhooks/1/x", enabled: true, biomes: true, merchants: false, errors: true)]
        try ConfigStore(directory: d2).save(c)
        t.check("save then load round-trips", ConfigStore(directory: d2).load().config == c)

        let d3 = tempDir()
        try Data(#"{"userInputPauseSeconds": 7}"#.utf8).write(to: d3.appendingPathComponent("config.json"))
        let r3 = ConfigStore(directory: d3).load()
        t.check("partial json keeps given keys and defaults the rest",
                r3.config.userInputPauseSeconds == 7 && r3.config.startHotkey.keyCode == 122 && r3.config.stopHotkey.keyCode == 120 && r3.warning == nil)

        let d4 = tempDir()
        try Data("not json".utf8).write(to: d4.appendingPathComponent("config.json"))
        let r4 = ConfigStore(directory: d4).load()
        let files = (try? FileManager.default.contentsOfDirectory(atPath: d4.path)) ?? []
        t.check("garbage file is moved aside",
                r4.config == AppConfig() && r4.warning != nil
                && files.contains { $0.hasPrefix("config.broken-") && $0.hasSuffix(".json") }
                && !files.contains("config.json"), "\(files)")

        t.check("fishing is on by default", AppConfig().fishingEnabled)
        let off = try JSONDecoder().decode(AppConfig.self, from: Data(#"{"fishingEnabled": false}"#.utf8))
        t.check("fishing can be turned off (merchants only)", !off.fishingEnabled)

        let defaults = AppConfig()
        t.check("defaults match spec",
                defaults.resetBudget.maxResets == 5 && defaults.resetBudget.windowSeconds == 600
                && defaults.userInputPauseSeconds == 3.0 && defaults.captureIntervalSeconds == 2.0
                && defaults.macNotifications && defaults.checkForUpdates && defaults.webhooks.isEmpty && defaults.notifyBiomes.isEmpty)
    }
}
