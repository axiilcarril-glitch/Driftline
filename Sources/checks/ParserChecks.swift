import Foundation
import DriftlineCore

private func rpc(_ json: String) -> String {
    "2026-11-30T13:07:40.123Z,1.0,f4cc9300,6 [FLog::Output] [BloxstrapRPC] " + json
}

@MainActor
func parserChecks(_ t: CheckRunner) {
    t.run("parser") {
        let a = BloxstrapParser.parse(line: rpc(#"{"command":"SetRichPresence","data":{"state":"Equipped \"Arcane_Dark\"","largeImage":{"hoverText":"WINDY","assetId":1}}}"#))
        t.check("equipped + biome", a == [.equipped("Arcane_Dark"), .biome("WINDY")], "\(a)")

        let b = BloxstrapParser.parse(line: rpc(#"{"command":"SetRichPresence","data":{"state":"In Main Menu","largeImage":{"hoverText":"NORMAL"}}}"#))
        t.check("main menu + biome", b == [.inMainMenu, .biome("NORMAL")], "\(b)")

        let c = BloxstrapParser.parse(line: rpc(#"{"command":"SetRichPresence","data":{"state":"Equipped _None_","largeImage":{"hoverText":"モンストロ"}}}"#))
        t.check("japanese biome name", c.contains(.biome("モンストロ")), "\(c)")
        t.check("equipped none", c.contains(.equipped(nil)), "\(c)")

        t.check("non-RPC line ignored", BloxstrapParser.parse(line: "2026-11-30T13:09:30.968Z,1,f,6 [FLog::SingleSurfaceApp] leaveUGCGame").isEmpty)
        t.check("truncated json ignored", BloxstrapParser.parse(line: rpc(#"{"command":"SetRichPresence","data":{"state":"#)).isEmpty)
        t.check("other command ignored", BloxstrapParser.parse(line: rpc(#"{"command":"SetLaunchData","data":{"largeImage":{"hoverText":"WINDY"}}}"#)).isEmpty)

        var tracker = BiomeTracker()
        var changes: [BiomeChange] = []
        for name in ["NORMAL", "NORMAL", "WINDY", "WINDY", "NORMAL"] {
            if let ch = tracker.ingest(.biome(name)) { changes.append(ch) }
        }
        _ = tracker.ingest(.equipped("X"))
        t.check("tracker emits only changes",
                changes == [BiomeChange(from: nil, to: "NORMAL"), BiomeChange(from: "NORMAL", to: "WINDY"), BiomeChange(from: "WINDY", to: "NORMAL")],
                "\(changes)")
    }
}
