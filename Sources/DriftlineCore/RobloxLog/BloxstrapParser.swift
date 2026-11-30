import Foundation

/// Parses the rich-presence lines Sol's RNG writes into Roblox's log.
public enum BloxstrapParser {
    static let marker = "[BloxstrapRPC] "

    public static func parse(line: String) -> [RobloxLogEvent] {
        guard let r = line.range(of: marker) else { return [] }
        let json = line[r.upperBound...]
        guard let obj = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              obj["command"] as? String == "SetRichPresence",
              let data = obj["data"] as? [String: Any] else { return [] }

        var events: [RobloxLogEvent] = []
        if let state = data["state"] as? String {
            if state == "In Main Menu" {
                events.append(.inMainMenu)
            } else if state.hasPrefix("Equipped ") {
                let rest = state.dropFirst("Equipped ".count)
                if rest == "_None_" {
                    events.append(.equipped(nil))
                } else {
                    events.append(.equipped(String(rest).trimmingCharacters(in: CharacterSet(charactersIn: "\""))))
                }
            }
        }
        if let large = data["largeImage"] as? [String: Any], let biome = large["hoverText"] as? String, !biome.isEmpty {
            events.append(.biome(biome))
        }
        return events
    }
}
